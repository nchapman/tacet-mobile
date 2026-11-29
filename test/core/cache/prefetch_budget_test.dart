import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/cache/prefetcher.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/home/home_screen.dart';
import 'package:tacet_mobile/features/library/albums_screen.dart';
import 'package:tacet_mobile/features/library/artists_screen.dart';

class _AuthSessionNotifier extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(
    connected: true,
    hasSnapshot: true,
    qobuzStatus: QobuzStatus(
      configured: true,
      authenticated: true,
      userName: 'tester',
      maxFormatId: 27,
      maxQuality: '24-bit / 192 kHz',
    ),
  );
}

Map<String, Object?> _albumJson(
  String id, {
  String source = 'local',
  bool? inLibrary,
  String? addedAt,
  String? artworkUrl,
}) => {
  'id': id,
  'title': 'Album $id',
  'artist': 'Artist $id',
  'source': source,
  'trackCount': 10,
  'inLibrary': ?inLibrary,
  'addedAt': ?addedAt,
  'artworkUrl': ?artworkUrl,
};

void main() {
  testWidgets(
    'HomeScreen prefetches local rows only and never prefetches Qobuz Discover shelves',
    (tester) async {
      final requestedUrls = <String>[];
      final warmedArt = <String>[];
      final nowIso = DateTime.now().toUtc().toIso8601String();

      final mockHttp = MockClient((req) async {
        requestedUrls.add('${req.url.path}?${req.url.query}');
        final path = req.url.path;
        if (path == '/api/v1/history/heavy-rotation') {
          return http.Response(
            jsonEncode({
              'albums': [
                for (var i = 0; i < 7; i++)
                  _albumJson('local:heavy-$i', artworkUrl: '/media/art/h$i'),
              ],
            }),
            200,
          );
        }
        if (path == '/api/v1/library/albums') {
          return http.Response(
            jsonEncode({
              'items': [
                for (var i = 0; i < 6; i++)
                  _albumJson(
                    'local:recent-$i',
                    addedAt: nowIso,
                    artworkUrl: '/media/art/r$i',
                  ),
              ],
              'total': 6,
              'limit': 6,
              'offset': 0,
            }),
            200,
          );
        }
        if (path == '/api/v1/discover') {
          return http.Response(
            jsonEncode({
              'connected': true,
              'shelves': [
                {
                  'slug': 'new-releases',
                  'title': 'New Releases',
                  'items': [
                    for (var i = 0; i < 12; i++)
                      _albumJson(
                        'qobuz:disc-$i',
                        source: 'remote',
                        inLibrary: false,
                        artworkUrl: 'https://static.qobuz.com/d$i.jpg',
                      ),
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (path.startsWith('/api/v1/library/albums/')) {
          return http.Response(jsonEncode(_albumJson('local:detail')), 200);
        }
        return http.Response('{}', 200);
      });

      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(
        client,
        isQobuzAuthenticated: () => true,
        artworkWarmer: (url) async => warmedArt.add(url),
      );
      addTearDown(prefetcher.dispose);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(client),
            tacetSessionProvider.overrideWith(_AuthSessionNotifier.new),
            prefetcherProvider.overrideWithValue(prefetcher),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(body: HomeScreen()),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      final qobuzDetailCalls = requestedUrls
          .where((u) => u.startsWith('/api/v1/qobuz/'))
          .toList();
      final libAlbumDetailCalls = requestedUrls
          .where((u) => u.startsWith('/api/v1/library/albums/'))
          .toList();

      expect(qobuzDetailCalls, isEmpty);
      expect(libAlbumDetailCalls.length, lessThanOrEqualTo(12));
      expect(libAlbumDetailCalls.length, greaterThan(0));
      expect(warmedArt, isEmpty);
    },
  );

  testWidgets(
    'AlbumsScreen prefetches only visible viewport (<=8) and warms next 2 rows, never all 40 albums',
    (tester) async {
      final requestedUrls = <String>[];
      final warmedArt = <String>[];

      final mockHttp = MockClient((req) async {
        requestedUrls.add(req.url.path);
        if (req.url.path == '/api/v1/library/albums') {
          return http.Response(
            jsonEncode({
              'items': [
                for (var i = 0; i < 40; i++)
                  _albumJson('local:alb-$i', artworkUrl: '/media/art/alb$i'),
              ],
              'total': 40,
              'limit': 60,
              'offset': 0,
            }),
            200,
          );
        }
        if (req.url.path.startsWith('/api/v1/library/albums/')) {
          return http.Response(jsonEncode(_albumJson('local:detail')), 200);
        }
        return http.Response('{}', 200);
      });

      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);
      final prefetcher = Prefetcher(
        client,
        isQobuzAuthenticated: () => true,
        artworkWarmer: (url) async => warmedArt.add(url),
      );
      addTearDown(prefetcher.dispose);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(client),
            tacetSessionProvider.overrideWith(_AuthSessionNotifier.new),
            prefetcherProvider.overrideWithValue(prefetcher),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(body: AlbumsScreen()),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      final initialDetailCalls = requestedUrls
          .where((p) => p.startsWith('/api/v1/library/albums/'))
          .toList();

      // Bounded to visible viewport (<= 8), NOT all 40 albums.
      expect(initialDetailCalls.length, inInclusiveRange(1, 8));
      // Only ?w=400 covers for next 2 rows (<= 4 on 2-col phone), no ?w=1000.
      expect(warmedArt.length, inInclusiveRange(1, 6));
      expect(warmedArt.every((u) => u.endsWith('?w=400')), isTrue);

      // Scroll down and settle for 300ms -> prefetches newly visible slice.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
      await tester.pump(const Duration(milliseconds: 100));
      final beforeDwellCount = requestedUrls
          .where((p) => p.startsWith('/api/v1/library/albums/'))
          .length;
      expect(beforeDwellCount, initialDetailCalls.length);

      await tester.pump(const Duration(milliseconds: 350));
      final afterDwellCalls = requestedUrls
          .where((p) => p.startsWith('/api/v1/library/albums/'))
          .toList();
      expect(afterDwellCalls.length, greaterThan(initialDetailCalls.length));
      expect(afterDwellCalls.length, lessThanOrEqualTo(16));
    },
  );

  testWidgets(
    'ArtistsScreen prefetches <=6 visible library artists and never calls /qobuz/artist on scroll',
    (tester) async {
      final requestedUrls = <String>[];

      final mockHttp = MockClient((req) async {
        requestedUrls.add('${req.url.path}?${req.url.query}');
        if (req.url.path == '/api/v1/library/artists') {
          return http.Response(
            jsonEncode({
              'items': [
                for (var i = 0; i < 30; i++)
                  {
                    'name': 'Artist $i',
                    'albumCount': 3,
                    'trackCount': 25,
                    'artworkUrl': '/media/art/art$i',
                  },
              ],
              'total': 30,
              'limit': 100,
              'offset': 0,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'items': const <Object?>[], 'total': 0, 'limit': 80}),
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
        isQobuzAuthenticated: () => true,
        artworkWarmer: (_) async {},
      );
      addTearDown(prefetcher.dispose);

      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(client),
            tacetSessionProvider.overrideWith(_AuthSessionNotifier.new),
            prefetcherProvider.overrideWithValue(prefetcher),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(body: ArtistsScreen()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 200));

      final artistAlbumCalls = requestedUrls
          .where((u) => u.startsWith('/api/v1/library/albums?artist='))
          .toList();
      final qobuzArtistCalls = requestedUrls
          .where((u) => u.startsWith('/api/v1/qobuz/'))
          .toList();

      expect(artistAlbumCalls.length, inInclusiveRange(1, 6));
      expect(qobuzArtistCalls, isEmpty);
    },
  );
}
