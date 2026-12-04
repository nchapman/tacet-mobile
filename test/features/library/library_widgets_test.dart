import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/library/widgets/album_credits_sheet.dart';
import 'package:tacet_mobile/features/library/widgets/album_detail_header.dart';
import 'package:tacet_mobile/features/library/widgets/album_track_row.dart';
import 'package:tacet_mobile/features/library/widgets/artist_detail_sections.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

import 'test_routes.dart';

class _RecordingSessionNotifier extends TacetSessionNotifier {
  _RecordingSessionNotifier(this._initial);

  final TacetSessionState _initial;
  final List<(QueueSource, int?)> played = [];
  final List<(QueueSource, QueuePosition)> queued = [];

  @override
  TacetSessionState build() => _initial;

  @override
  Future<bool> playSource(QueueSource source, {int? startIndex}) async {
    played.add((source, startIndex));
    return true;
  }

  @override
  Future<bool> addSource(
    QueueSource source, {
    QueuePosition position = QueuePosition.end,
    bool autoplay = false,
  }) async {
    queued.add((source, position));
    return true;
  }
}

ZoneSnapshot _playingZone(Track track) => ZoneSnapshot(
  zoneId: 'z1',
  renderer: const RendererInfo(
    id: 'r1',
    name: 'Living Room',
    location: 'http://192.168.1.50/desc.xml',
    host: '192.168.1.50',
    hasVolume: true,
    supportsSetNext: true,
    supportsSeek: true,
    supportsEvents: true,
  ),
  revision: 1,
  state: PlaybackState.playing,
  positionSec: 12,
  positionUpdatedAt: '',
  durationSec: track.durationSec,
  volume: 50,
  muted: false,
  queue: const [],
  currentIndex: 0,
  currentTrack: track,
  gaplessArmed: false,
  eventsActive: true,
  repeat: PlaybackRepeatMode.off,
  shuffle: false,
);

void main() {
  const track1 = Track(
    id: 't1',
    source: 'local',
    title: 'So What',
    artist: 'Miles Davis',
    album: 'Kind of Blue',
    albumId: 'a1',
    trackNumber: 1,
    mime: 'audio/flac',
    ext: 'flac',
    durationSec: 562,
    provider: 'local',
    explicit: true,
  );
  const track2 = Track(
    id: 't2',
    source: 'local',
    title: 'Blue in Green',
    artist: 'Bill Evans',
    album: 'Kind of Blue',
    albumId: 'a1',
    trackNumber: 3,
    mime: 'audio/flac',
    ext: 'flac',
    durationSec: 327,
    provider: 'local',
  );
  const album = Album(
    id: 'a1',
    source: 'local',
    title: 'Kind of Blue',
    artist: 'Miles Davis',
    year: 1959,
    trackCount: 5,
    durationSec: 2744,
    provider: 'local',
    description: '<p>Recorded in <b>1959</b> &amp; timeless.</p>',
    releaseDate: '1959-08-17',
    label: 'Columbia',
    copyright: '© 1959 Columbia Records',
    credits: [
      AlbumCredit(name: 'Miles Davis', roles: ['Trumpet']),
      AlbumCredit(name: 'Bill Evans', roles: ['Piano']),
    ],
    versions: [
      AlbumVersion(
        id: 'a1',
        title: 'Kind of Blue',
        source: 'local',
        sourceType: 'local',
        provider: 'local',
        primaryFormat: 'flac',
        trackCount: 5,
        available: true,
        isPrimary: true,
      ),
      AlbumVersion(
        id: 'a1-qobuz',
        title: 'Kind of Blue',
        source: 'qobuz',
        sourceType: 'qobuz',
        provider: 'qobuz',
        primaryFormat: 'flac',
        trackCount: 5,
        available: true,
        isPrimary: false,
      ),
    ],
  );

  testWidgets(
    'AlbumTrackRow highlights active track with PlayingBars and plays from index on tap',
    (tester) async {
      final notifier = _RecordingSessionNotifier(
        TacetSessionState(
          connected: true,
          selectedZoneId: 'z1',
          zones: [_playingZone(track1)],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(() => notifier),
          ],
          child: TacetMixScope(
            child: WidgetsApp(
              color: TacetColors.background,
              pageRouteBuilder: featureTestRoute,
              home: TacetPage(
                body: Column(
                  children: [
                    AlbumTrackRow(
                      album: album,
                      track: track1,
                      trackIndex: 0,
                      isRemote: false,
                      onAddRemoteTrack: (_) async {},
                    ),
                    AlbumTrackRow(
                      album: album,
                      track: track2,
                      trackIndex: 2,
                      isRemote: false,
                      onAddRemoteTrack: (_) async {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(PlayingBars), findsOneWidget);
      expect(find.text('So What'), findsOneWidget);
      expect(find.text('Bill Evans'), findsOneWidget);

      await tester.tap(find.text('Blue in Green'));
      await tester.pump();

      expect(notifier.played.length, 1);
      expect(notifier.played.single.$1, isA<AlbumQueueSource>());
      expect(notifier.played.single.$2, 2);
    },
  );

  testWidgets('AlbumDetailHeader plays, queues, and renders versions', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier(
      const TacetSessionState(connected: true),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(() => notifier),
        ],
        child: TacetMixScope(
          child: WidgetsApp(
            color: TacetColors.background,
            pageRouteBuilder: featureTestRoute,
            home: TacetPage(
              body: SingleChildScrollView(
                child: AlbumDetailHeader(
                  album: album,
                  trackIds: const {'t1', 't2'},
                  tracks: const [],
                  isWideHeader: false,
                  isRemote: false,
                  togglingLibrary: false,
                  savingPrimary: false,
                  backLabel: 'Albums',
                  onToggleRemoteLibrary: () {},
                  onMakePrimary: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Kind of Blue'), findsOneWidget);
    // The artist link carries the trailing separator (never a leading "·").
    expect(find.text('Miles Davis ·'), findsOneWidget);
    expect(find.text('Versions (2)'), findsOneWidget);
    expect(find.byType(TacetChip), findsNWidgets(2));

    await tester.tap(find.text('Play'));
    // Web: Play is the only labelled action; Queue is an icon circle.
    await tester.tap(find.bySemanticsLabel('Add Kind of Blue to queue'));
    await tester.pump();

    expect(notifier.played.length, 1);
    expect(notifier.queued.length, 1);
  });

  testWidgets('AlbumDetailHeader hero follows web ac2a87c: one pill, circles', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier(
      const TacetSessionState(connected: true),
    );
    // Remote album already in the library → the Library circle shows "Remove".
    const remoteAlbum = Album(
      id: 'qobuz:123',
      source: 'qobuz',
      title: 'Kind of Blue',
      artist: 'Miles Davis',
      trackCount: 5,
      provider: 'qobuz',
      externalId: 'qobuz:123',
      inLibrary: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(() => notifier),
        ],
        child: TacetMixScope(
          child: WidgetsApp(
            color: TacetColors.background,
            pageRouteBuilder: featureTestRoute,
            home: TacetPage(
              body: SingleChildScrollView(
                child: AlbumDetailHeader(
                  album: remoteAlbum,
                  trackIds: const {'t1', 't2'},
                  tracks: const [track2],
                  isWideHeader: false,
                  isRemote: true,
                  togglingLibrary: false,
                  savingPrimary: false,
                  backLabel: 'Albums',
                  onToggleRemoteLibrary: () {},
                  onMakePrimary: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Only Play carries a label; every other hero action is an icon circle.
    expect(find.text('Play'), findsOneWidget);
    // Play is always a pill (web's `rounded-full`), never a rounded rect.
    expect(
      tester
          .widget<TacetButton>(
            find.ancestor(
              of: find.text('Play'),
              matching: find.byType(TacetButton),
            ),
          )
          .pill,
      isTrue,
    );
    expect(find.text('Play Next'), findsNothing);
    expect(find.text('Queue'), findsNothing);
    expect(find.text('Start Album Radio from Kind of Blue'), findsNothing);
    // Web's order: Play Next → Add to Queue → Radio → Add to Playlist → Library.
    final order = [
      find.bySemanticsLabel('Play Kind of Blue next'),
      find.bySemanticsLabel('Add Kind of Blue to queue'),
      find.bySemanticsLabel('Start Album Radio from Kind of Blue'),
      find.bySemanticsLabel('Add Kind of Blue to playlist'),
      find.bySemanticsLabel('Remove from Library'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(
        tester.getCenter(order[i]).dx,
        greaterThan(tester.getCenter(order[i - 1]).dx),
        reason: 'circle #$i should follow circle #${i - 1}',
      );
    }
  });

  testWidgets('AlbumFooterMetadata renders metadata and opens credits sheet', (
    tester,
  ) async {
    expect(AlbumFooterMetadata.hasContent(album), isTrue);
    expect(
      AlbumFooterMetadata.hasContent(
        const Album(
          id: 'empty',
          source: 'local',
          title: 'Empty',
          artist: 'Nobody',
          trackCount: 0,
          provider: 'local',
        ),
      ),
      isFalse,
    );

    await tester.pumpWidget(
      TacetMixScope(
        child: WidgetsApp(
          color: TacetColors.background,
          pageRouteBuilder: featureTestRoute,
          home: const TacetPage(body: AlbumFooterMetadata(album: album)),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('1959-08-17 · Columbia'), findsOneWidget);
    expect(find.text('© 1959 Columbia Records'), findsOneWidget);

    await tester.tap(find.text('Credits'));
    await tester.pumpAndSettle();

    expect(find.text('Trumpet'), findsOneWidget);
    expect(find.text('Piano'), findsOneWidget);
    expect(find.text('Bill Evans'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close credits'));
    await tester.pumpAndSettle();
    expect(find.text('TRUMPET'), findsNothing);
  });

  testWidgets(
    'ArtistPopularTrackRow and StackedLibraryAlbumRow handle interactions',
    (tester) async {
      final notifier = _RecordingSessionNotifier(
        const TacetSessionState(connected: true),
      );
      var trackPlayed = false;
      var albumOpened = false;
      var releasePlayed = false;
      var releaseQueued = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(() => notifier),
          ],
          child: TacetMixScope(
            child: WidgetsApp(
              color: TacetColors.background,
              pageRouteBuilder: featureTestRoute,
              home: TacetPage(
                body: Column(
                  children: [
                    ArtistPopularTrackRow(
                      track: track1,
                      onPlay: () => trackPlayed = true,
                      onOpenAlbum: () => albumOpened = true,
                    ),
                    StackedLibraryAlbumRow(
                      album: album,
                      onOpen: () {},
                      onPlay: () => releasePlayed = true,
                      onQueue: () => releaseQueued = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(
        find.descendant(
          of: find.byType(ArtistPopularTrackRow),
          matching: find.text('Kind of Blue'),
        ),
      );
      expect(albumOpened, isTrue);
      expect(trackPlayed, isFalse);
      await tester.tap(find.text('So What'));
      await tester.tap(find.bySemanticsLabel('Play'));
      await tester.tap(find.bySemanticsLabel('Add to Queue'));
      await tester.pump();

      expect(trackPlayed, isTrue);
      expect(releasePlayed, isTrue);
      expect(releaseQueued, isTrue);
    },
  );
}
