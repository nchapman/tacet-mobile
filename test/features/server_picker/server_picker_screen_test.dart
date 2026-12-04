import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/discovery/server_discovery.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/features/server_picker/server_picker_screen.dart';

import '../settings/connection_settings_test_app.dart';

class _RecordingConnectionNotifier extends ServerConnectionNotifier {
  final List<String> connectCalls = [];

  @override
  ServerConnectionState build() => const ServerConnectionState();

  @override
  Future<bool> connect(String rawUrl) async {
    connectCalls.add(rawUrl);
    return true;
  }
}

void main() {
  testWidgets('streams discovered servers and connects on tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final completer = Completer<DiscoverySummary>();
    void Function(DiscoveredServer)? emitFound;
    final notifier = _RecordingConnectionNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          serverConnectionProvider.overrideWith(() => notifier),
          serverDiscoveryRunnerProvider.overrideWithValue(({
            onServerFound,
            cancelToken,
          }) {
            emitFound = onServerFound;
            return completer.future;
          }),
        ],
        child: const ConnectionSettingsTestApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: ServerPickerScreen(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Scanning local network…'), findsOneWidget);
    bool canRescan() => tester
        .getSemantics(find.bySemanticsLabel('Rescan'))
        .getSemanticsData()
        .hasAction(SemanticsAction.tap);
    expect(canRescan(), isFalse);

    const server = DiscoveredServer(
      url: 'http://192.168.68.100:4320',
      name: 'Music NAS',
      host: '192.168.68.100:4320',
      version: '0.12.1',
      source: DiscoverySource.lan,
      tls: false,
      tailscaleUrl: 'http://music-nas.tail123.ts.net:4320',
    );
    emitFound!(server);
    await tester.pump();

    expect(find.text('Music NAS'), findsOneWidget);
    expect(find.text('Local Network'), findsOneWidget);
    expect(find.text('Tailscale'), findsOneWidget);
    expect(find.text('192.168.68.100:4320'), findsOneWidget);

    completer.complete(
      const DiscoverySummary(
        servers: [server],
        mdnsStatus: DiscoverySourceStatus.ok,
      ),
    );
    await tester.pump();
    expect(find.text('1 server found'), findsOneWidget);
    expect(canRescan(), isTrue);

    await tester.tap(find.text('Music NAS'));
    await tester.pump();
    expect(notifier.connectCalls, ['http://192.168.68.100:4320']);
  });

  testWidgets('shows empty state and rescans when Rescan is tapped', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var scanCount = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          serverDiscoveryRunnerProvider.overrideWithValue(({
            onServerFound,
            cancelToken,
          }) async {
            scanCount++;
            return const DiscoverySummary(
              servers: [],
              mdnsStatus: DiscoverySourceStatus.ok,
            );
          }),
        ],
        child: const ConnectionSettingsTestApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: ServerPickerScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(scanCount, 1);
    expect(find.text('No servers found automatically'), findsOneWidget);

    await tester.tap(find.text('Rescan'));
    await tester.pump();
    await tester.pump();

    expect(scanCount, 2);
  });

  testWidgets(
    'shows amber error banner on discovery error, leaves URL empty, and enables Connect only for valid URLs',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = _RecordingConnectionNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            serverConnectionProvider.overrideWith(() => notifier),
            serverDiscoveryRunnerProvider.overrideWithValue(({
              onServerFound,
              cancelToken,
            }) async {
              throw StateError('mDNS unavailable');
            }),
          ],
          child: const ConnectionSettingsTestApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: ServerPickerScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Automatic discovery failed'), findsOneWidget);
      // Manual URL input must not be auto-filled.
      expect(find.text('http://192.168.68.100:4320'), findsNothing);

      final connect = find.bySemanticsLabel('Connect');
      bool canActivate() => tester
          .getSemantics(connect)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap);

      // Tapping Connect while empty or invalid does nothing.
      expect(canActivate(), isFalse);
      await tester.tapAt(tester.getCenter(find.text('Connect')));
      await tester.pump();
      expect(notifier.connectCalls, isEmpty);

      await tester.enterText(find.byType(EditableText), 'ftp://bad');
      await tester.pump();
      expect(canActivate(), isFalse);
      await tester.tapAt(tester.getCenter(find.text('Connect')));
      await tester.pump();
      expect(notifier.connectCalls, isEmpty);

      // Typing a valid URL enables Connect and submits.
      await tester.enterText(
        find.byType(EditableText),
        'http://nas.local:4320',
      );
      await tester.pump();
      expect(canActivate(), isTrue);
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(notifier.connectCalls, ['http://nas.local:4320']);
    },
  );
}
