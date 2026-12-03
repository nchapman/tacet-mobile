import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/utils/formatters.dart';
import 'package:tacet_mobile/features/playlists/playlist_providers.dart';

Map<String, dynamic> _track(String id) => {
  'id': id,
  'source': 'local',
  'title': 'T-$id',
  'artist': 'Miles Davis',
  'album': 'Kind of Blue',
  'durationSec': 100,
  'mime': 'audio/flac',
  'ext': 'flac',
  'albumId': 'local:album-1',
};

Map<String, dynamic> _item(String id, int position, String trackId) => {
  'id': id,
  'position': position,
  'trackId': trackId,
  'addedAt': '2026-11-30T00:00:00Z',
  'available': true,
  'track': _track(trackId),
};

/// Wire shape of a three-track local playlist (flat, like Rust's
/// `#[serde(flatten)] summary`).
Map<String, dynamic> _detailJson() => {
  'id': 'pl-1',
  'source': 'local',
  'isReadOnly': false,
  'name': 'Evening Jazz',
  'trackCount': 3,
  'durationSec': 300,
  'createdAt': '2026-11-30T00:00:00Z',
  'updatedAt': '2026-12-01T00:00:00Z',
  'items': [_item('i1', 0, 'a'), _item('i2', 1, 'b'), _item('i3', 2, 'c')],
};

/// Records reorder requests; [gate] (if set) holds the response so tests can
/// observe the optimistic snapshot while the move is in flight.
class _ReorderRecorder {
  _ReorderRecorder({this.status = 200, this.gate});
  final int status;
  final Completer<void>? gate;
  final moves = <(String, String, int)>[];

  late final client = TacetClient(
    baseUrl: 'http://127.0.0.1:4320',
    httpClient: MockClient((req) async {
      // POST /api/v1/playlists/{playlistId}/tracks/{itemId}/move
      if (req.method == 'POST' && req.url.path.endsWith('/move')) {
        final parts = req.url.path.split('/');
        moves.add((
          parts[4],
          parts[6],
          (jsonDecode(req.body) as Map<String, dynamic>)['toPosition'] as int,
        ));
        if (gate != null) await gate!.future;
        if (status != 200) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'conflict', 'message': 'nope'},
            }),
            status,
          );
        }
      }
      return http.Response(jsonEncode(_detailJson()), 200);
    }),
  );
}

void main() {
  group('formatTotalDuration', () {
    test('matches web fmtTotalDuration', () {
      expect(formatTotalDuration(0), '');
      expect(formatTotalDuration(41 * 60 + 59), '42 min');
      expect(formatTotalDuration(65 * 60), '1 hr 5 min');
      expect(formatTotalDuration(120 * 60), '2 hr');
    });
  });

  group('PlaylistMutations.moveTrack', () {
    ProviderContainer build(_ReorderRecorder recorder) {
      final c = ProviderContainer(
        overrides: [tacetClientProvider.overrideWithValue(recorder.client)],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'optimistically reorders in flight, then confirms with the server copy',
      () async {
        final gate = Completer<void>();
        final recorder = _ReorderRecorder(gate: gate);
        addTearDown(recorder.client.close);
        final container = build(recorder);
        final previous = PlaylistDetail.fromJson(_detailJson());

        final future = container
            .read(playlistMutationsProvider)
            .moveTrack('pl-1', 'i3', 0, previous: previous);

        // In flight: the snapshot shows the moved track first with renumbered
        // positions, exactly like web's optimistic `nextItems`.
        final inFlight = container.read(playlistDetailOverrides)['pl-1'];
        expect(inFlight?.items.map((i) => i.id), ['i3', 'i1', 'i2']);
        expect(inFlight?.items.map((i) => i.position), [0, 1, 2]);
        expect(inFlight?.summary.trackCount, 3);

        gate.complete();
        final updated = await future;
        // Server copy wins (server still reports i1 first); the override is
        // dropped once the stream has re-emitted.
        await Future<void>.delayed(Duration.zero);
        expect(updated.items.first.id, 'i1');
        expect(container.read(playlistDetailOverrides), isEmpty);
        expect(recorder.moves, [('pl-1', 'i3', 0)]);
      },
    );

    test(
      'restores the previous order when the server rejects the move',
      () async {
        final gate = Completer<void>();
        final recorder = _ReorderRecorder(status: 409, gate: gate);
        addTearDown(recorder.client.close);
        final container = build(recorder);
        final previous = PlaylistDetail.fromJson(_detailJson());

        // Record every snapshot the overrides expose, in order.
        final seen = <List<String>?>[];
        container.listen(
          playlistDetailOverrides,
          (prev, next) =>
              seen.add(next['pl-1']?.items.map((i) => i.id).toList()),
          fireImmediately: true,
        );

        final future = container
            .read(playlistMutationsProvider)
            .moveTrack('pl-1', 'i1', 2, previous: previous);
        expect(
          container
              .read(playlistDetailOverrides)['pl-1']
              ?.items
              .map((i) => i.id),
          ['i2', 'i3', 'i1'],
          reason: 'optimistic while in flight',
        );
        gate.complete();
        await expectLater(future, throwsA(isA<TacetApiException>()));
        await Future<void>.delayed(Duration.zero);

        // Optimistic order → previous order restored → cleared once settled.
        expect(seen, [
          null,
          ['i2', 'i3', 'i1'],
          ['i1', 'i2', 'i3'],
          null,
        ]);
        expect(container.read(playlistDetailOverrides), isEmpty);
      },
    );

    test('no-ops when the target position equals the current one', () async {
      final recorder = _ReorderRecorder();
      addTearDown(recorder.client.close);
      final container = build(recorder);
      final previous = PlaylistDetail.fromJson(_detailJson());
      final res = await container
          .read(playlistMutationsProvider)
          .moveTrack('pl-1', 'i2', 1, previous: previous);
      expect(identical(res, previous), isTrue);
      expect(recorder.moves, isEmpty);
      expect(container.read(playlistDetailOverrides), isEmpty);
    });
  });

  group('PlaylistSummary.copyWith', () {
    test('preserves identity fields and overrides totals', () {
      final s = PlaylistDetail.fromJson(_detailJson()).summary;
      final copy = s.copyWith(trackCount: 10, durationSec: 1);
      expect(copy.id, s.id);
      expect(copy.source, s.source);
      expect(copy.createdAt, s.createdAt);
      expect(copy.trackCount, 10);
      expect(copy.durationSec, 1);
    });
  });
}
