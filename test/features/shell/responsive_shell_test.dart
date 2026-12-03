import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/app.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/discovery/server_discovery.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/shell/mobile_bottom_nav.dart';
import 'package:tacet_mobile/features/shell/player_bar.dart';
import 'package:tacet_mobile/features/shell/tacet_sidebar.dart';

class _FakeSessionNotifier extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(
    connected: true,
    selectedZoneId: 'zone-1',
    zones: [
      ZoneSnapshot(
        zoneId: 'zone-1',
        renderer: RendererInfo(
          id: 'r1',
          name: "Julia's Room speaker with a long name",
          location: 'http://192.168.1.20/desc.xml',
          host: '192.168.1.20',
          hasVolume: true,
          supportsSetNext: true,
          supportsSeek: true,
          supportsEvents: true,
        ),
        revision: 1,
        state: PlaybackState.paused,
        positionSec: 7,
        positionUpdatedAt: '',
        durationSec: 228,
        volume: 42,
        muted: false,
        queue: [],
        currentIndex: -1,
        gaplessArmed: false,
        eventsActive: true,
      ),
    ],
  );
}

class _FakePlayingSessionNotifier extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(
    connected: true,
    selectedZoneId: 'zone-1',
    zones: [
      ZoneSnapshot(
        zoneId: 'zone-1',
        renderer: RendererInfo(
          id: 'r1',
          name: "Julia's Room speaker with a long name",
          location: 'http://192.168.1.20/desc.xml',
          host: '192.168.1.20',
          hasVolume: true,
          supportsSetNext: true,
          supportsSeek: true,
          supportsEvents: true,
        ),
        revision: 1,
        state: PlaybackState.playing,
        positionSec: 7,
        positionUpdatedAt: '',
        durationSec: 228,
        volume: 42,
        muted: false,
        queue: [],
        currentIndex: 0,
        currentTrack: Track(
          id: 't1',
          source: 'local',
          title: 'Daydreaming',
          artist: 'Radiohead',
          album: 'A Moon Shaped Pool',
          mime: 'audio/flac',
          ext: 'flac',
          durationSec: 384,
        ),
        gaplessArmed: false,
        eventsActive: true,
      ),
    ],
  );
}

void main() {
  testWidgets('unconfigured app routes to ServerPickerScreen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          serverDiscoveryRunnerProvider.overrideWithValue(
            ({onServerFound, cancelToken}) async => const DiscoverySummary(
              servers: [],
              mdnsStatus: DiscoverySourceStatus.ok,
            ),
          ),
        ],
        child: const TacetApp(),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Connect to Tacet'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('phone viewport hides MobileMiniPlayer when nothing is playing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      kServerUrlPrefKey: 'http://192.168.1.10:4320',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(_FakeSessionNotifier.new),
        ],
        child: const TacetApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MobileBottomNav), findsOneWidget);
    // Web's mobile nav: Home, Search, Albums, Playlists, Artists, Settings.
    expect(find.text('Playlists'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(MobileMiniPlayer), findsNothing);
    expect(find.byType(TacetSidebar), findsNothing);
    expect(find.byType(DesktopPlayerBar), findsNothing);
  });

  testWidgets(
    'phone viewport renders MobileMiniPlayer when a track is loaded',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({
        kServerUrlPrefKey: 'http://192.168.1.10:4320',
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(_FakePlayingSessionNotifier.new),
          ],
          child: const TacetApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MobileBottomNav), findsOneWidget);
      expect(find.byType(MobileMiniPlayer), findsOneWidget);
      expect(find.text('Daydreaming'), findsOneWidget);
    },
  );

  testWidgets('tablet viewport renders TacetSidebar and DesktopPlayerBar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      kServerUrlPrefKey: 'http://192.168.1.10:4320',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(_FakeSessionNotifier.new),
        ],
        child: const TacetApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TacetSidebar), findsOneWidget);
    expect(find.byType(DesktopPlayerBar), findsOneWidget);
    expect(find.byType(MobileBottomNav), findsNothing);
    expect(find.byType(MobileMiniPlayer), findsNothing);
  });

  testWidgets(
    'narrow tablet portrait (768x1024) renders sidebar and player bar without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({
        kServerUrlPrefKey: 'http://192.168.1.10:4320',
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(_FakeSessionNotifier.new),
          ],
          child: const TacetApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TacetSidebar), findsOneWidget);
      expect(find.byType(DesktopPlayerBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
