import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/discovery/server_discovery.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/server_picker/server_picker_screen.dart';

class _RecordingConnectionNotifier extends ServerConnectionNotifier {
  _RecordingConnectionNotifier({this.initialLastUrl});

  final String? initialLastUrl;
  final List<String> connectCalls = [];

  @override
  ServerConnectionState build() =>
      ServerConnectionState(lastServerUrl: initialLastUrl);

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
        child: TacetMixScope(
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: ServerPickerScreen(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Scanning local network…'), findsOneWidget);

    const server = DiscoveredServer(
      url: 'http://192.168.68.100:4320',
      name: 'Music NAS',
      host: '192.168.68.100:4320',
      version: '0.11.0',
      source: DiscoverySource.lan,
      tls: false,
    );
    emitFound!(server);
    await tester.pump();

    expect(find.text('Music NAS'), findsOneWidget);
    expect(find.text('Local Network'), findsOneWidget);
    expect(find.text('192.168.68.100:4320'), findsOneWidget);

    completer.complete(
      const DiscoverySummary(
        servers: [server],
        mdnsStatus: DiscoverySourceStatus.ok,
      ),
    );
    await tester.pump();
    expect(find.text('1 server found'), findsOneWidget);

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
        child: TacetMixScope(
          child: MaterialApp(
            theme: TacetTheme.dark(),
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: ServerPickerScreen(),
            ),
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
    'shows amber error banner on discovery error and pre-fills last URL',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = _RecordingConnectionNotifier(
        initialLastUrl: 'http://192.168.68.100:4320',
      );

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
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: ServerPickerScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Automatic discovery failed'), findsOneWidget);
      expect(find.text('http://192.168.68.100:4320'), findsOneWidget);
    },
  );
}
