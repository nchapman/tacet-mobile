import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/debug_mode.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/shell/queue_related_tab.dart';

/// Model not loaded → web's default similar mode is "smart".
class _ModelOffSession extends TacetSessionNotifier {
  final played = <String>[];
  final queued = <(String, QueuePosition)>[];

  @override
  Future<bool> playSource(QueueSource source, {int startIndex = 0}) async {
    played.add((source as TracksQueueSource).trackIds.single);
    return true;
  }

  @override
  Future<bool> addSource(
    QueueSource source, {
    QueuePosition position = QueuePosition.end,
    bool autoplay = true,
  }) async {
    queued.add(((source as TracksQueueSource).trackIds.single, position));
    return true;
  }

  @override
  TacetSessionState build() => const TacetSessionState(
    connected: true,
    recommendStatus: RecommendStatus(
      enabled: true,
      variant: RecommendBundleVariant.mini,
      approxSizeMb: 527,
      bundleReady: true,
      loaded: false,
      loading: false,
      downloading: false,
      hasVibe: false,
      hasAcarec: false,
    ),
  );
}

class _DebugOn extends DebugModeNotifier {
  @override
  bool build() => true;
}

Map<String, dynamic> _track(String id, String title) => {
  'id': id,
  'source': 'local',
  'title': title,
  'artist': 'Miles Davis',
  'album': 'Kind of Blue',
  'durationSec': 213.4,
};

/// Records every request (path, query, and POST body) against a server whose
/// similar-tracks responses are always empty with two advertised modes, and
/// whose Radio preview returns two tracks plus the seed.
class _Harness {
  final requests = <String>[];
  final session = _ModelOffSession();

  late final client = TacetClient(
    baseUrl: 'http://127.0.0.1:4320',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      final query = req.url.query;
      // GETs carry their params in the query; the Radio preview is a POST
      // with a JSON body.
      requests.add(
        '$path${query.isEmpty ? '' : '?$query'}'
        '${req.body.isEmpty ? '' : ' ${req.body}'}',
      );
      if (path.endsWith('/similar')) {
        return http.Response(
          jsonEncode({
            'items': <Object>[],
            'availableModes': ['smart', 'qobuz'],
          }),
          200,
        );
      }
      if (path == '/api/v1/radio/preview') {
        return http.Response(
          jsonEncode({
            'tracks': [
              _track('r1', 'Radio One'),
              // The seed track is filtered out of the fallback.
              _track('t1', 'Current Track'),
              _track('r2', 'Radio Two'),
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 500);
    }),
  );

  Iterable<String> similar() => requests.where((r) => r.contains('/similar'));

  Iterable<String> previews() =>
      requests.where((r) => r.contains('/radio/preview'));

  Future<void> pump(WidgetTester tester, {String trackId = 't1'}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(client),
          tacetSessionProvider.overrideWith(() => session),
          debugModeProvider.overrideWith(_DebugOn.new),
        ],
        child: TacetMixScope(
          child: MaterialApp(
            theme: TacetTheme.dark(),
            home: Scaffold(body: QueueRelatedTab(currentTrackId: trackId)),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
}

/// Mirrors `web/src/components/player/QueueRelatedTab.tsx`: one unified similar
/// query per mode (`RELATED_LIMIT = 20`), a Radio *preview* (`limit: 25`) only
/// in the blended modes when that is empty, the mode selector only in
/// Developer Mode with more than one advertised mode, and a mode picked for
/// one track not sticking to the next.
void main() {
  testWidgets(
    'queries the default mode (limit 20) and falls back to the Radio preview (limit 25)',
    (tester) async {
      final h = _Harness();
      addTearDown(h.client.close);
      await h.pump(tester);
      expect(tester.takeException(), isNull);

      expect(h.similar(), hasLength(1));
      expect(h.similar().single, contains('mode=smart'));
      expect(h.similar().single, contains('limit=20'));
      expect(h.previews(), hasLength(1));
      expect(h.previews().single, contains('"limit":25'));
      expect(h.previews().single, contains('"kind":"track"'));
      expect(h.previews().single, contains('"id":"t1"'));

      expect(find.text('Radio One'), findsOneWidget);
      expect(find.text('Radio Two'), findsOneWidget);
      expect(find.text('Current Track'), findsNothing);
      // Developer mode + two advertised modes → selector with those modes.
      expect(find.text('Smart'), findsOneWidget);
      expect(find.text('Qobuz'), findsOneWidget);
      expect(find.text('Personalized'), findsNothing);
    },
  );

  testWidgets('suggested row menu plays or queues only the selected track', (
    tester,
  ) async {
    final h = _Harness();
    addTearDown(h.client.close);
    await h.pump(tester);

    await tester.tap(find.bySemanticsLabel('More actions for Radio Two'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play Next'));
    await tester.pumpAndSettle();
    expect(h.session.queued, [('r2', QueuePosition.next)]);
    expect(h.session.played, isEmpty);
    expect(find.bySemanticsLabel('Added to queue'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('More actions for Radio One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play Now'));
    await tester.pumpAndSettle();
    expect(h.session.played, ['r1']);
    expect(h.session.queued, hasLength(1));
    expect(find.text('Play Now'), findsNothing);
  });

  testWidgets('Qobuz mode never falls back to Radio and uses the web copy', (
    tester,
  ) async {
    final h = _Harness();
    addTearDown(h.client.close);
    await h.pump(tester);
    await tester.tap(find.text('Qobuz'));
    await _Harness.settle(tester);
    expect(tester.takeException(), isNull);

    expect(
      h.similar().last,
      contains('mode=qobuz'),
      reason: 'switching modes re-queries under the selection',
    );
    expect(h.previews(), hasLength(1), reason: 'only the smart-mode fetch');
    expect(find.text('No suggested tracks found'), findsOneWidget);
    expect(
      find.text('No similar tracks found for this source.'),
      findsOneWidget,
    );
    expect(
      find.text('Connect Qobuz in Settings to discover similar tracks.'),
      findsNothing,
    );
  });

  testWidgets('a mode picked for one track does not stick to the next', (
    tester,
  ) async {
    final h = _Harness();
    addTearDown(h.client.close);
    await h.pump(tester);
    await tester.tap(find.text('Qobuz'));
    await _Harness.settle(tester);
    expect(h.similar().last, contains('mode=qobuz'));

    // Same tab, new current track (web scopes userSelection to its seedKey).
    await h.pump(tester, trackId: 't2');
    expect(tester.takeException(), isNull);
    expect(
      h.similar().where((r) => r.contains('/tracks/t2/')).single,
      contains('mode=smart'),
      reason: 'the new track starts from the default mode again',
    );
  });
}
