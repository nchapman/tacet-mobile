import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/sse_client.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/shared/widgets/ambient_backdrop.dart';

void main() {
  group('normalizeServerUrl', () {
    test('normalizes valid http/https URLs and strips trailing slashes', () {
      expect(
        normalizeServerUrl('http://192.168.1.10:4320/'),
        'http://192.168.1.10:4320',
      );
      expect(
        normalizeServerUrl('https://tacet.home.arpa///'),
        'https://tacet.home.arpa',
      );
      expect(
        normalizeServerUrl('192.168.1.10:4320'),
        'http://192.168.1.10:4320',
      );
    });

    test('rejects empty, non-http, or URLs with userinfo/query/fragment', () {
      expect(() => normalizeServerUrl(''), throwsFormatException);
      expect(
        () => normalizeServerUrl('ftp://192.168.1.10'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://user:pass@192.168.1.10:4320'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://192.168.1.10:4320?foo=bar'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://192.168.1.10:4320#hash'),
        throwsFormatException,
      );
    });
  });

  group('TacetClient', () {
    test('resolveUrl resolves relative paths and preserves absolute URLs', () {
      final client = TacetClient(baseUrl: 'http://192.168.1.50:4320/');
      expect(
        client.resolveUrl('/media/art/local:123'),
        'http://192.168.1.50:4320/media/art/local:123',
      );
      expect(
        client.resolveUrl('https://static.qobuz.com/images/cover.jpg'),
        'https://static.qobuz.com/images/cover.jpg',
      );
      expect(client.resolveUrl(null), '');
      // External (renderer-sourced) cover art arrives as a server-relative proxy
      // path and must resolve against the server, not the renderer.
      expect(
        client.resolveUrl('/api/v1/zones/upnp%3Awiim/external-art?v=1a2b3c'),
        'http://192.168.1.50:4320/api/v1/zones/upnp%3Awiim/external-art?v=1a2b3c',
      );
      client.close();
    });

    test('resolveArtworkUrl leaves the external-art proxy path untouched', () {
      final client = TacetClient(baseUrl: 'http://192.168.1.50:4320');
      addTearDown(client.close);
      const proxied = '/api/v1/zones/upnp%3Awiim/external-art?v=ff';
      // No /media/art/ segment, so no width bucket is appended (large or not).
      expect(
        resolveArtworkUrl(proxied, client.resolveUrl),
        'http://192.168.1.50:4320$proxied',
      );
      expect(
        resolveArtworkUrl(proxied, client.resolveUrl, large: true),
        'http://192.168.1.50:4320$proxied',
      );
    });

    test('info parses /api/v1/info payload', () async {
      final mock = MockClient((req) async {
        expect(req.url.path, '/api/v1/info');
        return http.Response(
          jsonEncode({
            'name': 'tacet',
            'version': '0.8.0',
            'apiVersion': 1,
            'capabilities': {'localLibrary': true, 'qobuz': true, 'gena': true},
          }),
          200,
        );
      });

      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      final info = await client.info();
      expect(info.name, 'tacet');
      expect(info.apiVersion, 1);
      expect(info.capabilities.localLibrary, isTrue);
      expect(info.capabilities.qobuz, isTrue);
    });

    test('parses structured API error envelope', () async {
      final mock = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'ZONE_NOT_FOUND',
              'message': 'Zone missing',
              'retryable': false,
            },
          }),
          404,
        );
      });

      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );

      await expectLater(
        client.zone('z1').get(),
        throwsA(
          isA<TacetApiException>()
              .having((e) => e.status, 'status', 404)
              .having((e) => e.code, 'code', 'ZONE_NOT_FOUND')
              .having((e) => e.message, 'message', 'Zone missing'),
        ),
      );
    });

    test('parses GenreSummary objects in listLibraryGenres', () async {
      final mock = MockClient((req) async {
        expect(req.url.path, '/api/v1/library/genres');
        return http.Response(
          jsonEncode({
            'items': [
              {'name': 'Jazz', 'albumCount': 14, 'trackCount': 142},
              {'name': 'Electronic', 'albumCount': 8, 'trackCount': 91},
            ],
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      final genres = await client.listLibraryGenres();
      expect(genres, hasLength(2));
      expect(genres[0].name, 'Jazz');
      expect(genres[0].albumCount, 14);
      expect(genres[0].trackCount, 142);
    });

    test('starts radio and parses StartRadioResponse', () async {
      final mock = MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/api/v1/zones/z1/radio');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['kind'], 'album');
        expect(body['id'], 'local:abc');
        return http.Response(
          jsonEncode({
            'zone': {
              'zoneId': 'z1',
              'renderer': {
                'id': 'r1',
                'name': 'Living Room',
                'location': 'http://10.0.0.2',
                'host': '10.0.0.2',
                'hasVolume': true,
                'supportsSetNext': true,
                'supportsSeek': true,
                'supportsEvents': true,
              },
              'revision': 5,
              'state': 'playing',
              'positionSec': 0,
              'positionUpdatedAt': '2026-01-01T00:00:00Z',
              'durationSec': 210,
              'volume': 50,
              'muted': false,
              'queue': <dynamic>[],
              'currentIndex': 0,
              'gaplessArmed': false,
              'eventsActive': true,
            },
            'station': {
              'seedKind': 'album',
              'seedLabel': 'Kind of Blue',
              'trackCount': 30,
              'sourceCounts': {'local': 22, 'qobuz': 8},
            },
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      final res = await client
          .zone('z1')
          .startRadio(kind: RadioSeedKind.album, id: 'local:abc');
      expect(res.zone.zoneId, 'z1');
      expect(res.station.seedKind, RadioSeedKind.album);
      expect(res.station.seedLabel, 'Kind of Blue');
      expect(res.station.trackCount, 30);
      expect(res.station.sourceCounts['local'], 22);
    });

    test('startRadio sends shelf candidates (capped at 24) and omits them when empty', () async {
      final bodies = <Map<String, dynamic>>[];
      final mock = MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'zone': {'zoneId': 'z1'},
            'station': {
              'seedKind': 'album',
              'seedLabel': 'Kind of Blue',
              'trackCount': 25,
              'sourceCounts': {'local': 25},
            },
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );

      await client
          .zone('z1')
          .startRadio(
            kind: RadioSeedKind.album,
            id: 'local:abc',
            candidateAlbumIds: List.generate(30, (i) => 'local:a$i'),
          );
      await client
          .zone('z1')
          .startRadio(
            kind: RadioSeedKind.artist,
            id: 'Miles Davis',
            candidateArtistIds: const ['qobuz:123', 'John Coltrane'],
          );
      await client
          .zone('z1')
          .startRadio(kind: RadioSeedKind.track, id: 'local:t1');

      expect(bodies[0]['candidateAlbumIds'], hasLength(24));
      expect(
        (bodies[0]['candidateAlbumIds'] as List<dynamic>).first,
        'local:a0',
      );
      expect(bodies[0].containsKey('candidateArtistIds'), isFalse);
      expect(bodies[1]['candidateArtistIds'], ['qobuz:123', 'John Coltrane']);
      expect(bodies[1].containsKey('candidateAlbumIds'), isFalse);
      expect(bodies[2].containsKey('candidateAlbumIds'), isFalse);
      expect(bodies[2].containsKey('candidateArtistIds'), isFalse);
    });

    test(
      'parses unified similarity, enrichment, and recommend status',
      () async {
        final mock = MockClient((req) async {
          if (req.url.path == '/api/v1/tracks/t1/similar') {
            expect(req.url.queryParameters['mode'], 'smart');
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'track': {
                      'id': 't2',
                      'source': 'local',
                      'title': 'So What',
                      'artist': 'Miles Davis',
                      'album': 'Kind of Blue',
                      'durationSec': 562,
                      'mime': 'audio/flac',
                      'ext': 'flac',
                    },
                    'score': 0.91,
                    'sources': ['sonic'],
                  },
                ],
                'signals': ['smart'],
                'availableModes': ['personalized', 'smart', 'qobuz'],
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/recommendations/status') {
            return http.Response(
              jsonEncode({
                'enabled': true,
                'variant': 'lite',
                'approxSizeMb': 140,
                'bundleReady': true,
                'loaded': true,
                'loading': false,
                'downloading': false,
                'hasVibe': true,
                'hasAcarec': true,
                'tasteProfile': {
                  'itemCount': 320,
                  'clusters': [
                    {
                      'weight': 0.45,
                      'itemCount': 144,
                      'topGenres': ['Jazz', 'Soul'],
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/zones/connect') {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            expect(body['url'], 'http://10.0.0.5:8080/desc.xml');
            return http.Response(
              jsonEncode({
                'zone': {
                  'zoneId': 'z2',
                  'renderer': {
                    'id': 'r2',
                    'name': 'Office',
                    'location': 'http://10.0.0.5:8080/desc.xml',
                    'host': '10.0.0.5',
                    'hasVolume': true,
                    'supportsSetNext': false,
                    'supportsSeek': true,
                    'supportsEvents': false,
                  },
                  'revision': 1,
                  'state': 'idle',
                  'positionSec': 0,
                  'positionUpdatedAt': '',
                  'durationSec': 0,
                  'volume': 40,
                  'muted': false,
                  'queue': <dynamic>[],
                  'currentIndex': -1,
                  'gaplessArmed': false,
                  'eventsActive': false,
                },
                'zones': <dynamic>[],
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final client = TacetClient(
          baseUrl: 'http://127.0.0.1:4320',
          httpClient: mock,
        );
        final tracks = await client.getUnifiedSimilarTracks(
          't1',
          mode: SimilarMode.smart,
        );
        expect(tracks.items, hasLength(1));
        expect(tracks.items.first.track.title, 'So What');
        expect(tracks.availableModes, [
          SimilarMode.personalized,
          SimilarMode.smart,
          SimilarMode.qobuz,
        ]);

        final rec = await client.getRecommendStatus();
        expect(rec.loaded, isTrue);
        expect(rec.variant, RecommendBundleVariant.lite);
        expect(rec.tasteProfile?.clusters.first.topGenres, ['Jazz', 'Soul']);

        final connected = await client.connectRenderer(
          'http://10.0.0.5:8080/desc.xml',
        );
        expect(connected.zoneId, 'z2');
      },
    );

    test('supports qobuzLogin, removeRemoteTrack, version grouping, and track/artist filters', () async {
      final seenRequests = <String>[];
      final mock = MockClient((req) async {
        seenRequests.add('${req.method} ${req.url.path}?${req.url.query}');
        if (req.url.path == '/api/v1/qobuz/login' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['email'], 'user@example.com');
          expect(body['password'], 'secret');
          return http.Response(
            jsonEncode({
              'authenticated': true,
              'userName': 'Listener',
              'subscription': 'Studio',
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/library/remote/tracks/qobuz%3A99' &&
            req.method == 'DELETE') {
          return http.Response('{}', 200);
        }
        if (req.url.path == '/api/v1/library/versions/group' &&
            req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['albumIds'], ['local:a1', 'qobuz:a2']);
          return http.Response('{}', 200);
        }
        if (req.url.path == '/api/v1/library/albums/local%3Aa1/version-group' &&
            req.method == 'DELETE') {
          return http.Response('{}', 200);
        }
        if (req.url.path == '/api/v1/library/tracks') {
          expect(req.url.queryParameters['provider'], 'qobuz');
          expect(req.url.queryParameters['album'], 'Kind of Blue');
          return http.Response(
            jsonEncode({'items': <dynamic>[], 'total': 0}),
            200,
          );
        }
        if (req.url.path == '/api/v1/library/artists') {
          expect(req.url.queryParameters['source'], 'local');
          expect(req.url.queryParameters['provider'], 'local');
          expect(req.url.queryParameters['genre'], 'Jazz');
          return http.Response(
            jsonEncode({'items': <dynamic>[], 'total': 0}),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );

      final status = await client.qobuzLogin(
        email: 'user@example.com',
        password: 'secret',
      );
      expect(status.authenticated, isTrue);
      expect(status.userName, 'Listener');

      await client.removeRemoteTrack('qobuz:99');
      await client.groupVersions(['local:a1', 'qobuz:a2']);
      await client.ungroupVersion('local:a1');

      final tracks = await client.listLibraryTracks(
        provider: 'qobuz',
        album: 'Kind of Blue',
      );
      expect(tracks.total, 0);

      final artists = await client.listLibraryArtists(
        source: 'local',
        provider: 'local',
        genre: 'Jazz',
      );
      expect(artists.total, 0);
      expect(seenRequests, hasLength(6));
    });

    test(
      'ZoneErrorEvent and StartRadioResponse handle malformed payloads safely',
      () {
        final structured = ZoneErrorEvent.fromJson({
          'zoneId': 'z1',
          'error': {'code': 'upnp_timeout', 'message': 'Renderer timed out'},
        });
        expect(structured.zoneId, 'z1');
        expect(structured.code, 'upnp_timeout');
        expect(structured.message, 'Renderer timed out');

        final stringErr = ZoneErrorEvent.fromJson({
          'zoneId': 'z1',
          'error': 'Connection refused',
        });
        expect(stringErr.message, 'Connection refused');

        expect(
          () => StartRadioResponse.fromJson({'zone': <String, dynamic>{}}),
          throwsA(isA<TacetApiException>()),
        );
      },
    );
  });

  group('parseSseLines', () {
    test('parses named events, comments, and multiline data', () async {
      final lines = Stream<String>.fromIterable([
        ': keepalive',
        'event: zone.volume',
        'id: 42',
        'data: {"zoneId":"z1",',
        'data: "volume":55,"muted":false,"revision":3}',
        '',
        'event: resync',
        'data: {}',
        '',
      ]);

      final frames = await parseSseLines(lines).toList();
      expect(frames, hasLength(2));
      expect(frames[0].event, 'zone.volume');
      expect(frames[0].id, '42');
      expect(jsonDecode(frames[0].data), {
        'zoneId': 'z1',
        'volume': 55,
        'muted': false,
        'revision': 3,
      });
      expect(frames[1].event, 'resync');
    });
  });
}
