import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../api/tacet_client.dart';
import '../state/server_connection.dart';

/// mDNS service type advertised by Tacet servers (`src/advertise.rs`).
const kTacetMdnsServiceType = '_tacet._tcp';

/// Default bounded scan window for LAN mDNS discovery.
const kDefaultDiscoveryWindow = Duration(seconds: 4);

/// Per-host `/api/v1/info` verification timeout during discovery.
const kDiscoveryProbeTimeout = Duration(milliseconds: 2500);

enum DiscoverySource { local, lan }

enum DiscoverySourceStatus { ok, unavailable }

class DiscoveredServer {
  const DiscoveredServer({
    required this.url,
    required this.name,
    required this.host,
    required this.version,
    required this.source,
    required this.tls,
    this.serverId,
    this.tailscaleUrl,
    this.localLibrary = false,
    this.qobuz = false,
  });

  final String url;
  final String name;
  final String host;
  final String version;
  final DiscoverySource source;
  final bool tls;
  final String? serverId;
  final String? tailscaleUrl;
  final bool localLibrary;
  final bool qobuz;
}

class DiscoverySummary {
  const DiscoverySummary({required this.servers, required this.mdnsStatus});

  final List<DiscoveredServer> servers;
  final DiscoverySourceStatus mdnsStatus;
}

/// Lightweight cancellation token for in-flight discovery scans.
class DiscoveryCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final fn in copy) {
      fn();
    }
  }
}

typedef ServerDiscoveryRunner = Future<DiscoverySummary> Function({
  void Function(DiscoveredServer server)? onServerFound,
  DiscoveryCancelToken? cancelToken,
});

/// Overridable provider so widget tests can supply deterministic discovery
/// results without opening real mDNS/network sockets.
final serverDiscoveryRunnerProvider = Provider<ServerDiscoveryRunner>(
  (ref) => discoverLanServers,
);

int _sourceOrder(DiscoverySource source) => switch (source) {
  DiscoverySource.local => 0,
  DiscoverySource.lan => 1,
};

/// Merges, sorts, and deduplicates discovered servers, matching
/// `web/src/lib/serverDiscovery.ts#mergeDiscoveredServers`.
List<DiscoveredServer> mergeDiscoveredServers(
  Iterable<DiscoveredServer> existing,
  Iterable<DiscoveredServer> incoming,
) {
  final byUrl = <String, DiscoveredServer>{};
  for (final srv in existing) {
    byUrl[srv.url.toLowerCase()] = srv;
  }
  for (final srv in incoming) {
    byUrl[srv.url.toLowerCase()] = srv;
  }

  final sorted = byUrl.values.toList()
    ..sort((a, b) {
      final srcDiff = _sourceOrder(a.source) - _sourceOrder(b.source);
      if (srcDiff != 0) return srcDiff;
      final nameDiff = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (nameDiff != 0) return nameDiff;
      return a.url.compareTo(b.url);
    });

  final localIds = <String>{
    for (final s in sorted)
      if (s.source == DiscoverySource.local &&
          s.serverId != null &&
          s.serverId!.isNotEmpty)
        s.serverId!,
  };

  final seenLanIds = <String>{};
  final result = <DiscoveredServer>[];
  for (final s in sorted) {
    final id = s.serverId;
    if (s.source == DiscoverySource.lan && id != null && id.isNotEmpty) {
      if (localIds.contains(id) || !seenLanIds.add(id)) {
        continue;
      }
    }
    result.add(s);
  }
  return result;
}

String formatDiscoveryHint(DiscoverySummary? summary) {
  if (summary == null || summary.mdnsStatus == DiscoverySourceStatus.ok) {
    return 'Checked your local network. Make sure your server is running and on the same Wi-Fi.';
  }
  return 'Enter your server URL below to connect.';
}

/// Picks the best reachable URI host from Bonjour/NSD resolved addresses,
/// ranking RFC1918 LAN IPv4 subnets (`192.168.x.x` > `10.x.x.x` >
/// `172.16-31.x.x`) ahead of Docker/link-local/IPv6 addresses, mirroring
/// `desktop/src-tauri/src/discovery.rs#ordered_lan_candidates_v4`.
String? selectPreferredHost(List<String> hostAddresses, String? hostname) {
  String? bestIpv4;
  var bestRank = 99;
  String? routableIpv6;

  for (final raw in hostAddresses) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    final parsed = InternetAddress.tryParse(trimmed);
    if (parsed == null) continue;

    if (parsed.type == InternetAddressType.IPv4) {
      final rank = _ipv4LanRank(parsed);
      if (rank < bestRank) {
        bestRank = rank;
        bestIpv4 = parsed.address;
      }
    } else if (parsed.type == InternetAddressType.IPv6) {
      if (!parsed.isLoopback && !parsed.isLinkLocal) {
        // Strip any zone suffix before bracketing for HTTP URI authority.
        final clean = parsed.address.split('%').first;
        routableIpv6 ??= '[$clean]';
      }
    }
  }

  if (bestIpv4 != null) return bestIpv4;
  if (routableIpv6 != null) return routableIpv6;

  final cleanHost = hostname?.trim().replaceFirst(RegExp(r'\.+$'), '');
  if (cleanHost != null && cleanHost.isNotEmpty) {
    return cleanHost;
  }
  return null;
}

int _ipv4LanRank(InternetAddress addr) {
  final b = addr.rawAddress;
  if (b.length != 4) return 50;
  final b0 = b[0];
  final b1 = b[1];
  if (b0 == 192 && b1 == 168) return 0; // Home/office LAN
  if (b0 == 10) return 1; // Private 10/8
  if (b0 == 172 && b1 >= 16 && b1 <= 31) return 2; // 172.16/12 (often Docker)
  if (!addr.isLoopback && !addr.isLinkLocal) return 3;
  if (addr.isLinkLocal) return 4;
  return 5;
}

/// Formats `host:port` for display & URL construction, omitting default ports.
String formatHostAuthority(String host, int port, {bool tls = false}) {
  final isDefaultPort = (tls && port == 443) || (!tls && port == 80);
  return isDefaultPort ? host : '$host:$port';
}

/// Probes a candidate Tacet server URL via `GET /api/v1/info` and returns a
/// verified [DiscoveredServer], or `null` if unreachable or incompatible.
Future<DiscoveredServer?> probeTacetServer({
  required String host,
  required int port,
  required DiscoverySource source,
  bool tls = false,
  String? fallbackName,
  String? fallbackServerId,
  http.Client? httpClient,
  Duration timeout = kDiscoveryProbeTimeout,
}) async {
  final authority = formatHostAuthority(host, port, tls: tls);
  final scheme = tls ? 'https' : 'http';
  final url = '$scheme://$authority';

  final client = TacetClient(baseUrl: url, httpClient: httpClient);
  try {
    final info = await client.info(timeout: timeout);
    if (info.name.toLowerCase() != 'tacet' || info.apiVersion != 1) {
      return null;
    }
    final displayName = _firstNonEmpty([info.hostname, fallbackName, host]);
    final validTs = normalizeTailscaleUrl(info.tailscaleUrl);
    final tailscaleUrl = validTs != null && validTs != url ? validTs : null;
    return DiscoveredServer(
      url: url,
      name: displayName,
      host: authority,
      version: info.version,
      source: source,
      tls: tls,
      serverId: info.serverId ?? fallbackServerId,
      tailscaleUrl: tailscaleUrl,
      localLibrary: info.capabilities.localLibrary,
      qobuz: info.capabilities.qobuz,
    );
  } catch (_) {
    return null;
  } finally {
    if (httpClient == null) {
      client.close();
    }
  }
}

String _firstNonEmpty(List<String?> candidates) {
  for (final c in candidates) {
    if (c == null) continue;
    // Strip control / bidi formatting chars and trailing `.local`, cap at 64.
    var cleaned = c
        .replaceAll(
          RegExp(r'[\x00-\x1F\x7F\u200E\u200F\u202A-\u202E\u2066-\u2069]'),
          '',
        )
        .trim()
        .replaceFirst(RegExp(r'\.local\.?$', caseSensitive: false), '')
        .trim();
    if (cleaned.length > 64) {
      cleaned = cleaned.substring(0, 64).trimRight();
    }
    if (cleaned.isNotEmpty) return cleaned;
  }
  return 'Tacet';
}

/// Discovers Tacet servers advertised over LAN mDNS (`_tacet._tcp`) using
/// native Apple Bonjour (iOS) / Android NSD (Android) via `bonsoir`.
Future<DiscoverySummary> discoverLanServers({
  void Function(DiscoveredServer server)? onServerFound,
  DiscoveryCancelToken? cancelToken,
  Duration scanWindow = kDefaultDiscoveryWindow,
}) async {
  if (cancelToken?.isCancelled == true) {
    return const DiscoverySummary(
      servers: [],
      mdnsStatus: DiscoverySourceStatus.unavailable,
    );
  }

  final found = <DiscoveredServer>[];
  final probedUrls = <String>{};
  final inFlightProbes = <Future<void>>[];
  final httpClient = http.Client();
  BonsoirDiscovery? discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? sub;
  Timer? windowTimer;
  final done = Completer<void>();

  void finish() {
    if (!done.isCompleted) {
      done.complete();
    }
  }

  cancelToken?.onCancel(finish);

  void handleResolved(BonsoirService service) {
    if (cancelToken?.isCancelled == true || service.port <= 0) return;
    final host = selectPreferredHost(service.hostAddresses, service.hostname);
    if (host == null) return;

    final authority = formatHostAuthority(host, service.port);
    final candidateUrl = 'http://$authority';
    if (!probedUrls.add(candidateUrl.toLowerCase())) return;

    final txtName = service.attributes['name']?.trim();
    final txtId = service.attributes['id']?.trim();
    final fallbackName = (txtName != null && txtName.isNotEmpty)
        ? txtName
        : service.name;

    final probe =
        probeTacetServer(
          host: host,
          port: service.port,
          source: DiscoverySource.lan,
          fallbackName: fallbackName,
          fallbackServerId: (txtId != null && txtId.isNotEmpty) ? txtId : null,
          httpClient: httpClient,
        ).then((server) {
          if (server == null || cancelToken?.isCancelled == true) return;
          found.add(server);
          onServerFound?.call(server);
        });
    inFlightProbes.add(probe);
  }

  var mdnsStatus = DiscoverySourceStatus.ok;
  try {
    discovery = BonsoirDiscovery(type: kTacetMdnsServiceType, printLogs: false);
    await discovery.initialize();
    if (cancelToken?.isCancelled == true) {
      return const DiscoverySummary(
        servers: [],
        mdnsStatus: DiscoverySourceStatus.ok,
      );
    }

    sub = discovery.eventStream?.listen(
      (event) {
        if (cancelToken?.isCancelled == true) return;
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent(:final service):
            service.resolve(discovery!.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent(:final service):
          case BonsoirDiscoveryServiceUpdatedEvent(:final service):
            handleResolved(service);
          case BonsoirDiscoveryStartedEvent():
          case BonsoirDiscoveryServiceResolveFailedEvent():
          case BonsoirDiscoveryServiceLostEvent():
          case BonsoirDiscoveryStoppedEvent():
          case BonsoirDiscoveryUnknownEvent():
            break;
        }
      },
      onError: (_) {
        mdnsStatus = DiscoverySourceStatus.unavailable;
        finish();
      },
    );

    await discovery.start();
    windowTimer = Timer(scanWindow, finish);
    await done.future;

    // Give any already-started /api/v1/info probes a brief grace period to
    // settle before tearing down the shared HTTP client.
    if (cancelToken?.isCancelled != true && inFlightProbes.isNotEmpty) {
      await Future.wait(inFlightProbes)
          .timeout(kDiscoveryProbeTimeout, onTimeout: () => const []);
    }
  } on MissingPluginException {
    mdnsStatus = DiscoverySourceStatus.unavailable;
  } on PlatformException {
    mdnsStatus = DiscoverySourceStatus.unavailable;
  } catch (_) {
    mdnsStatus = DiscoverySourceStatus.unavailable;
  } finally {
    windowTimer?.cancel();
    await sub?.cancel();
    if (discovery != null && !discovery.isStopped) {
      try {
        await discovery.stop();
      } catch (_) {
        // Ignore teardown errors if the OS already stopped the browser.
      }
    }
    httpClient.close();
  }

  return DiscoverySummary(
    servers: mergeDiscoveredServers(const [], found),
    mdnsStatus: mdnsStatus,
  );
}
