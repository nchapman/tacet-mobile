import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/cache/prefetcher.dart';
import 'package:tacet_mobile/core/cache/swr_cache.dart';

void main() {
  group('Prefetcher', () {
    test('skips keys that are already fresh in SwrCache', () async {
      final cache = SwrCache();
      await cache.fetch<String>('/api/v1/library/albums', () async => 'cached');
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        cache: cache,
      );
      addTearDown(client.close);

      final prefetcher = Prefetcher(client);
      addTearDown(prefetcher.dispose);

      var ran = false;
      prefetcher.schedule('/api/v1/library/albums', () async {
        ran = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(ran, isFalse);
    });

    test(
      'caps concurrent prefetches to maxConcurrent and prioritizes intent',
      () async {
        final client = TacetClient(baseUrl: 'http://localhost:4320');
        addTearDown(client.close);

        final prefetcher = Prefetcher(client, maxConcurrent: 2);
        addTearDown(prefetcher.dispose);

        var inFlight = 0;
        var peakInFlight = 0;
        final order = <String>[];
        final c1 = Completer<void>();
        final c2 = Completer<void>();

        prefetcher.schedule('low-1', () async {
          inFlight++;
          if (inFlight > peakInFlight) peakInFlight = inFlight;
          order.add('low-1');
          await c1.future;
          inFlight--;
        });
        prefetcher.schedule('low-2', () async {
          inFlight++;
          if (inFlight > peakInFlight) peakInFlight = inFlight;
          order.add('low-2');
          await c2.future;
          inFlight--;
        });
        // Queued behind low-1 and low-2
        prefetcher.schedule('low-3', () async {
          order.add('low-3');
        });
        // High-priority intent should jump ahead of low-3
        prefetcher.schedule('intent-album', () async {
          order.add('intent-album');
        }, highPriority: true);

        expect(peakInFlight, 2);
        c1.complete();
        c2.complete();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(order, ['low-1', 'low-2', 'intent-album', 'low-3']);
      },
    );

    test(
      'deduplicates duplicate scheduled keys and cancels on dispose',
      () async {
        final client = TacetClient(baseUrl: 'http://localhost:4320');
        addTearDown(client.close);

        final prefetcher = Prefetcher(client, maxConcurrent: 1);
        final gate = Completer<void>();
        var secondRan = 0;

        prefetcher.schedule('first', () => gate.future);
        prefetcher.schedule('second', () async {
          secondRan++;
        });
        prefetcher.schedule('second', () async {
          secondRan++;
        });

        prefetcher.dispose();
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(secondRan, 0);
      },
    );

    test('prefetchAlbum routes inLibrary qobuz albums to /library/albums and remote-only to /qobuz/albums', () async {
      final requestedPaths = <String>[];
      final mockHttp = MockClient((req) async {
        requestedPaths.add(req.url.path);
        return http.Response(
          jsonEncode({'id': 'qobuz:123', 'title': 'Test', 'artist': 'Artist'}),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(client);
      addTearDown(prefetcher.dispose);

      prefetcher.prefetchAlbum(
        const Album(
          id: 'qobuz:123',
          title: 'In Library',
          artist: 'Artist',
          source: 'remote',
          trackCount: 10,
          inLibrary: true,
        ),
      );
      prefetcher.prefetchAlbum(
        const Album(
          id: 'qobuz:456',
          title: 'Remote Only',
          artist: 'Artist',
          source: 'remote',
          trackCount: 10,
          inLibrary: false,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(requestedPaths, contains('/api/v1/library/albums/qobuz%3A123'));
      expect(requestedPaths, contains('/api/v1/qobuz/albums/456'));
    });

    test(
      'prefetchArtist skips /qobuz/artist when Qobuz is unauthenticated',
      () async {
        final requestedPaths = <String>[];
        final mockHttp = MockClient((req) async {
          requestedPaths.add(req.url.path);
          return http.Response(
            jsonEncode({
              'items': const <Object?>[],
              'total': 0,
              'limit': 80,
              'offset': 0,
            }),
            200,
          );
        });
        final client = TacetClient(
          baseUrl: 'http://localhost:4320',
          httpClient: mockHttp,
        );
        addTearDown(client.close);
        final prefetcher = Prefetcher(
          client,
          isQobuzAuthenticated: () => false,
        );
        addTearDown(prefetcher.dispose);

        prefetcher.prefetchArtist('Miles Davis');
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(requestedPaths, contains('/api/v1/library/albums'));
        expect(requestedPaths, isNot(contains('/api/v1/qobuz/artist')));
      },
    );

    test('prefetchVisibleInLibraryAlbums skips remote-only Qobuz albums and respects maxItems', () async {
      final requestedPaths = <String>[];
      final warmedArt = <String>[];
      final mockHttp = MockClient((req) async {
        requestedPaths.add(req.url.path);
        return http.Response(
          jsonEncode({
            'id': 'local:a',
            'title': 'Album',
            'artist': 'Artist',
            'source': 'local',
            'trackCount': 5,
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(
        client,
        artworkWarmer: (url) async => warmedArt.add(url),
      );
      addTearDown(prefetcher.dispose);

      prefetcher.prefetchVisibleInLibraryAlbums(const [
        Album(
          id: 'local:1',
          title: 'Local 1',
          artist: 'A',
          source: 'local',
          trackCount: 8,
          artworkUrl: '/media/art/abc',
        ),
        Album(
          id: 'qobuz:remote',
          title: 'Remote Only',
          artist: 'B',
          source: 'remote',
          trackCount: 8,
          inLibrary: false,
          artworkUrl: 'https://static.qobuz.com/cover.jpg',
        ),
        Album(
          id: 'qobuz:saved',
          title: 'Saved Remote',
          artist: 'C',
          source: 'remote',
          trackCount: 8,
          inLibrary: true,
        ),
        Album(
          id: 'local:2',
          title: 'Local 2',
          artist: 'D',
          source: 'local',
          trackCount: 8,
        ),
      ], maxItems: 2);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(
        requestedPaths,
        unorderedEquals([
          '/api/v1/library/albums/local%3A1',
          '/api/v1/library/albums/qobuz%3Asaved',
        ]),
      );
      // Low-priority viewport prefetch does not warm ?w=1000 hero art.
      expect(warmedArt, isEmpty);
    });

    test('prefetchArtist with includeQobuz: false skips /qobuz/artist even when authenticated', () async {
      final requestedPaths = <String>[];
      final mockHttp = MockClient((req) async {
        requestedPaths.add(req.url.path);
        return http.Response(
          jsonEncode({
            'items': const <Object?>[],
            'total': 0,
            'limit': 80,
            'offset': 0,
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(client, isQobuzAuthenticated: () => true);
      addTearDown(prefetcher.dispose);

      prefetcher.prefetchArtist(
        'Bill Evans',
        highPriority: false,
        includeQobuz: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(requestedPaths, contains('/api/v1/library/albums'));
      expect(requestedPaths, isNot(contains('/api/v1/qobuz/artist')));
    });

    test('high-priority prefetchAlbum and prefetchNowPlaying warm ?w=1000 hero artwork', () async {
      final warmedArt = <String>[];
      final mockHttp = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'id': 'local:1',
            'title': 'Album',
            'artist': 'Artist',
            'source': 'local',
            'trackCount': 5,
          }),
          200,
        );
      });
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(
        client,
        artworkWarmer: (url) async => warmedArt.add(url),
      );
      addTearDown(prefetcher.dispose);

      prefetcher.prefetchAlbum(
        const Album(
          id: 'local:1',
          title: 'Album',
          artist: 'Artist',
          source: 'local',
          trackCount: 5,
          artworkUrl: '/media/art/hero1',
        ),
      );
      prefetcher.prefetchNowPlaying(
        const Track(
          id: 'local:t1',
          title: 'Track',
          artist: 'Artist',
          album: 'Album',
          source: 'local',
          durationSec: 180,
          ext: 'flac',
          mime: 'audio/flac',
          artworkUrl: '/media/art/nowplaying',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(
        warmedArt,
        containsAll([
          'http://localhost:4320/media/art/hero1?w=1000',
          'http://localhost:4320/media/art/nowplaying?w=1000',
        ]),
      );
    });
  });
}
