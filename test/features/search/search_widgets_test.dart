import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/search/widgets/search_result_widgets.dart';
import 'package:tacet_mobile/shared/ui/ui.dart' show TacetPage;

import '../library/test_routes.dart';

class _RecordingSessionNotifier extends TacetSessionNotifier {
  final List<QueueSource> played = [];
  final List<(QueueSource, QueuePosition)> queued = [];

  @override
  TacetSessionState build() => const TacetSessionState(connected: true);

  @override
  Future<bool> playSource(QueueSource source, {int? startIndex}) async {
    played.add(source);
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

void main() {
  testWidgets('SearchTrackRow displays track metadata and plays on tap', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier();
    const track = Track(
      id: 't-10',
      source: 'local',
      title: 'So What',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      albumId: 'a-10',
      mime: 'audio/flac',
      ext: 'flac',
      durationSec: 562,
      provider: 'local',
      explicit: true,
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
            home: const TacetPage(body: SearchTrackRow(track: track)),
          ),
        ),
      ),
    );

    expect(find.text('So What'), findsOneWidget);
    expect(find.text('Miles Davis · Kind of Blue'), findsOneWidget);
    expect(find.text('9:22'), findsOneWidget);
    expect(find.text('E'), findsOneWidget);

    await tester.tap(find.text('So What'));
    await tester.pump();
    expect(notifier.played.length, 1);
    expect((notifier.played.first as TracksQueueSource).trackIds, ['t-10']);
  });

  testWidgets('TopResultCard renders album, track, and artist variants', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier();
    const album = Album(
      id: 'a-1',
      source: 'local',
      title: 'Kind of Blue',
      artist: 'Miles Davis',
      trackCount: 5,
      provider: 'local',
    );
    const track = Track(
      id: 't-1',
      source: 'local',
      title: 'Freddie Freeloader',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      mime: 'audio/flac',
      ext: 'flac',
      durationSec: 586,
      provider: 'local',
    );
    const artist = ArtistSummary(
      name: 'Miles Davis',
      albumCount: 12,
      trackCount: 94,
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
            home: const TacetPage(
              body: Column(
                children: [
                  TopResultCard(
                    result: TopSearchResult(
                      type: 'album',
                      score: 1.0,
                      album: album,
                    ),
                  ),
                  TopResultCard(
                    result: TopSearchResult(
                      type: 'track',
                      score: 1.0,
                      track: track,
                    ),
                  ),
                  TopResultCard(
                    result: TopSearchResult(
                      type: 'artist',
                      score: 1.0,
                      artist: artist,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('ALBUM'), findsOneWidget);
    expect(find.text('SONG'), findsOneWidget);
    expect(find.text('ARTIST'), findsOneWidget);
    expect(find.text('12 albums · 94 tracks'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Play').first);
    await tester.tap(find.bySemanticsLabel('Add to Queue').first);
    await tester.pump();

    expect(notifier.played.single, isA<AlbumQueueSource>());
    expect(notifier.queued.single.$1, isA<AlbumQueueSource>());

    await tester.tap(find.text('Freddie Freeloader'));
    await tester.pump();
    expect((notifier.played.last as TracksQueueSource).trackIds, ['t-1']);
  });
}
