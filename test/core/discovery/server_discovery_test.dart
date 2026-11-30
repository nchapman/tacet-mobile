import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/discovery/server_discovery.dart';

DiscoveredServer _srv({
  required String url,
  required String name,
  required DiscoverySource source,
  String? serverId,
  String host = '192.168.1.10:4320',
  String version = '0.11.0',
  bool tls = false,
}) {
  return DiscoveredServer(
    url: url,
    name: name,
    host: host,
    version: version,
    source: source,
    tls: tls,
    serverId: serverId,
  );
}

void main() {
  test('mergeDiscoveredServers sorts local < lan and dedupes URLs', () {
    final merged = mergeDiscoveredServers(
      [
        _srv(
          url: 'http://192.168.1.20:4320',
          name: 'Zeta NAS',
          source: DiscoverySource.lan,
        ),
        _srv(
          url: 'http://192.168.1.10:4320',
          name: 'Studio',
          source: DiscoverySource.lan,
        ),
      ],
      [
        _srv(
          url: 'HTTP://192.168.1.10:4320',
          name: 'Studio Updated',
          source: DiscoverySource.lan,
        ),
        _srv(
          url: 'http://127.0.0.1:4320',
          name: 'This Mac',
          source: DiscoverySource.local,
        ),
      ],
    );

    expect(merged.map((s) => s.source).toList(), [
      DiscoverySource.local,
      DiscoverySource.lan,
      DiscoverySource.lan,
    ]);
    expect(merged[1].name, 'Studio Updated');
    expect(merged[2].name, 'Zeta NAS');
  });

  test('mergeDiscoveredServers dedupes LAN servers sharing a serverId', () {
    final merged = mergeDiscoveredServers(const [], [
      _srv(
        url: 'http://127.0.0.1:4320',
        name: 'Mac Studio',
        source: DiscoverySource.local,
        serverId: 'srv-local',
      ),
      _srv(
        url: 'http://192.168.1.5:4320',
        name: 'Mac Studio LAN',
        source: DiscoverySource.lan,
        serverId: 'srv-local',
      ),
      _srv(
        url: 'http://192.168.1.10:4320',
        name: 'Music NAS',
        source: DiscoverySource.lan,
        serverId: 'srv-nas',
      ),
      _srv(
        url: 'http://192.168.1.11:4320',
        name: 'Music NAS Secondary NIC',
        source: DiscoverySource.lan,
        serverId: 'srv-nas',
      ),
    ]);

    expect(merged.map((s) => s.url).toList(), [
      'http://127.0.0.1:4320',
      'http://192.168.1.10:4320',
    ]);
  });

  test('selectPreferredHost prefers routable IPv4 over link-local, IPv6, and hostname', () {
    expect(
      selectPreferredHost([
        '169.254.1.2',
        'fe80::1',
        '192.168.68.100',
        '2001:db8::1',
      ], 'music-nas.local.'),
      '192.168.68.100',
    );

    expect(
      selectPreferredHost(['fe80::1', '2001:db8::5'], 'music-nas.local.'),
      '[2001:db8::5]',
    );

    expect(
      selectPreferredHost(const [
        '172.17.0.1',
        '10.0.0.5',
        '192.168.1.42',
      ], null),
      '192.168.1.42',
    );
    expect(
      selectPreferredHost(const ['172.17.0.1', '10.0.0.5'], null),
      '10.0.0.5',
    );
    expect(
      selectPreferredHost(const [], 'music-nas.local.'),
      'music-nas.local',
    );
  });

  test(
    'probeTacetServer validates /api/v1/info and extracts hostname + serverId',
    () async {
      final mock = MockClient((req) async {
        expect(req.url.toString(), 'http://192.168.68.100:4320/api/v1/info');
        return http.Response(
          jsonEncode({
            'name': 'tacet',
            'version': '0.11.0',
            'apiVersion': 1,
            'hostname': 'Music-NAS',
            'serverId': 'abc12345',
            'tailscaleUrl': 'http://music-nas.tail123.ts.net:4320/',
            'capabilities': {'localLibrary': true, 'qobuz': true, 'gena': true},
          }),
          200,
        );
      });

      final srv = await probeTacetServer(
        host: '192.168.68.100',
        port: 4320,
        source: DiscoverySource.lan,
        fallbackName: 'tacet-fallback',
        httpClient: mock,
      );

      expect(srv, isNotNull);
      expect(srv!.url, 'http://192.168.68.100:4320');
      expect(srv.name, 'Music-NAS');
      expect(srv.host, '192.168.68.100:4320');
      expect(srv.version, '0.11.0');
      expect(srv.serverId, 'abc12345');
      expect(srv.tailscaleUrl, 'http://music-nas.tail123.ts.net:4320');
      expect(srv.localLibrary, isTrue);
      expect(srv.qobuz, isTrue);
    },
  );

  test('probeTacetServer rejects non-Tacet servers', () async {
    final mock = MockClient(
      (_) async => http.Response(
        jsonEncode({'name': 'plex', 'version': '1.0', 'apiVersion': 1}),
        200,
      ),
    );

    final srv = await probeTacetServer(
      host: '192.168.68.100',
      port: 4320,
      source: DiscoverySource.lan,
      httpClient: mock,
    );

    expect(srv, isNull);
  });
}
