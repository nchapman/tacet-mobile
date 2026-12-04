// Read-only visual QA tour: boots the real app against the live Tacet server
// (URL pre-seeded so the server picker is skipped), walks every route plus the
// main overlays, and captures a PNG per step via `binding.takeScreenshot`.
//
// It deliberately never taps Play / Radio / Add to queue / Sync / any toggle,
// so the zones on the connected server stay untouched.
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/visual_qa_test.dart \
//     --dart-define=QA_DEVICE=phone -d <device id>
//
// Screenshots land in build/screenshots/<device>-<step>.png.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/sse_client.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/router/app_router.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/playlists/playlist_providers.dart';
import 'package:tacet_mobile/features/shell/player_bar.dart';
import 'package:tacet_mobile/main.dart' as app;

const _device = String.fromEnvironment('QA_DEVICE', defaultValue: 'device');
const _server = String.fromEnvironment(
  'QA_SERVER',
  defaultValue: 'http://127.0.0.1:4320',
);

// Real ids from the local library; the tour only reads them.
const _albumId = 'local:afa91931294e9aa8'; // Adele — 19
const _artist = 'Adele';
const _localPlaylist = 'local:e1566d6f79b4c366'; // Neon
const _qobuzPlaylist = 'qobuz:2418316'; // Welcome to Qobuz

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('visual QA tour', (tester) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({kServerUrlPrefKey: _server});
    // SSE diagnostics: the local player's command stream hit its 75 s
    // inactivity timeout during an earlier tour although the server sends
    // keepalives every 20 s. Record the chunk/timer timeline into the report.
    final watch = Stopwatch()..start();
    final sseLog = <String>[];
    SseConnection.debugLog = (line) {
      sseLog.add(
        '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)}s $line',
      );
    };

    unawaited(app.main());

    // Let the app connect (SSE snapshot) and the first screens settle.
    await tester.pump(const Duration(seconds: 5));
    await binding.convertFlutterSurfaceToImage();

    final ctx = tester.element(find.byType(Navigator).first);
    final router = ProviderScope.containerOf(ctx).read(appRouterProvider);
    final view = tester.view;
    final size = view.physicalSize / view.devicePixelRatio;

    Future<void> wait(int seconds) => tester.pump(Duration(seconds: seconds));

    // Paint every requested frame (as in production) rather than only pumped
    // or pointer-driven ones, so pages repaint as data and artwork arrive.
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

    Future<void> shot(String step) async {
      // Surface any exception instead of failing the whole tour.
      final e = tester.takeException();
      if (e != null) debugPrint('QA EXCEPTION at $step: $e');
      // The native capture reads the last frame the raster thread presented;
      // let it settle after the latest UI frame so captures are never stale.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await binding.takeScreenshot('$_device-$step');
    }

    Future<void> go(String location, {int settle = 4}) async {
      router.go(location);
      await wait(settle);
    }

    // Scrolls whatever list sits under the screen centre.
    Future<void> scrollBy(double dy) async {
      await tester.dragFrom(
        Offset(size.width / 2, size.height * 0.6),
        Offset(0, dy),
      );
      await wait(2);
    }

    Future<void> popSheet() async {
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      if (nav.canPop()) nav.pop();
      await wait(1);
    }

    await go('/', settle: 4);
    await shot('home');
    await scrollBy(-700);
    await shot('home-2');

    await go('/albums');
    await shot('albums');
    await scrollBy(-900);
    await shot('albums-2');

    await go('/artists');
    await shot('artists');

    await go('/songs');
    await shot('songs');

    await go('/search', settle: 2);
    await shot('search');
    await tester.enterText(find.byType(EditableText).first, 'love');
    await wait(3);
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(1);
    await shot('search-results');

    await go(albumDetailPath(_albumId));
    await shot('album');
    await scrollBy(-900);
    await shot('album-2');

    await go(artistDetailPath(_artist));
    await shot('artist');
    await scrollBy(-1000);
    await shot('artist-2');

    await go('/playlists');
    await shot('playlists');

    await go(playlistPath(_localPlaylist));
    await shot('playlist');
    await scrollBy(-1400);
    await shot('playlist-2');

    await go(playlistPath(_qobuzPlaylist));
    await shot('playlist-qobuz');

    await go('/settings', settle: 3);
    await shot('settings');
    await scrollBy(-900);
    await shot('settings-2');
    await scrollBy(-900);
    await shot('settings-3');

    // Overlays (read-only): zone picker, now playing, queue panel + Suggested.
    await go('/', settle: 3);
    // Phone: the page header's speaker button. Tablet: the player bar's zone
    // button (labelled with the current renderer name, so find it by icon).
    final headerZones = find.bySemanticsLabel('Output devices');
    final zones = headerZones.evaluate().isNotEmpty
        ? headerZones
        : find.descendant(
            of: find.byType(DesktopPlayerBar),
            matching: find.byIcon(LucideIcons.speaker),
          );
    if (zones.evaluate().isNotEmpty) {
      await tester.tap(zones.first, warnIfMissed: false);
      await wait(2);
      await shot('zone-picker');
      await popSheet();
    } else {
      debugPrint('QA: no zone picker button found');
    }

    final mini = find.byType(MobileMiniPlayer);
    if (mini.evaluate().isNotEmpty) {
      await tester.tap(mini.first, warnIfMissed: false);
      await wait(2);
      await shot('now-playing');
      final queue = find.bySemanticsLabel('Queue');
      if (queue.evaluate().isNotEmpty) {
        await tester.tap(queue.first, warnIfMissed: false);
        await wait(2);
        await shot('queue-panel');
        final suggested = find.text('Suggested');
        if (suggested.evaluate().isNotEmpty) {
          await tester.tap(suggested.first, warnIfMissed: false);
          await wait(3);
          await shot('queue-suggested');
        }
        await popSheet();
      }
      await popSheet();
    }

    semantics.dispose();

    SseConnection.debugLog = null;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp).first),
    );
    // Merge into the binding's report: takeScreenshot() collects the captures
    // in reportData['screenshots'], which the driver writes to build/screenshots.
    binding.reportData = {
      ...?binding.reportData,
      'qa': {
        'sseLog': sseLog,
        'localPlayerError': container.read(localPlayerProvider).error,
        'localPlayerStatus': container.read(localPlayerProvider).status.name,
        'sessionLastError': container.read(tacetSessionProvider).lastError,
      },
    };
  });
}
