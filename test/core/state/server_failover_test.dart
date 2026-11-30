import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/server_failover.dart';

ServerInfo _info({String? serverId, String? tailscaleUrl}) => ServerInfo(
  name: 'tacet',
  version: '0.12.1',
  apiVersion: 1,
  serverId: serverId,
  tailscaleUrl: tailscaleUrl,
  capabilities: const ServerCapabilities(
    localLibrary: true,
    qobuz: false,
    gena: false,
  ),
);

void main() {
  test('normalizeTailscaleUrl accepts *.ts.net and 100.64.0.0/10 only', () {
    expect(
      normalizeTailscaleUrl('https://music-nas.tail123.ts.net/'),
      'https://music-nas.tail123.ts.net',
    );
    expect(
      normalizeTailscaleUrl('http://100.88.10.5:4320/'),
      'http://100.88.10.5:4320',
    );
    expect(normalizeTailscaleUrl('http://192.168.1.10:4320'), isNull);
    expect(normalizeTailscaleUrl('http://100.63.0.1:4320'), isNull);
    expect(normalizeTailscaleUrl('http://100.128.0.1:4320'), isNull);
    expect(normalizeTailscaleUrl('https://evil.com/path'), isNull);
    expect(normalizeTailscaleUrl('https://nas.ts.net/api'), isNull);
    expect(normalizeTailscaleUrl('https://nas.ts.net?foo=1'), isNull);
    expect(normalizeTailscaleUrl('https://user:pass@nas.ts.net'), isNull);
  });

  test('probeReachableServer prefers LAN when tailscaleUrl matches and falls back when unreachable', () async {
    const lan = 'http://192.168.68.100:4320';
    const ts = 'http://100.88.10.5:4320';

    final lanMatch = await probeReachableServer(
      lan,
      ts,
      probe: (url, _) async =>
          url == lan ? _info(serverId: 's1', tailscaleUrl: ts) : null,
    );
    expect(lanMatch.url, lan);
    expect(lanMatch.primaryForeign, isFalse);

    final tsFallback = await probeReachableServer(
      lan,
      ts,
      probe: (url, _) async =>
          url == ts ? _info(serverId: 's1', tailscaleUrl: ts) : null,
    );
    expect(tsFallback.url, ts);
  });

  test('probeReachableServer rejects foreign LAN server advertising different tailscaleUrl', () async {
    const lan = 'http://192.168.1.10:4320';
    const myTs = 'http://100.88.10.5:4320';
    const foreignTs = 'http://100.99.1.2:4320';

    final outcome = await probeReachableServer(
      lan,
      myTs,
      probe: (url, _) async {
        if (url == lan) {
          return _info(serverId: 'foreign', tailscaleUrl: foreignTs);
        }
        if (url == myTs) {
          return _info(serverId: 'mine', tailscaleUrl: myTs);
        }
        return null;
      },
    );

    expect(outcome.url, myTs);
    expect(outcome.primaryForeign, isTrue);
  });

  test(
    'ServerFailoverController debounces reconnecting and switches to Tailscale',
    () async {
      const lan = 'http://192.168.68.100:4320';
      const ts = 'http://100.88.10.5:4320';
      final switched = <String>[];

      final controller = ServerFailoverController(
        primaryUrl: lan,
        tailscaleUrl: ts,
        initialActiveUrl: lan,
        onSwitchUrl: switched.add,
        probeReachable: (p, t, {knownServerId}) async =>
            const ServerProbeOutcome(url: ts, serverId: 's1'),
      );
      addTearDown(controller.stop);

      controller.setConnection(FailoverConnectionStatus.live);
      controller.setConnection(FailoverConnectionStatus.reconnecting);

      // Debounced for 1.5s — no switch yet.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(switched, isEmpty);

      // After debounce window, probes and switches to Tailscale.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(switched, [ts]);
    },
  );

  test('ServerFailoverController fails back from Tailscale to LAN on wake only when idle', () async {
    const lan = 'http://192.168.68.100:4320';
    const ts = 'http://100.88.10.5:4320';
    final switched = <String>[];
    var clock = DateTime(2026, 1, 1, 12, 0, 0);

    final controller = ServerFailoverController(
      primaryUrl: lan,
      tailscaleUrl: ts,
      initialActiveUrl: ts,
      onSwitchUrl: switched.add,
      now: () => clock,
      checkHealth: (_) async => true,
      probeReachable: (p, t, {knownServerId}) async =>
          const ServerProbeOutcome(url: lan, serverId: 's1'),
    );
    addTearDown(controller.stop);

    controller.setConnection(FailoverConnectionStatus.live);
    controller.setPlaybackActive(true);

    // While playing, wake check must NOT interrupt playback to fail back to LAN.
    controller.notifyNetworkWake();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(switched, isEmpty);

    // Once idle and past cooldowns, wake check fails back to LAN.
    controller.setPlaybackActive(false);
    clock = clock.add(const Duration(seconds: 60));
    controller.notifyNetworkWake();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(switched, [lan]);
  });

  test('normalizeServerUrl strips trailing slashes and preserves reverse-proxy paths', () {
    expect(
      normalizeServerUrl('http://192.168.1.10:4320/'),
      'http://192.168.1.10:4320',
    );
    expect(
      normalizeServerUrl('https://nas.example.com/tacet/'),
      'https://nas.example.com/tacet',
    );
  });

  test('resolveStartupServerUrl lands on Tailscale when LAN is unreachable and refreshes rotated tailscaleUrl', () async {
    const lan = 'http://192.168.68.100:4320';
    const oldTs = 'http://old-nas.tail123.ts.net:4320';
    const newTs = 'http://new-nas.tail123.ts.net:4320';

    SharedPreferences.setMockInitialValues({
      kServerUrlPrefKey: lan,
      kTailscaleUrlPrefKey: oldTs,
    });
    final prefs = await SharedPreferences.getInstance();

    final resolved = await resolveStartupServerUrl(
      prefs,
      probe: (url, _) async =>
          url == oldTs ? _info(serverId: 's1', tailscaleUrl: newTs) : null,
    );

    expect(resolved, oldTs);
    expect(prefs.getString(kTailscaleUrlPrefKey), newTs);
  });
}
