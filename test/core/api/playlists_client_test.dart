import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';

Map<String, dynamic> _trackJson({String id = 'local:t1', String? isrc}) => {
  'id': id,
  'source': 'local',
  'title': 'Blue in Green',
  'artist': 'Miles Davis',
  'album': 'Kind of Blue',
  'durationSec': 213.4,
  'mime': 'audio/flac',
  'ext': 'flac',
  'albumId': 'local:album-1',
  'artworkUrl': '/media/art/local:album-1',
  'isrc': ?isrc,
};

/// Flat detail payload exactly as Rust serializes it (`#[serde(flatten)] summary`).
Map<String, dynamic> _detailJson({
  String id = 'pl-1',
  String source = 'local',
  bool isReadOnly = false,
  List<Map<String, dynamic>> items = const [],
}) => {
  'id': id,
  'source': source,
  'isReadOnly': isReadOnly,
  'name': 'Evening Jazz',
  'description': 'Wind down',
  'artworkUrl': '/media/art/local:album-1',
  'mosaicArtworkUrls': ['/media/art/a', '/media/art/b', '', '/media/art/c'],
  'trackCount': items.length,
  'durationSec': 1234,
  'createdAt': '2026-11-30T00:00:00Z',
  'updatedAt': '2026-12-01T00:00:00Z',
  'items': items,
};

Map<String, dynamic> _itemJson({
  String id = 'pli:pl-1:1',
  int position = 0,
  bool notSynced = false,
  String trackId = 'local:t1',
}) => {
  'id': id,
  'position': position,
  'trackId': trackId,
  'addedAt': '2026-11-30T00:00:00Z',
  'available': true,
  'notSynced': notSynced,
  'track': _trackJson(id: trackId, isrc: 'GBAYP0601398'),
};

void main() {
  group('Playlist models', () {
    test(
      'PlaylistDetail parses the flat wire shape and exposes summary getters',
      () {
        final detail = PlaylistDetail.fromJson(
          _detailJson(
            items: [
              _itemJson(),
              _itemJson(id: 'pli:pl-1:2', position: 1, notSynced: true),
            ],
          ),
        );

        expect(detail.id, 'pl-1');
        expect(detail.name, 'Evening Jazz');
        expect(detail.isReadOnly, isFalse);
        expect(detail.summary.description, 'Wind down');
        // Empty mosaic entries are dropped.
        expect(detail.summary.mosaicArtworkUrls, hasLength(3));
        expect(detail.items, hasLength(2));
        expect(detail.items.first.position, 0);
        expect(detail.items.first.available, isTrue);
        expect(detail.items.first.notSynced, isFalse);
        expect(detail.items.last.notSynced, isTrue);
        expect(detail.items.last.track.isrc, 'GBAYP0601398');
        expect(detail.items.last.track.durationSec, closeTo(213.4, 0.001));
      },
    );

    test('PlaylistSummary flags Qobuz mirrors and defaults are tolerant', () {
      const qobuz = PlaylistSummary(
        id: 'q:1',
        source: 'qobuz',
        isReadOnly: true,
        name: 'Roadtrip',
        trackCount: 3,
        durationSec: 0,
        createdAt: '',
        updatedAt: '',
      );
      expect(qobuz.isQobuz, isTrue);

      final sparse = PlaylistSummary.fromJson(const {'id': 'x', 'name': 'n'});
      expect(sparse.source, 'local');
      expect(sparse.isReadOnly, isFalse);
      expect(sparse.trackCount, 0);
      expect(sparse.mosaicArtworkUrls, isEmpty);
    });

    test('PlaylistsResponse parses list and sync shapes', () {
      final list = PlaylistsResponse.fromJson({
        'playlists': [
          _detailJson(),
          _detailJson(id: 'q:2', source: 'qobuz', isReadOnly: true),
        ],
        'total': 2,
      });
      expect(list.playlists, hasLength(2));
      expect(list.total, 2);
      expect(list.synced, isNull);

      final synced = PlaylistsResponse.fromJson({
        'synced': 1,
        'playlists': [_detailJson()],
        'total': 1,
      });
      expect(synced.synced, 1);
    });

    test('PlaylistAddTracksResponse and PlaylistSuggestionsResponse parse', () {
      final add = PlaylistAddTracksResponse.fromJson({
        'playlist': _detailJson(),
        'added': 2,
        'skipped': 1,
        'localOnly': 1,
      });
      expect(add.playlist.id, 'pl-1');
      expect((add.added, add.skipped, add.localOnly), (2, 1, 1));

      final sug = PlaylistSuggestionsResponse.fromJson({
        'tracks': [_trackJson(), _trackJson(id: 'qobuz:9')],
        'sourceCounts': {'local': 1, 'qobuz': 1, 'junk': 'x'},
        'signalsUsed': ['tacet-rec', 'metadata'],
      });
      expect(sug.tracks.map((t) => t.id), ['local:t1', 'qobuz:9']);
      expect(sug.sourceCounts, {'local': 1, 'qobuz': 1});
      expect(sug.signalsUsed, ['tacet-rec', 'metadata']);
    });

    test('PlaylistsUpdatedEvent defaults deleted to false', () {
      expect(
        PlaylistsUpdatedEvent.fromJson({'playlistId': 'pl-1'}).deleted,
        isFalse,
      );
      expect(
        PlaylistsUpdatedEvent.fromJson({'playlistId': 'pl-1', 'deleted': true})
            .deleted,
        isTrue,
      );
    });

    test('PlaylistTrackInput.fromTrack snapshots metadata and omits nulls', () {
      final t = Track.fromJson(_trackJson(isrc: 'GBAYP0601398'));
      final input = PlaylistTrackInput.fromTrack(t);
      expect(input.toJson(), {
        'trackId': 'local:t1',
        'title': 'Blue in Green',
        'artist': 'Miles Davis',
        'album': 'Kind of Blue',
        'albumId': 'local:album-1',
        // duration_sec is i32 on the server; 213.4 rounds to 213.
        'durationSec': 213,
        'artworkUrl': '/media/art/local:album-1',
        'isrc': 'GBAYP0601398',
      });
      expect(const PlaylistTrackInput(trackId: 'x').toJson(), {'trackId': 'x'});
    });

    test('PlaylistQueueSource serializes to the web shape', () {
      expect(const PlaylistQueueSource('pl-1').toJson(), {
        'type': 'playlist',
        'playlistId': 'pl-1',
      });
    });
  });

  group('Playlist client', () {
    late List<http.Request> requests;
    late TacetClient client;

    setUp(() {
      requests = [];
      client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: MockClient((req) async {
          requests.add(req);
          final path = req.url.path;
          if (path == '/api/v1/playlists' && req.method == 'GET') {
            return http.Response(
              jsonEncode({
                'playlists': [_detailJson()],
                'total': 1,
              }),
              200,
            );
          }
          if (path == '/api/v1/playlists/sync') {
            return http.Response(
              jsonEncode({'synced': 2, 'playlists': <Object>[], 'total': 0}),
              200,
            );
          }
          if (path.endsWith('/tracks') && req.method == 'POST') {
            return http.Response(
              jsonEncode({
                'playlist': _detailJson(),
                'added': 1,
                'skipped': 1,
                'localOnly': 1,
              }),
              200,
            );
          }
          if (path.endsWith('/suggestions')) {
            return http.Response(
              jsonEncode({
                'tracks': [_trackJson()],
                'sourceCounts': {'local': 1},
                'signalsUsed': <String>[],
              }),
              200,
            );
          }
          return http.Response(jsonEncode(_detailJson()), 200);
        }),
      );
      addTearDown(client.close);
    });

    test('listPlaylists and syncPlaylists hit the right endpoints', () async {
      final list = await client.listPlaylists();
      expect(requests.last.method, 'GET');
      expect(requests.last.url.path, '/api/v1/playlists');
      expect(list.playlists.single.name, 'Evening Jazz');

      final synced = await client.syncPlaylists();
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/api/v1/playlists/sync');
      expect(synced.synced, 2);
    });

    test('createPlaylist sends snapshot inputs and only sets syncToQobuz when true', () async {
      await client.createPlaylist(
        name: 'New',
        description: 'desc',
        tracks: [const PlaylistTrackInput(trackId: 'local:t1', title: 'T')],
      );
      final body = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(requests.last.method, 'POST');
      expect(body['name'], 'New');
      expect(body['description'], 'desc');
      expect(body['tracks'], [
        {'trackId': 'local:t1', 'title': 'T'},
      ]);
      expect(body.containsKey('syncToQobuz'), isFalse);

      await client.createPlaylist(name: 'Synced', syncToQobuz: true);
      final syncBody = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(syncBody['syncToQobuz'], isTrue);
    });

    test('updatePlaylist, copyPlaylist, deletePlaylist use the right verbs and bodies', () async {
      await client.updatePlaylist('pl 1', syncToQobuz: false);
      expect(requests.last.method, 'PATCH');
      expect(requests.last.url.path, '/api/v1/playlists/pl%201');
      expect(jsonDecode(requests.last.body), {'syncToQobuz': false});

      await client.copyPlaylist('pl-1', name: 'Copy', syncToQobuz: true);
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/api/v1/playlists/pl-1/copy');
      expect(jsonDecode(requests.last.body), {
        'name': 'Copy',
        'syncToQobuz': true,
      });

      await client.deletePlaylist('pl-1');
      expect(requests.last.method, 'DELETE');
      expect(requests.last.url.path, '/api/v1/playlists/pl-1');
    });

    test(
      'add/remove/move tracks target item endpoints with 0-based toPosition',
      () async {
        final res = await client.addPlaylistTracks(
          'pl-1',
          trackIds: ['local:t1'],
          allowDuplicates: true,
        );
        expect(res.added, 1);
        expect(res.localOnly, 1);
        expect(requests.last.url.path, '/api/v1/playlists/pl-1/tracks');
        expect(jsonDecode(requests.last.body), {
          'trackIds': ['local:t1'],
          'allowDuplicates': true,
        });

        // Snapshot inputs carry their metadata and no null-valued keys.
        await client.addPlaylistTracks(
          'pl-1',
          tracks: [PlaylistTrackInput.fromTrack(Track.fromJson(_trackJson()))],
        );
        expect(jsonDecode(requests.last.body), {
          'tracks': [
            {
              'trackId': 'local:t1',
              'title': 'Blue in Green',
              'artist': 'Miles Davis',
              'album': 'Kind of Blue',
              'albumId': 'local:album-1',
              'durationSec': 213,
              'artworkUrl': '/media/art/local:album-1',
            },
          ],
          'allowDuplicates': false,
        });

        await client.removePlaylistTrack('pl-1', 'pli:pl-1:1');
        expect(requests.last.method, 'DELETE');
        // Colons are percent-encoded like the web's encodeURIComponent; the
        // server's Path extractor decodes them.
        expect(
          requests.last.url.path,
          '/api/v1/playlists/pl-1/tracks/pli%3Apl-1%3A1',
        );

        await client.movePlaylistTrack('pl-1', 'pli:pl-1:1', 3);
        expect(requests.last.method, 'POST');
        expect(
          requests.last.url.path,
          '/api/v1/playlists/pl-1/tracks/pli%3Apl-1%3A1/move',
        );
        expect(jsonDecode(requests.last.body), {'toPosition': 3});
      },
    );

    test(
      'getPlaylistSuggestions passes scope and comma-joined exclude',
      () async {
        final sug = await client.getPlaylistSuggestions(
          'pl-1',
          limit: 20,
          scope: PlaylistSuggestScope.local,
          exclude: ['a', 'b'],
        );
        expect(sug.tracks, hasLength(1));
        final q = requests.last.url.queryParameters;
        expect(q['limit'], '20');
        expect(q['scope'], 'local');
        expect(q['exclude'], 'a,b');

        await client.getPlaylistSuggestions('pl-1');
        expect(
          requests.last.url.queryParameters.containsKey('exclude'),
          isFalse,
        );
        expect(requests.last.url.queryParameters.containsKey('scope'), isFalse);
      },
    );

    test('getPlaylist parses the flat detail', () async {
      final detail = await client.getPlaylist('pl-1');
      expect(detail.id, 'pl-1');
      expect(detail.items, isEmpty);
    });
  });
}
