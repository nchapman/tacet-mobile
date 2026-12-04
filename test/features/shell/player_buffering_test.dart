import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/shell/now_playing_sheet.dart';
import 'package:tacet_mobile/features/shell/player_bar.dart';
import 'package:tacet_mobile/features/shell/queue_panel.dart';
import 'package:tacet_mobile/features/shell/widgets/playback_scrubber.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';
import 'package:tacet_mobile/shared/widgets/album_art.dart';

class _TestSessionNotifier extends TacetSessionNotifier {
  _TestSessionNotifier(this._initial);

  final TacetSessionState _initial;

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

void main() {
  testWidgets('MobileMiniPlayer shows spinner while buffering', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(
            () => _TestSessionNotifier(
              TacetSessionState(
                connected: true,
                selectedZoneId: 'z1',
                zones: [_zone(PlaybackState.buffering)],
              ),
            ),
          ),
        ],
        child: const TacetMixScope(
          child: MaterialApp(home: Scaffold(body: MobileMiniPlayer())),
        ),
      ),
    );
    await tester.pump();

    final surface = tester.getRect(
      find
          .descendant(
            of: find.byType(MobileMiniPlayer),
            matching: find.byType(InkWell),
          )
          .first,
    );
    final screen = tester.getRect(find.byType(Scaffold));
    expect(surface.left, screen.left);
    expect(surface.right, screen.right);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(LucideIcons.play), findsNothing);
    expect(find.byIcon(LucideIcons.pause), findsNothing);
  });

  testWidgets(
    'DesktopPlayerBar shows spinner while buffering and play when paused',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(
              () => _TestSessionNotifier(
                TacetSessionState(
                  connected: true,
                  selectedZoneId: 'z1',
                  zones: [_zone(PlaybackState.buffering)],
                ),
              ),
            ),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              home: Scaffold(
                body: DesktopPlayerBar(queueOpen: false, onToggleQueue: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(LucideIcons.play), findsNothing);
    },
  );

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
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showNowPlayingSheet(context),
                    child: const Text('Open'),
                  ),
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
      // inside showModalBottomSheet(useSafeArea: false).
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

  testWidgets('QueuePanel clips scrollable list inside ClipRect', (
    tester,
  ) async {
    final track = _zone(PlaybackState.playing).currentTrack!;
    final queueZone = ZoneSnapshot(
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
      queue: [QueueItem(itemId: 'item-1', track: track)],
      gaplessArmed: false,
      eventsActive: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(
            () => _TestSessionNotifier(
              TacetSessionState(
                connected: true,
                selectedZoneId: 'z1',
                zones: [queueZone],
              ),
            ),
          ),
        ],
        child: const TacetMixScope(
          child: MaterialApp(home: Scaffold(body: QueuePanel())),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('NOW PLAYING'), findsOneWidget);
    final clipRectFinder = find.descendant(
      of: find.byType(QueuePanel),
      matching: find.ancestor(
        of: find.byType(ReorderableListView),
        matching: find.byType(ClipRect),
      ),
    );
    expect(clipRectFinder, findsOneWidget);
    expect(tester.widget<ClipRect>(clipRectFinder).clipBehavior, Clip.hardEdge);
  });
}
