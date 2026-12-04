import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' show DefaultMaterialLocalizations;
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/layout/breakpoints.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/playlists/playlist_card.dart';
import 'package:tacet_mobile/features/playlists/playlist_detail_screen.dart';
import 'package:tacet_mobile/features/playlists/playlist_providers.dart';
import 'package:tacet_mobile/features/playlists/playlists_screen.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';
import 'package:tacet_mobile/shared/widgets/add_to_playlist_dialog.dart';

import '../library/test_routes.dart';

class _IdleSession extends TacetSessionNotifier {
  _IdleSession({this.qobuz = false});
  final bool qobuz;

  @override
  TacetSessionState build() => TacetSessionState(
    connected: true,
    qobuzStatus: QobuzStatus(
      configured: qobuz,
      authenticated: qobuz,
      maxFormatId: 0,
      maxQuality: '',
    ),
  );
}

Map<String, dynamic> _track(
  String id,
  String title, {
  String source = 'local',
}) => {
  'id': id,
  'source': source,
  'title': title,
  'artist': 'Miles Davis',
  'album': 'Kind of Blue',
  'durationSec': 213.4,
  'mime': 'audio/flac',
  'ext': 'flac',
  'albumId': 'local:album-1',
};

Map<String, dynamic> _summaryJson(
  String id, {
  String name = 'Evening Jazz',
  String source = 'local',
  bool isReadOnly = false,
  int trackCount = 2,
  List<String> mosaic = const [],
}) => {
  'id': id,
  'source': source,
  'isReadOnly': isReadOnly,
  'name': name,
  'trackCount': trackCount,
  'durationSec': 3720,
  'createdAt': '2026-11-30T00:00:00Z',
  'updatedAt': '2026-12-01T00:00:00Z',
  'mosaicArtworkUrls': mosaic,
};

Map<String, dynamic> _item(String id, int position, String trackId) => {
  'id': id,
  'position': position,
  'trackId': trackId,
  'addedAt': '2026-11-30T00:00:00Z',
  'available': true,
  'notSynced': false,
  'track': _track(trackId, 'T-$trackId'),
};

Map<String, dynamic> _detailJson({bool isReadOnly = false}) => {
  ..._summaryJson('pl-1', isReadOnly: isReadOnly, trackCount: 3),
  'description': 'Wind down',
  'items': [
    {..._item('i1', 0, 'a'), 'notSynced': true},
    _item('i2', 1, 'b'),
    {..._item('i3', 2, 'c'), 'track': _track('c', 'T-c', source: 'qobuz')},
  ],
};

/// Captures every request; answers playlist endpoints from the given data.
class _Server {
  _Server({
    this.playlists = const [],
    Map<String, dynamic>? detail,
    this.qobuz = false,
  }) : detail = detail ?? _detailJson();

  final List<Map<String, dynamic>> playlists;
  final Map<String, dynamic> detail;
  final bool qobuz;
  final requests = <(String, String, String)>[]; // method, path, body

  List<Map<String, dynamic>> suggested = [];

  /// Number of leading `/suggestions` requests to fail (then succeed).
  int suggestionsFailures = 0;

  late final client = TacetClient(
    baseUrl: 'http://127.0.0.1:4320',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      // Record path + query so scope/exclude assertions are possible.
      final target = '$path${req.url.query.isEmpty ? '' : '?${req.url.query}'}';
      requests.add((req.method, target, req.body));
      if (path == '/api/v1/playlists' && req.method == 'GET') {
        return http.Response(
          jsonEncode({'playlists': playlists, 'total': playlists.length}),
          200,
        );
      }
      if (path == '/api/v1/playlists' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            ..._summaryJson(
              'pl-new',
              name: body['name'] as String,
              trackCount: 1,
            ),
            'items': [
              _item(
                'n1',
                0,
                ((body['tracks'] as List).single
                        as Map<String, dynamic>)['trackId']
                    as String,
              ),
            ],
          }),
          200,
        );
      }
      if (path == '/api/v1/playlists/sync' && req.method == 'POST') {
        return http.Response(
          jsonEncode({
            'playlists': playlists,
            'total': playlists.length,
            'synced': 2,
          }),
          200,
        );
      }
      if (path == '/api/v1/playlists/pl-1' && req.method == 'GET') {
        return http.Response(jsonEncode(detail), 200);
      }
      if (path == '/api/v1/playlists/pl-1' && req.method == 'PATCH') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            ...detail,
            'source': body['syncToQobuz'] == true ? 'qobuz' : 'local',
          }),
          200,
        );
      }
      if (path.endsWith('/tracks/i2/move') && req.method == 'POST') {
        return http.Response(jsonEncode(detail), 200);
      }
      if (path.contains('/suggestions') && req.method == 'GET') {
        if (suggestionsFailures > 0) {
          suggestionsFailures--;
          return http.Response('{}', 500);
        }
        return http.Response(
          jsonEncode({'tracks': suggested, 'total': suggested.length}),
          200,
        );
      }
      if (path.endsWith('/tracks') && req.method == 'POST') {
        return http.Response(
          jsonEncode({
            'playlist': detail,
            'added': 1,
            'skipped': 0,
            'localOnly': 0,
          }),
          200,
        );
      }
      return http.Response('{}', 500);
    }),
  );

  List<String> get paths => requests.map((r) => r.$2).toList();
}

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
  required Widget home,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tacetClientProvider.overrideWithValue(server.client),
        tacetSessionProvider.overrideWith(
          () => _IdleSession(qobuz: server.qobuz),
        ),
      ],
      child: TacetMixScope(
        child: WidgetsApp(
          color: TacetColors.background,
          localizationsDelegates: const [DefaultMaterialLocalizations.delegate],
          pageRouteBuilder: featureTestRoute,
          home: TacetPage(body: home),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Widget _detailScreen() => const PlaylistDetailScreen(playlistId: 'pl-1');

void main() {
  testWidgets(
    'playlist card opens once and plays independently by tap or keyboard',
    (tester) async {
      final server = _Server();
      addTearDown(server.client.close);
      var opens = 0;
      var plays = 0;
      await _pump(
        tester,
        server,
        home: Center(
          child: SizedBox(
            width: 180,
            height: 220,
            child: PlaylistCard(
              playlist: PlaylistSummary.fromJson(_summaryJson('p1')),
              onOpen: () => opens++,
              onPlay: () => plays++,
            ),
          ),
        ),
      );

      for (final key in [LogicalKeyboardKey.tab, LogicalKeyboardKey.enter]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      expect((opens, plays), (1, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect((opens, plays), (1, 1));

      await tester.tap(find.byIcon(LucideIcons.listMusic));
      await tester.tap(find.text('Evening Jazz'));
      await tester.tap(find.bySemanticsLabel('Play Evening Jazz'));
      expect((opens, plays), (3, 2));
    },
  );

  group('PlaylistsScreen', () {
    testWidgets('renders the grid with name, source and duration subtitles', (
      tester,
    ) async {
      final server = _Server(
        playlists: [
          _summaryJson('p1', name: 'Road Trip'),
          _summaryJson('p2', name: 'Jazz', source: 'qobuz'),
        ],
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());

      expect(find.text('Road Trip'), findsOneWidget);
      expect(find.text('Jazz'), findsOneWidget);
      expect(find.text('2 tracks · 1 hr 2 min'), findsOneWidget);
      // Source is only annotated for Qobuz playlists.
      expect(find.text('Qobuz · 2 tracks · 1 hr 2 min'), findsOneWidget);
      // Qobuz playlists exist → the All/Local/Qobuz pill is shown.
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Local'), findsOneWidget);
      expect(find.text('Qobuz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pulling a short playlist grid fetches updated playlists', (
      tester,
    ) async {
      final server = _Server(
        playlists: [_summaryJson('p1', name: 'Road Trip')],
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());
      expect(find.text('Road Trip'), findsOneWidget);

      server.playlists.add(_summaryJson('p2', name: 'Jazz'));
      await tester.timedDrag(
        find.byType(CustomScrollView),
        const Offset(0, 180),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jazz'), findsOneWidget);
    });

    testWidgets('hides the source pill when no Qobuz playlists exist', (
      tester,
    ) async {
      final server = _Server(playlists: [_summaryJson('p1')]);
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());
      expect(find.text('All'), findsNothing);
      expect(find.text('Local'), findsNothing);
    });

    testWidgets('filters to Qobuz playlists when the pill is tapped', (
      tester,
    ) async {
      final server = _Server(
        playlists: [
          _summaryJson('p1', name: 'Road Trip'),
          _summaryJson('p2', name: 'Jazz', source: 'qobuz'),
        ],
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());
      expect(find.bySemanticsLabel('Playlist source'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('All')),
        isSemantics(isSelected: true),
      );
      await tester.tap(find.text('Qobuz'));
      await tester.pumpAndSettle();
      expect(find.text('Jazz'), findsOneWidget);
      expect(find.text('Road Trip'), findsNothing);
    });

    testWidgets('shows the Sync Qobuz button only when connected', (
      tester,
    ) async {
      final server = _Server(playlists: [_summaryJson('p1')]);
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());
      expect(find.bySemanticsLabel('Sync Qobuz playlists'), findsNothing);
    });

    testWidgets('header actions fit on a phone with Qobuz connected', (
      tester,
    ) async {
      // Regression: the source pill, sync button and "New Playlist" all in
      // the title row overflowed a 390pt phone by 100+px, clipping the
      // primary action off-screen.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final server = _Server(
        playlists: [
          _summaryJson('p1'),
          _summaryJson('p2', source: 'qobuz'),
        ],
        qobuz: true,
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());

      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Sync Qobuz playlists'), findsOneWidget);
      expect(find.text('New Playlist').hitTestable(), findsOneWidget);
    });

    testWidgets('header keeps actions at the right edge when there is room', (
      tester,
    ) async {
      // Regression: the wrapping title row shrink-wrapped, so on wide
      // layouts the sync and "New Playlist" actions hugged the title instead
      // of sitting at the right edge like web's justify-between header.
      const width = 1024.0;
      tester.view.physicalSize = const Size(width, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final server = _Server(playlists: [_summaryJson('p1')], qobuz: true);
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());

      expect(find.bySemanticsLabel('Sync Qobuz playlists'), findsOneWidget);
      // On tablets the header has no speaker button, so the trailing action
      // group is the rightmost element.
      final hPad = TacetBreakpoints.pageHorizontalPadding(width);
      expect(
        tester.getTopRight(find.widgetWithText(TacetButton, 'New Playlist')).dx,
        moreOrLessEquals(width - hPad, epsilon: 0.5),
      );
    });

    testWidgets('empty state offers to create the first playlist', (
      tester,
    ) async {
      final server = _Server();
      addTearDown(server.client.close);
      await _pump(tester, server, home: const PlaylistsScreen());
      expect(find.text('No playlists yet'), findsOneWidget);
      expect(find.text('Create your first playlist'), findsOneWidget);
      expect(
        tester
            .widget<TacetButton>(
              find.ancestor(
                of: find.text('Create your first playlist'),
                matching: find.byType(TacetButton),
              ),
            )
            .pill,
        isTrue,
        reason: 'web: the empty-state CTA is a rounded-full pill',
      );
    });
  });

  group('PlaylistDetailScreen', () {
    testWidgets('renders hero meta, badges and reorder/remove controls', (
      tester,
    ) async {
      final server = _Server();
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());

      expect(find.text('Evening Jazz'), findsWidgets);
      expect(find.text('Wind down'), findsOneWidget);
      expect(find.text('3 tracks · 1 hr 2 min'), findsOneWidget);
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
      // Web: Play is the only labelled action; the rest are icon circles.
      expect(find.bySemanticsLabel('Play next'), findsOneWidget);
      expect(find.bySemanticsLabel('Add to queue'), findsOneWidget);
      expect(find.bySemanticsLabel('Duplicate playlist'), findsOneWidget);
      expect(find.text('Play Next'), findsNothing);
      expect(
        find.bySemanticsLabel('Sync to Qobuz'),
        findsNothing,
        reason: 'Qobuz not connected',
      );
      expect(
        find.bySemanticsLabel('Local only, not synced to Qobuz'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Qobuz track'), findsOneWidget);
      expect(find.bySemanticsLabel('Move T-b down'), findsOneWidget);
      expect(find.bySemanticsLabel('Move T-b up'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove T-b from playlist'), findsOneWidget);
      expect(find.text('Recommended Songs'), findsOneWidget);
      // Web wording: hero eyebrow, scope pill only with Qobuz, and the row
      // actions (Play Next / Add to Queue / Song Radio) on editable rows too.
      expect(find.text('Playlist'), findsOneWidget);
      expect(find.text('All'), findsNothing);
      for (final title in ['T-a', 'T-b', 'T-c']) {
        expect(
          find.bySemanticsLabel('More actions for $title'),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('read-only Qobuz status fits beside the cover on a phone', (
      tester,
    ) async {
      // Regression: the "Synced from Qobuz (read-only)" text pill overflowed
      // the narrow column beside the cover. Web shows an icon-only circle.
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final server = _Server(
        detail: {..._detailJson(isReadOnly: true), 'source': 'qobuz'},
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());

      expect(tester.takeException(), isNull);
      expect(
        find.bySemanticsLabel('Synced from Qobuz (read-only)'),
        findsOneWidget,
      );
      expect(find.text('Synced from Qobuz (read-only)'), findsNothing);
    });

    testWidgets('delete confirm uses the web "Yes" label', (tester) async {
      final server = _Server();
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());

      await tester.tap(find.bySemanticsLabel('Delete playlist'));
      await tester.pumpAndSettle();
      expect(find.text('Delete?'), findsOneWidget);
      expect(find.text('Yes'), findsOneWidget);
      // The trash button is replaced by the confirm while it is showing.
      expect(find.bySemanticsLabel('Delete playlist'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Cancel delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete?'), findsNothing);
      expect(find.bySemanticsLabel('Cancel delete'), findsNothing);
    });

    testWidgets('unavailable rows show the web badge and no row actions', (
      tester,
    ) async {
      final server = _Server(
        detail: _detailJson()
          ..['items'] = [
            _item('i1', 0, 'a'),
            {..._item('i2', 1, 'b'), 'available': false},
          ],
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());

      expect(find.text('Unavailable'), findsOneWidget);
      // Only the available row gets a TrackOverflowMenu.
      expect(find.bySemanticsLabel('More actions for T-a'), findsOneWidget);
      expect(find.bySemanticsLabel('More actions for T-b'), findsNothing);
      // Tapping the unavailable row does not start playback.
      await tester.tap(find.text('T-b'));
      await tester.pumpAndSettle();
      expect(
        server.requests.where((r) => r.$1 == 'POST'),
        isEmpty,
        reason: 'unavailable rows must not enqueue anything',
      );
    });

    testWidgets('duplicate dialog matches the web defaults', (tester) async {
      final server = _Server(
        qobuz: true,
        detail: _detailJson()
          ..['source'] = 'qobuz'
          ..['name'] = 'L' * 170,
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());

      await tester.tap(find.bySemanticsLabel('Duplicate playlist'));
      await tester.pumpAndSettle();
      expect(find.text('Duplicate Playlist'), findsOneWidget);
      expect(find.text('3 tracks'), findsOneWidget);
      // Name is clamped to 160 chars including the " (Copy)" suffix.
      final field = tester.widget<TacetTextField>(find.byType(TacetTextField));
      expect(field.controller!.text.length, 160);
      expect(field.controller!.text, endsWith(' (Copy)'));
      // Qobuz source + connected: sync defaults on.
      expect(
        tester.widget<RemixSwitch>(find.byType(RemixSwitch)).selected,
        isTrue,
      );
      // Blank name disables Duplicate (web: `disabled={!dupName.trim() || saving}`).
      final submit = find.ancestor(
        of: find.descendant(
          of: find.byType(TacetDialog),
          matching: find.text('Duplicate'),
        ),
        matching: find.byType(TacetButton),
      );
      expect(tester.widget<TacetButton>(submit).enabled, isTrue);
      await tester.enterText(find.byType(TacetTextField), '   ');
      await tester.pumpAndSettle();
      expect(tester.widget<TacetButton>(submit).enabled, isFalse);
    });

    testWidgets('reorder sends a 0-based toPosition', (tester) async {
      final server = _Server();
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());
      await tester.tap(find.bySemanticsLabel('Move T-b up'));
      await tester.pumpAndSettle();
      final move = server.requests.firstWhere(
        (r) => r.$2.endsWith('/tracks/i2/move'),
      );
      expect(move.$1, 'POST');
      expect(jsonDecode(move.$3), {'toPosition': 0});
    });

    testWidgets(
      'Qobuz-connected local playlist: inline confirm then sync request',
      (tester) async {
        final server = _Server(qobuz: true);
        addTearDown(server.client.close);
        await _pump(tester, server, home: _detailScreen());
        await tester.tap(find.bySemanticsLabel('Sync to Qobuz'));
        await tester.pump();
        expect(find.text('Sync this playlist to Qobuz?'), findsOneWidget);
        expect(find.text('Sync'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Cancel syncing to Qobuz'),
          findsOneWidget,
        );

        await tester.tap(find.bySemanticsLabel('Confirm'));
        await tester.pumpAndSettle();

        final patch = server.requests.singleWhere(
          (r) => r.$1 == 'PATCH' && r.$2 == '/api/v1/playlists/pl-1',
        );
        expect(jsonDecode(patch.$3), {'syncToQobuz': true});
        final container = ProviderScope.containerOf(
          tester.element(find.byType(WidgetsApp)),
        );
        final toast = container.read(tacetToastProvider).single;
        expect(toast.title, 'Synced to Qobuz');
        expect(toast.detail, 'Evening Jazz');
        // Confirmed → the sync circle now shows web's synced icon (Cloud).
        expect(
          find.descendant(
            of: find.bySemanticsLabel('Sync to Qobuz'),
            matching: find.byIcon(LucideIcons.cloud),
          ),
          findsOneWidget,
        );
        expect(find.text('Sync this playlist to Qobuz?'), findsNothing);
      },
    );

    testWidgets(
      'Recommended Songs: tapping All selects scope=all (not the default)',
      (tester) async {
        // Web renders the scope pill only when Qobuz is connected.
        final server = _Server(qobuz: true);
        server.suggested = [_track('s1', 'Suggest One')];
        addTearDown(server.client.close);
        await _pump(tester, server, home: _detailScreen());

        expect(
          find.bySemanticsLabel('Recommended songs scope'),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(find.text('Local')),
          isSemantics(isSelected: true),
        );
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        final last = server.requests.lastWhere(
          (r) => r.$2.contains('/suggestions'),
        );
        expect(last.$2, contains('scope=all'));
      },
    );

    testWidgets('read-only Qobuz playlist hides edit controls', (tester) async {
      final server = _Server(
        qobuz: true,
        detail: _detailJson(isReadOnly: true)..['source'] = 'qobuz',
      );
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());
      expect(
        find.bySemanticsLabel('Synced from Qobuz (read-only)'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Move T-b up'), findsNothing);
      expect(find.bySemanticsLabel('Remove T-b from playlist'), findsNothing);
      expect(find.bySemanticsLabel('Edit playlist'), findsNothing);
      expect(find.text('Recommended Songs'), findsNothing);
    });

    testWidgets('Recommended Songs: Refresh retries after a failed load', (
      tester,
    ) async {
      // Every attempt fails, including Riverpod's automatic retries.
      final server = _Server()..suggestionsFailures = 20;
      server.suggested = [_track('s1', 'Suggest One')];
      addTearDown(server.client.close);
      await _pump(tester, server, home: _detailScreen());
      // Riverpod 3 retries providers with backoff (200ms doubling to 6.4s,
      // 10 times) before surfacing the error; run the fake clock past that.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      // Web copy for the error state, which promises a working Refresh.
      expect(
        find.text(
          "Couldn't load recommendations — click Refresh to try again.",
        ),
        findsOneWidget,
      );
      final failedAttempts = server.requests
          .where((r) => r.$2.contains('/suggestions'))
          .length;
      expect(failedAttempts, greaterThan(1));

      // The network is back; Refresh issues a fresh request that succeeds.
      server.suggestionsFailures = 0;
      await tester.tap(find.bySemanticsLabel('Refresh recommended songs'));
      await tester.pumpAndSettle();
      expect(
        server.requests.where((r) => r.$2.contains('/suggestions')).length,
        greaterThan(failedAttempts),
        reason: 'Refresh must re-request after a failed load',
      );
      expect(find.text('Suggest One'), findsOneWidget);
    });

    testWidgets(
      'Recommended Songs: scope pill defaults by source and Refresh excludes shown ids',
      (tester) async {
        final server = _Server();
        server.suggested = [
          _track('s1', 'Suggest One'),
          _track('s2', 'Suggest Two'),
        ];
        addTearDown(server.client.close);
        await _pump(tester, server, home: _detailScreen());

        expect(find.text('Suggest One'), findsOneWidget);
        final first = server.requests.firstWhere(
          (r) => r.$2.contains('/suggestions'),
        );
        // Local playlist → default scope is `local` (web mirrors this).
        expect(
          first.$2,
          '/api/v1/playlists/pl-1/suggestions?limit=12&scope=local',
        );
        expect(server.suggested.length, 2);

        await tester.tap(find.bySemanticsLabel('Refresh recommended songs'));
        await tester.pumpAndSettle();
        final last = server.requests.lastWhere(
          (r) => r.$2.contains('/suggestions'),
        );
        // Refresh excludes the ids just shown (comma-joined, capped at 60).
        expect(
          last.$2,
          '/api/v1/playlists/pl-1/suggestions?limit=12&scope=local&exclude=s1%2Cs2',
        );
      },
    );
  });

  group('AddToPlaylistDialog', () {
    testWidgets('adding to an existing playlist shows the web toast', (
      tester,
    ) async {
      final server = _Server(
        playlists: [_summaryJson('p1', name: 'Road Trip')],
      );
      addTearDown(server.client.close);
      await _pump(
        tester,
        server,
        home: Builder(
          builder: (context) => Center(
            child: TacetButton.primary(
              label: 'Open',
              onPressed: () => showAddToPlaylistDialog(
                context,
                tracks: [
                  PlaylistTrackInput.fromTrack(
                    Track.fromJson(_track('a', 'Blue in Green')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Add to Playlist'), findsOneWidget);
      expect(find.text('1 track selected'), findsOneWidget);
      expect(find.text('Existing Playlists'), findsOneWidget);
      expect(find.text('New playlist name…'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Sync to Qobuz'),
        findsNothing,
        reason: 'Qobux not connected',
      );

      await tester.tap(find.text('Road Trip'));
      await tester.pumpAndSettle();

      final add = server.requests.firstWhere(
        (r) => r.$2 == '/api/v1/playlists/p1/tracks',
      );
      final body = jsonDecode(add.$3) as Map<String, dynamic>;
      expect(body['allowDuplicates'], false);
      expect(
        ((body['tracks'] as List).single as Map<String, dynamic>)['trackId'],
        'a',
      );
      final container = ProviderScope.containerOf(
        tester.element(
          find.byType(PlaylistsScreen).evaluate().isEmpty
              ? find.byType(WidgetsApp)
              : find.byType(PlaylistsScreen),
        ),
      );
      final toasts = container.read(tacetToastProvider);
      expect(toasts.single.title, 'Added to Playlist');
      expect(toasts.single.detail, 'Road Trip');
    });

    testWidgets('creating a playlist with a track shows Saved to Playlist', (
      tester,
    ) async {
      final server = _Server();
      addTearDown(server.client.close);
      await _pump(
        tester,
        server,
        home: Builder(
          builder: (context) => Center(
            child: TacetButton.primary(
              label: 'Open',
              onPressed: () => showAddToPlaylistDialog(
                context,
                tracks: [
                  PlaylistTrackInput.fromTrack(
                    Track.fromJson(_track('a', 'Blue in Green')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TacetTextField), 'Late Night');
      await tester.pump();
      await tester.ensureVisible(find.widgetWithText(TacetButton, 'Create'));
      await tester.tap(
        find.widgetWithText(TacetButton, 'Create'),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      final create = server.requests.firstWhere(
        (r) => r.$1 == 'POST' && r.$2 == '/api/v1/playlists',
      );
      expect(create.$2, '/api/v1/playlists');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WidgetsApp)),
      );
      expect(
        container.read(tacetToastProvider).single.title,
        'Saved to Playlist',
      );
      expect(
        container.read(tacetToastProvider).single.detail,
        '1 track · Late Night',
      );
    });
  });

  // Keep the analyzer happy about the unused import target used only for
  // the route-builder type in the real app.
  test('route helpers encode playlist ids', () {
    expect(playlistPath('a/b'), '/playlists/a%2Fb');
  });
}
