import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/models.dart';
import '../api/tacet_client.dart';
import '../cache/swr_cache.dart';
import '../cache/swr_disk_store.dart';

const kServerUrlPrefKey = 'tacet.serverUrl';
const kTailscaleUrlPrefKey = 'tacet.tailscaleUrl';
const kSelectedZonePrefKey = 'tacet.selectedZoneId';
const kBakedServerUrl = String.fromEnvironment('TACET_SERVER_URL');

/// Injected [SharedPreferences] instance, overridden in `main.dart` and tests.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

bool _isTailscaleCgnatIp(String host) {
  final parsed = InternetAddress.tryParse(host);
  if (parsed == null || parsed.type != InternetAddressType.IPv4) return false;
  final bytes = parsed.rawAddress;
  return bytes[0] == 100 && (bytes[1] & 0xC0) == 64;
}

/// Validates an optional server-advertised Tailscale fallback URL
/// (`*.ts.net` or `100.64.0.0/10`, HTTP/HTTPS, root path only).
String? normalizeTailscaleUrl(String? input) {
  final trimmed = input?.trim();
  if (trimmed == null || trimmed.isEmpty || trimmed.length > 256) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }

  final host = uri.host.replaceFirst(RegExp(r'\.$'), '').toLowerCase();
  final validHost =
      _isTailscaleCgnatIp(host) ||
      (host.endsWith('.ts.net') && host.length > '.ts.net'.length);
  if (!validHost) return null;

  final normalized = uri
      .replace(path: '', query: null, fragment: null)
      .toString();
  return normalized.replaceFirst(RegExp(r'/+$'), '');
}

bool _isCompatibleInfo(ServerInfo? info) =>
    info != null && info.name.toLowerCase() == 'tacet' && info.apiVersion == 1;

typedef ServerInfoProber = Future<ServerInfo?> Function(
  String baseUrl,
  Duration timeout,
);

Future<ServerInfo?> probeServerInfo(
  String baseUrl, {
  Duration timeout = const Duration(milliseconds: 2000),
  http.Client? httpClient,
}) async {
  final client = TacetClient(baseUrl: baseUrl, httpClient: httpClient);
  try {
    final info = await client.info(timeout: timeout);
    return _isCompatibleInfo(info) ? info : null;
  } catch (_) {
    return null;
  } finally {
    if (httpClient == null) {
      client.close();
    }
  }
}

class ServerProbeOutcome {
  const ServerProbeOutcome({
    required this.url,
    this.serverId,
    this.primaryForeign = false,
  });

  final String? url;
  final String? serverId;

  /// True when [primaryUrl] responded as a different Tacet server (must not
  /// fall back to it).
  final bool primaryForeign;
}

/// Probes the primary (local/LAN) URL first and falls back to the remembered
/// Tailscale URL, guarding against colliding with an unrelated Tacet server at
/// the same RFC1918 IP on another LAN.
Future<ServerProbeOutcome> probeReachableServer(
  String primaryUrl,
  String? fallbackTailscaleUrl, {
  String? knownServerId,
  ServerInfoProber? probe,
}) async {
  final runProbe =
      probe ?? (url, timeout) => probeServerInfo(url, timeout: timeout);

  if (fallbackTailscaleUrl == null || fallbackTailscaleUrl == primaryUrl) {
    final info = await runProbe(primaryUrl, const Duration(milliseconds: 1500));
    return ServerProbeOutcome(
      url: info != null ? primaryUrl : null,
      serverId: info?.serverId,
    );
  }

  final primaryInfo = await runProbe(
    primaryUrl,
    const Duration(milliseconds: 1500),
  );
  if (primaryInfo != null) {
    final primaryTs = normalizeTailscaleUrl(primaryInfo.tailscaleUrl);
    // Fast path: advertised Tailscale URL matches our remembered server.
    if (primaryTs == fallbackTailscaleUrl) {
      return ServerProbeOutcome(
        url: primaryUrl,
        serverId: primaryInfo.serverId,
      );
    }
    // Primary advertises a different Tailscale node -> foreign Tacet server.
    if (primaryTs != null && primaryTs != fallbackTailscaleUrl) {
      final tsInfo = await runProbe(
        fallbackTailscaleUrl,
        const Duration(milliseconds: 3500),
      );
      return ServerProbeOutcome(
        url: tsInfo != null ? fallbackTailscaleUrl : null,
        serverId: tsInfo?.serverId,
        primaryForeign: true,
      );
    }
    // Primary has no tailscaleUrl right now: trust in-session serverId match.
    if (knownServerId != null &&
        primaryInfo.serverId != null &&
        primaryInfo.serverId == knownServerId) {
      return ServerProbeOutcome(
        url: primaryUrl,
        serverId: primaryInfo.serverId,
      );
    }
    // Cross-check Tailscale to make sure primary isn't a different LAN server.
    final tsInfo = await runProbe(
      fallbackTailscaleUrl,
      const Duration(milliseconds: 3500),
    );
    if (tsInfo != null) {
      if (primaryInfo.serverId != null &&
          tsInfo.serverId != null &&
          primaryInfo.serverId == tsInfo.serverId) {
        return ServerProbeOutcome(
          url: primaryUrl,
          serverId: primaryInfo.serverId,
        );
      }
      return ServerProbeOutcome(
        url: fallbackTailscaleUrl,
        serverId: tsInfo.serverId,
      );
    }
    return ServerProbeOutcome(url: primaryUrl, serverId: primaryInfo.serverId);
  }

  final tsInfo = await runProbe(
    fallbackTailscaleUrl,
    const Duration(milliseconds: 3500),
  );
  if (tsInfo != null) {
    return ServerProbeOutcome(
      url: fallbackTailscaleUrl,
      serverId: tsInfo.serverId,
    );
  }

  return const ServerProbeOutcome(url: null);
}

class ServerConnectionState {
  const ServerConnectionState({
    this.serverUrl,
    this.primaryServerUrl,
    this.tailscaleUrl,
    this.serverInfo,
    this.connecting = false,
    this.errorMessage,
  });

  /// Currently active base URL (either [primaryServerUrl] or [tailscaleUrl]).
  final String? serverUrl;

  /// Remembered primary (local/LAN) base URL, also used as the canonical disk
  /// cache key so LAN <-> Tailscale failover shares the same SWR cache.
  final String? primaryServerUrl;

  /// Remembered Tailscale fallback URL advertised by `/api/v1/info`.
  final String? tailscaleUrl;

  final ServerInfo? serverInfo;
  final bool connecting;
  final String? errorMessage;

  bool get isConfigured => serverUrl != null && serverUrl!.isNotEmpty;

  ServerConnectionState copyWith({
    String? serverUrl,
    bool clearServerUrl = false,
    String? primaryServerUrl,
    bool clearPrimaryServerUrl = false,
    String? tailscaleUrl,
    bool clearTailscaleUrl = false,
    ServerInfo? serverInfo,
    bool clearServerInfo = false,
    bool? connecting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ServerConnectionState(
      serverUrl: clearServerUrl ? null : (serverUrl ?? this.serverUrl),
      primaryServerUrl: clearPrimaryServerUrl
          ? null
          : (primaryServerUrl ?? this.primaryServerUrl),
      tailscaleUrl: clearTailscaleUrl
          ? null
          : (tailscaleUrl ?? this.tailscaleUrl),
      serverInfo: clearServerInfo ? null : (serverInfo ?? this.serverInfo),
      connecting: connecting ?? this.connecting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ServerConnectionNotifier extends Notifier<ServerConnectionState> {
  @override
  ServerConnectionState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw =
        prefs.getString(kServerUrlPrefKey) ??
        (kBakedServerUrl.isNotEmpty ? kBakedServerUrl : null);
    if (raw == null || raw.isEmpty) {
      return const ServerConnectionState();
    }
    try {
      final normalized = normalizeServerUrl(raw);
      final rawTs = prefs.getString(kTailscaleUrlPrefKey);
      final validTs = normalizeTailscaleUrl(rawTs);
      if (rawTs != null && validTs == null) {
        unawaited(prefs.remove(kTailscaleUrlPrefKey));
      }
      final fallbackTs = validTs != null && validTs != normalized
          ? validTs
          : null;
      return ServerConnectionState(
        serverUrl: normalized,
        primaryServerUrl: normalized,
        tailscaleUrl: fallbackTs,
      );
    } on FormatException {
      unawaited(prefs.remove(kServerUrlPrefKey));
      unawaited(prefs.remove(kTailscaleUrlPrefKey));
      return const ServerConnectionState();
    }
  }

  /// Validates [rawUrl], performs the `/api/v1/info` handshake, and persists
  /// the primary URL and any advertised Tailscale fallback URL on success.
  Future<bool> connect(String rawUrl) async {
    String normalized;
    try {
      normalized = normalizeServerUrl(rawUrl);
    } on FormatException catch (e) {
      state = state.copyWith(connecting: false, errorMessage: e.message);
      return false;
    }

    state = state.copyWith(connecting: true, clearError: true);
    final client = TacetClient(baseUrl: normalized);
    try {
      final info = await client.info(timeout: const Duration(seconds: 6));
      if (!_isCompatibleInfo(info)) {
        state = state.copyWith(
          connecting: false,
          errorMessage: 'That address is not a compatible Tacet v1 server.',
        );
        return false;
      }

      final validTs = normalizeTailscaleUrl(info.tailscaleUrl);
      final tailscaleUrl = validTs != null && validTs != normalized
          ? validTs
          : null;

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(kServerUrlPrefKey, normalized);
      if (tailscaleUrl != null) {
        await prefs.setString(kTailscaleUrlPrefKey, tailscaleUrl);
      } else {
        await prefs.remove(kTailscaleUrlPrefKey);
      }

      state = ServerConnectionState(
        serverUrl: normalized,
        primaryServerUrl: normalized,
        tailscaleUrl: tailscaleUrl,
        serverInfo: info,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        connecting: false,
        errorMessage: 'Could not reach Tacet server at $normalized ($e)',
      );
      return false;
    } finally {
      client.close();
    }
  }

  /// Switches the active transport URL during live LAN <-> Tailscale failover
  /// without forgetting the primary URL or clearing cached state.
  void switchActiveUrl(String nextUrl) {
    if (!state.isConfigured || state.serverUrl == nextUrl) return;
    if (nextUrl != state.primaryServerUrl && nextUrl != state.tailscaleUrl) {
      return;
    }
    state = state.copyWith(serverUrl: nextUrl);
  }

  /// Clears the saved server URLs and returns to the Server Picker.
  Future<void> disconnect() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(kServerUrlPrefKey);
    await prefs.remove(kTailscaleUrlPrefKey);
    await prefs.remove(kSelectedZonePrefKey);
    state = const ServerConnectionState();
  }
}

final serverConnectionProvider =
    NotifierProvider<ServerConnectionNotifier, ServerConnectionState>(
      ServerConnectionNotifier.new,
    );

final tacetClientProvider = Provider<TacetClient?>((ref) {
  final activeUrl = ref.watch(
    serverConnectionProvider.select((s) => s.serverUrl),
  );
  final canonicalUrl = ref.watch(
    serverConnectionProvider.select((s) => s.primaryServerUrl ?? s.serverUrl),
  );
  if (activeUrl == null || activeUrl.isEmpty) return null;
  final client = TacetClient(
    baseUrl: activeUrl,
    cache: SwrCache(diskStore: FileSwrDiskStore.forServer(canonicalUrl!)),
  );
  ref.onDispose(client.close);
  return client;
});
