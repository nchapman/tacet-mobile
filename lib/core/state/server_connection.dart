import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/models.dart';
import '../api/tacet_client.dart';
import '../cache/swr_cache.dart';
import '../cache/swr_disk_store.dart';

const kServerUrlPrefKey = 'tacet.serverUrl';
const kSelectedZonePrefKey = 'tacet.selectedZoneId';
const kBakedServerUrl = String.fromEnvironment('TACET_SERVER_URL');

/// Injected [SharedPreferences] instance, overridden in `main.dart` and tests.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

class ServerConnectionState {
  const ServerConnectionState({
    this.serverUrl,
    this.lastServerUrl,
    this.serverInfo,
    this.connecting = false,
    this.errorMessage,
  });

  final String? serverUrl;
  final String? lastServerUrl;
  final ServerInfo? serverInfo;
  final bool connecting;
  final String? errorMessage;

  bool get isConfigured => serverUrl != null && serverUrl!.isNotEmpty;

  ServerConnectionState copyWith({
    String? serverUrl,
    bool clearServerUrl = false,
    String? lastServerUrl,
    ServerInfo? serverInfo,
    bool clearServerInfo = false,
    bool? connecting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ServerConnectionState(
      serverUrl: clearServerUrl ? null : (serverUrl ?? this.serverUrl),
      lastServerUrl: lastServerUrl ?? this.lastServerUrl,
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
      return ServerConnectionState(serverUrl: normalized);
    } on FormatException {
      prefs.remove(kServerUrlPrefKey);
      return const ServerConnectionState();
    }
  }

  /// Validates [rawUrl], performs the `/api/v1/info` handshake, and persists
  /// the server URL on success.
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
      if (info.name.toLowerCase() != 'tacet' || info.apiVersion != 1) {
        state = state.copyWith(
          connecting: false,
          errorMessage: 'That address is not a compatible Tacet v1 server.',
        );
        return false;
      }

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(kServerUrlPrefKey, normalized);
      state = ServerConnectionState(
        serverUrl: normalized,
        lastServerUrl: normalized,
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

  /// Clears the saved server URL and returns to the Server Picker.
  Future<void> disconnect() async {
    final previousUrl = state.serverUrl ?? state.lastServerUrl;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(kServerUrlPrefKey);
    await prefs.remove(kSelectedZonePrefKey);
    state = ServerConnectionState(lastServerUrl: previousUrl);
  }
}

final serverConnectionProvider =
    NotifierProvider<ServerConnectionNotifier, ServerConnectionState>(
      ServerConnectionNotifier.new,
    );

final tacetClientProvider = Provider<TacetClient?>((ref) {
  final url = ref.watch(serverConnectionProvider.select((s) => s.serverUrl));
  if (url == null || url.isEmpty) return null;
  final client = TacetClient(
    baseUrl: url,
    cache: SwrCache(diskStore: FileSwrDiskStore.forServer(url)),
  );
  ref.onDispose(client.close);
  return client;
});
