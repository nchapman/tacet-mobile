import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/app.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/shell/mobile_bottom_nav.dart';
import 'package:tacet_mobile/features/shell/mobile_mini_player.dart';
import 'package:tacet_mobile/features/shell/shell_page_header.dart';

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
  Future<void> pumpPhoneShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
  }

  testWidgets('shell chrome keeps its size at 2x text', (tester) async {
    await pumpPhoneShell(tester);
    final navHeight = tester.getSize(find.byType(MobileBottomNav)).height;
    final miniPlayerHeight = tester
        .getSize(find.byType(MobileMiniPlayer))
        .height;

    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    await tester.pumpAndSettle();

    // No RenderFlex overflow from the doubled labels, and nothing moved.
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(MobileBottomNav)).height, navHeight);
    expect(
      tester.getSize(find.byType(MobileMiniPlayer)).height,
      miniPlayerHeight,
    );
  });

  testWidgets('page content scales with the system text size', (tester) async {
    await pumpPhoneShell(tester);
    final headerTitle = find.descendant(
      of: find.byType(ShellPageHeader),
      matching: find.text('Home'),
    );
    final heightAt1x = tester.getSize(headerTitle).height;

    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    await tester.pumpAndSettle();

    expect(tester.getSize(headerTitle).height, greaterThan(heightAt1x * 1.8));
  });
}
