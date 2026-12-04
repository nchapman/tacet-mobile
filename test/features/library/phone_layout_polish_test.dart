import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/library/songs_screen.dart';
import 'package:tacet_mobile/features/library/widgets/album_credits_sheet.dart';
import 'package:tacet_mobile/features/library/widgets/album_detail_header.dart';
import 'package:tacet_mobile/features/library/widgets/album_track_row.dart';
import 'package:tacet_mobile/features/library/widgets/artist_detail_sections.dart';
import 'package:tacet_mobile/features/search/widgets/search_result_widgets.dart';
import 'package:tacet_mobile/shared/ui/ui.dart' show TacetPage;

import 'test_routes.dart';

/// Phone-only layout polish ported from web `11ad22a`: below Tailwind `sm`
/// (640px) the search track rows drop their duration and the album hero drops
/// the record label (it still appears in the album credits footer).
class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

const _album = Album(
  id: 'local:album-1',
  source: 'local',
  title: 'Kind of Blue',
  artist: 'Miles Davis',
  trackCount: 2,
  label: 'Columbia',
  durationSec: 1000,
);

Track _track() => Track.fromJson(const {
  'id': 'local:t1',
  'source': 'local',
  'title': 'Blue in Green',
  'artist': 'Miles Davis',
  'album': 'Kind of Blue',
  'durationSec': 213.4,
  'mime': 'audio/flac',
  'ext': 'flac',
  'albumId': 'local:album-1',
});

Future<void> _setViewport(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tacetClientProvider.overrideWithValue(null),
        tacetSessionProvider.overrideWith(_IdleSession.new),
      ],
      child: TacetMixScope(
        child: WidgetsApp(
          color: TacetColors.background,
          pageRouteBuilder: featureTestRoute,
          home: TacetPage(body: child),
        ),
      ),
    ),
  );
  await tester.pump();
}

Widget _header() => SingleChildScrollView(
  child: AlbumDetailHeader(
    album: _album,
    trackIds: const {'local:t1', 'local:t2'},
    tracks: const [],
    isWideHeader: false,
    isRemote: false,
    togglingLibrary: false,
    savingPrimary: false,
    backLabel: 'Albums',
    onToggleRemoteLibrary: () {},
    onMakePrimary: () {},
  ),
);

void main() {
  group('web 11ad22a phone polish', () {
    testWidgets('album track row hides the duration on phones', (tester) async {
      await _setViewport(tester, 360);
      await _pump(
        tester,
        AlbumTrackRow(
          album: _album,
          track: _track(),
          trackIndex: 0,
          isRemote: false,
          onAddRemoteTrack: (_) async {},
        ),
      );
      expect(find.text('Blue in Green'), findsOneWidget);
      expect(find.text('3:33'), findsNothing);
    });

    testWidgets('album track row keeps the duration from sm up', (
      tester,
    ) async {
      await _setViewport(tester, 700);
      await _pump(
        tester,
        AlbumTrackRow(
          album: _album,
          track: _track(),
          trackIndex: 0,
          isRemote: false,
          onAddRemoteTrack: (_) async {},
        ),
      );
      expect(find.text('3:33'), findsOneWidget);
    });

    testWidgets('artist popular track row hides the duration on phones', (
      tester,
    ) async {
      await _setViewport(tester, 360);
      await _pump(
        tester,
        ArtistPopularTrackRow(track: _track(), onPlay: () {}),
      );
      expect(find.text('Blue in Green'), findsOneWidget);
      expect(find.text('3:33'), findsNothing);
      await _setViewport(tester, 700);
      await _pump(
        tester,
        ArtistPopularTrackRow(track: _track(), onPlay: () {}),
      );
      expect(find.text('3:33'), findsOneWidget);
    });

    testWidgets('songs row hides the duration below tablet width', (
      tester,
    ) async {
      await _setViewport(tester, 360);
      await _pump(tester, SongTrackRow(track: _track(), isTablet: false));
      expect(find.text('Blue in Green'), findsOneWidget);
      expect(find.text('3:33'), findsNothing);
      await _pump(tester, SongTrackRow(track: _track(), isTablet: true));
      expect(find.text('3:33'), findsOneWidget);
    });

    testWidgets('search track row hides the duration on phones', (
      tester,
    ) async {
      await _setViewport(tester, 360);
      await _pump(tester, SearchTrackRow(track: _track()));
      expect(find.text('Blue in Green'), findsOneWidget);
      expect(find.text('3:33'), findsNothing);
    });

    testWidgets('search track row keeps the duration from sm up', (
      tester,
    ) async {
      await _setViewport(tester, 700);
      await _pump(tester, SearchTrackRow(track: _track()));
      expect(find.text('3:33'), findsOneWidget);
    });

    testWidgets('search track row exposes an inline Song Radio trigger', (
      tester,
    ) async {
      await _setViewport(tester, 360);
      await _pump(tester, SearchTrackRow(track: _track()));
      expect(
        find.bySemanticsLabel('Start Song Radio from Blue in Green'),
        findsOneWidget,
      );
    });

    testWidgets('album hero hides the record label on phones', (tester) async {
      await _setViewport(tester, 360);
      await _pump(tester, _header());
      expect(find.text('Kind of Blue'), findsOneWidget);
      expect(find.textContaining('Columbia'), findsNothing);
    });

    testWidgets('credits sheet still shows the label without a release date', (
      tester,
    ) async {
      // The hero no longer surfaces the label on phones, so the credits
      // sheet is the only place it appears — it must not depend on a
      // release date (web: `[releaseDate, label].filter(Boolean)`).
      await _setViewport(tester, 360);
      await _pump(
        tester,
        const SingleChildScrollView(child: AlbumFooterMetadata(album: _album)),
      );
      expect(find.text('Columbia'), findsOneWidget);
    });

    testWidgets('album hero shows the record label from sm up', (tester) async {
      await _setViewport(tester, 700);
      await _pump(tester, _header());
      expect(find.textContaining('Columbia'), findsOneWidget);
    });
  });
}
