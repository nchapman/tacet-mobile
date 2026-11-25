import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/discover/discover_shelf_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/album_detail_screen.dart';
import '../../features/library/albums_screen.dart';
import '../../features/library/artist_detail_screen.dart';
import '../../features/library/artists_screen.dart';
import '../../features/library/songs_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/server_picker/server_picker_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/tacet_shell.dart';
import '../state/server_connection.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<bool>(
    ref.read(serverConnectionProvider).isConfigured,
  );

  ref.listen<bool>(
    serverConnectionProvider.select((s) => s.isConfigured),
    (_, next) => refreshNotifier.value = next,
  );
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isConfigured = ref.read(serverConnectionProvider).isConfigured;
      final onConnect = state.matchedLocation == '/connect';
      if (!isConfigured && !onConnect) return '/connect';
      if (isConfigured && onConnect) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/connect',
        builder: (context, state) => const ServerPickerScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            TacetShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const HomeScreen(),
                routes: [
                  GoRoute(
                    path: 'heavy-rotation',
                    builder: (_, _) => const HeavyRotationScreen(),
                  ),
                  GoRoute(
                    path: 'discover/:slug',
                    builder: (_, state) {
                      final slug = Uri.decodeComponent(
                        state.pathParameters['slug'] ?? '',
                      );
                      return DiscoverShelfScreen(slug: slug);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/albums',
                builder: (_, _) => const AlbumsScreen(),
                routes: [
                  GoRoute(
                    path: ':albumId',
                    builder: (_, state) {
                      final raw = state.pathParameters['albumId'] ?? '';
                      return AlbumDetailScreen(
                        albumId: Uri.decodeComponent(raw),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/artists',
                builder: (_, _) => const ArtistsScreen(),
                routes: [
                  GoRoute(
                    path: ':artistName',
                    builder: (_, state) {
                      final name = Uri.decodeComponent(
                        state.pathParameters['artistName'] ?? '',
                      );
                      final qobuzId = int.tryParse(
                        state.uri.queryParameters['qobuzId'] ?? '',
                      );
                      return ArtistDetailScreen(
                        artistName: name,
                        qobuzArtistId: qobuzId,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/songs', builder: (_, _) => const SongsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
