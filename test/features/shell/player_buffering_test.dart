import 'dart:ui' show SemanticsRole, Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/shell/now_playing_sheet.dart';
import 'package:tacet_mobile/features/shell/player_bar.dart';
import 'package:tacet_mobile/features/shell/queue_panel.dart';
import 'package:tacet_mobile/features/shell/queue_related_tab.dart';
import 'package:tacet_mobile/features/shell/widgets/playback_scrubber.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';
import 'package:tacet_mobile/shared/widgets/album_art.dart';

import 'shell_test_app.dart';

class _TestSessionNotifier extends TacetSessionNotifier {
  _TestSessionNotifier(this._initial);

  final TacetSessionState _initial;

  final transportActions = <TransportAction>[];
  final moves = <(String, int)>[];
  final jumps = <String>[];

  @override
  Future<bool> transport(TransportAction action) async {
    transportActions.add(action);
    return true;
  }

  @override
  Future<bool> moveItem(String itemId, int toIndex) async {
    moves.add((itemId, toIndex));
    return true;
  }

  @override
  Future<bool> jumpItem(String itemId) async {
    jumps.add(itemId);
    return true;
  }

  @override
  TacetSessionState build() => _initial;
}

ZoneSnapshot _zone(PlaybackState state) {
  return ZoneSnapshot(
    zoneId: 'z1',
    renderer: const RendererInfo(
      id: 'r1',
      name: 'Living Room',
      location: 'http://192.168.1.10/desc.xml',
      host: '192.168.1.10',
      hasVolume: true,
      supportsSetNext: true,
      supportsSeek: true,
      supportsEvents: true,
    ),
    revision: 1,
    state: state,
    positionSec: 10,
    positionUpdatedAt: '',
    durationSec: 240,
    volume: 50,
    muted: false,
    queue: const [],
    currentIndex: 0,
    currentTrack: const Track(
      id: 't1',
      source: 'local',
      title: 'So What',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      mime: 'audio/flac',
      ext: 'flac',
      durationSec: 562,
    ),
    gaplessArmed: false,
    eventsActive: true,
  );
}

ZoneSnapshot _populatedQueue() {
  final track = _zone(PlaybackState.playing).currentTrack!;
  return ZoneSnapshot(
    zoneId: 'z1',
    renderer: _zone(PlaybackState.playing).renderer,
    revision: 1,
    state: PlaybackState.playing,
    positionSec: 10,
    positionUpdatedAt: '',
    durationSec: 240,
    volume: 50,
    muted: false,
    currentItemId: 'item-1',
    currentIndex: 0,
    currentTrack: track,
    queue: [
      for (var i = 1; i <= 3; i++) QueueItem(itemId: 'item-$i', track: track),
    ],
    gaplessArmed: false,
    eventsActive: true,
  );
}

void main() {
  for (final (label, player) in <(String, Widget)>[
    ('mini player', const MobileMiniPlayer()),
    ('desktop bar', DesktopPlayerBar(queueOpen: false, onToggleQueue: () {})),
    ('now playing', const NowPlayingSheet()),
  ]) {
    testWidgets('$label can pause while buffering', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = _TestSessionNotifier(
        TacetSessionState(
          connected: true,
          selectedZoneId: 'z1',
          zones: [_zone(PlaybackState.buffering)],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(() => session),
          ],
          child: TacetMixScope(child: ShellTestApp(body: player)),
        ),
      );
      await tester.pump();
      if (player is MobileMiniPlayer) {
        final surface = tester.getRect(
          find
              .descendant(
                of: find.byType(MobileMiniPlayer),
                matching: find.byType(TacetPressable),
              )
              .first,
        );
        final screen = tester.getRect(find.byType(TacetPage));
        expect(surface.left, screen.left);
        expect(surface.right, screen.right);
      }
      expect(find.byType(TacetSpinner), findsOneWidget);
      expect(find.byIcon(LucideIcons.play), findsNothing);
      expect(find.byIcon(LucideIcons.pause), findsNothing);
      await tester.tap(find.bySemanticsLabel('Buffering — tap to pause'));
      await tester.pump();
      expect(session.transportActions, [TransportAction.pause]);
    });
  }

  test('TacetSessionNotifier.clearError clears lastError', () {
    final container = ProviderContainer(
      overrides: [
        tacetSessionProvider.overrideWith(
          () => _TestSessionNotifier(
            const TacetSessionState(
              connected: true,
              lastError: 'Renderer disconnected',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(
      container.read(tacetSessionProvider).lastError,
      'Renderer disconnected',
    );
    container.read(tacetSessionProvider.notifier).clearError();
    expect(container.read(tacetSessionProvider).lastError, isNull);
  });

  testWidgets(
    'showNowPlayingSheet clears status bar / Dynamic Island and fits all controls on 390x844',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(
              () => _TestSessionNotifier(
                TacetSessionState(
                  connected: true,
                  selectedZoneId: 'z1',
                  zones: [_zone(PlaybackState.playing)],
                ),
              ),
            ),
          ],
          child: TacetMixScope(
            child: ShellTestApp(
              body: Builder(
                builder: (context) => GestureDetector(
                  onTap: () => showNowPlayingSheet(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('So What'), findsOneWidget);
      expect(find.byIcon(LucideIcons.pause), findsOneWidget);
      expect(find.byIcon(LucideIcons.volume2), findsOneWidget);
      expect(find.byIcon(LucideIcons.speaker), findsOneWidget);
      final artwork = tester.getRect(find.byType(AlbumArt));
      final title = tester.getRect(find.text('So What'));
      final scrubber = tester.getRect(find.byType(PlaybackScrubber));
      final output = tester.getRect(find.byType(TacetButton));
      for (final row in [title, scrubber, output]) {
        expect(row.left, closeTo(artwork.left, 0.01));
        expect(row.right, closeTo(artwork.right, 0.01));
      }
      final shuffle = tester.getRect(find.bySemanticsLabel('Shuffle'));
      final repeat = tester.getRect(find.bySemanticsLabel('Repeat mode'));
      expect(shuffle.left, closeTo(artwork.left, 0.01));
      expect(repeat.right, closeTo(artwork.right, 0.01));
      // Header must sit below the 59px status bar / Dynamic Island even
      // inside showTacetSheet(useSafeArea: false).
      final headerRect = tester.getRect(find.text('PLAYING ON'));
      expect(headerRect.top, greaterThanOrEqualTo(59));
      // Bottom zone button must sit above the 34px home indicator.
      final zoneRect = tester.getRect(find.byIcon(LucideIcons.speaker));
      expect(zoneRect.bottom, lessThanOrEqualTo(844 - 34));

      tester.view.physicalSize = const Size(560, 360);
      tester.view.viewPadding = const FakeViewPadding(left: 44);
      tester.view.padding = const FakeViewPadding(left: 44);
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byType(AlbumArt)).dx, (560 + 44) / 2);
      await tester.ensureVisible(find.byType(TacetButton));
      await tester.pumpAndSettle();
      expect(find.byType(TacetButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'QueuePanel exposes one full-size panel and keyboard-navigable tabs',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(
              () => _TestSessionNotifier(const TacetSessionState()),
            ),
          ],
          child: const TacetMixScope(child: ShellTestApp(body: QueuePanel())),
        ),
      );
      await tester.pumpAndSettle();

      void expectSelection(String label, String content) {
        final tab = find.semantics.byPredicate(
          (n) => n.role == SemanticsRole.tab,
        );
        expect(tab, findsNWidgets(2));
        expect(
          tab
              .evaluate()
              .where((n) => n.flagsCollection.isSelected == Tristate.isTrue)
              .single
              .label,
          label,
        );
        expect(
          find.semantics.byPredicate((n) => n.role == SemanticsRole.tabBar),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) => n.role == SemanticsRole.tabPanel),
          findsOneWidget,
        );
        expect(find.text(content), findsOneWidget);
        final panel = tester.getRect(find.byType(RemixTabView));
        expect(panel.left, tester.getRect(find.byType(QueuePanel)).left);
        expect(panel.right, tester.getRect(find.byType(QueuePanel)).right);
        expect(panel.top, tester.getBottomLeft(find.byType(TacetDivider)).dy);
        expect(panel.bottom, tester.getBottomLeft(find.byType(QueuePanel)).dy);
      }

      for (final tab in find.byType(RemixTab).evaluate()) {
        expect(tab.size!.width, greaterThanOrEqualTo(48));
        expect(tab.size!.height, greaterThanOrEqualTo(48));
      }
      expectSelection('Up Next', 'Queue is empty');
      expect(find.byType(QueueRelatedTab, skipOffstage: false), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expectSelection('Suggested', 'Nothing playing');
      expect(find.text('Queue is empty'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expectSelection('Up Next', 'Queue is empty');
      expect(find.byType(QueueRelatedTab, skipOffstage: false), findsNothing);
    },
  );

  testWidgets(
    'QueuePanel artist opens the artist detail without jumping the row',
    (tester) async {
      final zone = _populatedQueue();
      final session = _TestSessionNotifier(
        TacetSessionState(selectedZoneId: zone.zoneId, zones: [zone]),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var closes = 0;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => QueuePanel(onClose: () => closes++),
          ),
          GoRoute(
            path: '/artists/:name',
            builder: (_, state) =>
                Text('Artist: ${state.pathParameters['name']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(() => session),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: TacetMixScope(
            child: WidgetsApp.router(
              color: const Color(0xff000000),
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suggested'));
      await tester.pumpAndSettle();
      expect(find.text('Clear'), findsNothing);
      await tester.tap(find.text('Up Next'));
      await tester.pumpAndSettle();
      expect(find.text('Clear'), findsOneWidget);
      await tester.tap(find.text(zone.currentTrack!.artist).first);
      await tester.pumpAndSettle();
      expect(closes, 1);
      expect(session.jumps, isEmpty);
      expect(find.text('Artist: Miles Davis'), findsOneWidget);
    },
  );

  testWidgets(
    'QueuePanel supports tap and reorder',
    (tester) async {
      final queueZone = _populatedQueue();
      final track = queueZone.currentTrack!;
      final session = _TestSessionNotifier(
        TacetSessionState(
          connected: true,
          selectedZoneId: 'z1',
          zones: [queueZone],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(() => session),
          ],
          child: const TacetMixScope(child: ShellTestApp(body: QueuePanel())),
        ),
      );
      await tester.pump();

      expect(find.text('NOW PLAYING'), findsOneWidget);
      final clipRectFinder = find.descendant(
        of: find.byType(QueuePanel),
        matching: find.ancestor(
          of: find.byType(ReorderableList),
          matching: find.byType(ClipRect),
        ),
      );
      expect(clipRectFinder, findsOneWidget);
      expect(
        tester.widget<ClipRect>(clipRectFinder).clipBehavior,
        Clip.hardEdge,
      );

      final titles = find.text(track.title);
      await tester.tap(titles.at(1));
      await tester.pump();
      expect(session.jumps, ['item-2']);
      final mobile = defaultTargetPlatform == TargetPlatform.android;
      final grips = find.byIcon(LucideIcons.gripVertical);
      expect(grips, mobile ? findsNothing : findsNWidgets(3));
      final first = mobile ? titles.first : grips.first;
      final start = tester.getCenter(first);
      final lastBottom = tester
          .getBottomLeft(find.byKey(const ValueKey('item-3')))
          .dy;
      final draggedHeight = tester
          .getSize(find.byKey(const ValueKey('item-1')))
          .height;
      final gesture = await tester.startGesture(
        start,
        kind: mobile ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
      );
      if (mobile) await tester.pump(kLongPressTimeout);
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump();
      await gesture.moveTo(Offset(start.dx, lastBottom + draggedHeight));
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(session.moves, [('item-1', 2)]);
      expect(session.jumps, ['item-2']);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );
}
