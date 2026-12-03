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
import '../../features/playlists/playlist_detail_screen.dart';
import '../../features/playlists/playlists_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/server_picker/server_picker_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/tacet_shell.dart';
import '../state/server_connection.dart';

/// Decodes an album key from a URL path segment.
///
/// Accepts both percent-encoded canonical IDs (`local%3Aabc` -> `local:abc`)
/// and web dash-form keys (`local-abc` -> `local:abc`, `qobuz-123` -> `qobuz:123`).
String decodeAlbumKey(String raw) {
  String decoded;
  try {
    decoded = Uri.decodeComponent(raw);
  } on ArgumentError {
    decoded = raw;
  }
  if (decoded.contains(':')) return decoded;
  for (final prefix in const ['local', 'qobuz']) {
    final dashPrefix = '$prefix-';
    if (decoded.startsWith(dashPrefix) && decoded.length > dashPrefix.length) {
      return '$prefix:${decoded.substring(dashPrefix.length)}';
    }
  }
  return decoded;
}

/// Builds a consistent album detail route with optional back-button label.
String albumDetailPath(String albumId, {String? from}) {
  final encoded = Uri.encodeComponent(albumId);
  if (from != null && from.isNotEmpty) {
    return '/albums/$encoded?from=${Uri.encodeQueryComponent(from)}';
  }
  return '/albums/$encoded';
}

/// Builds a consistent artist detail route with optional Qobuz ID and back label.
String artistDetailPath(String artistName, {int? qobuzId, String? from}) {
  final encoded = Uri.encodeComponent(artistName);
  final params = <String, String>{
    if (qobuzId != null && qobuzId > 0) 'qobuzId': '$qobuzId',
    if (from != null && from.isNotEmpty) 'from': from,
  };
  if (params.isEmpty) return '/artists/$encoded';
  final query = Uri(queryParameters: params).query;
  return '/artists/$encoded?$query';
}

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
                    path: ':albumSlug/:albumKey',
                    builder: (_, state) {
                      final raw = state.pathParameters['albumKey'] ?? '';
                      final backLabel = state.uri.queryParameters['from'];
                      return AlbumDetailScreen(
                        albumId: decodeAlbumKey(raw),
                        backLabel: backLabel,
                      );
                    },
                  ),
                  GoRoute(
                    path: ':albumId',
                    builder: (_, state) {
                      final raw = state.pathParameters['albumId'] ?? '';
                      final backLabel = state.uri.queryParameters['from'];
                      return AlbumDetailScreen(
                        albumId: decodeAlbumKey(raw),
                        backLabel: backLabel,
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
                      final backLabel = state.uri.queryParameters['from'];
                      return ArtistDetailScreen(
                        artistName: name,
                        qobuzArtistId: qobuzId,
                        backLabel: backLabel,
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
                path: '/playlists',
                builder: (_, _) => const PlaylistsScreen(),
                routes: [
                  GoRoute(
                    path: ':playlistId',
                    builder: (_, state) => PlaylistDetailScreen(
                      playlistId: Uri.decodeComponent(
                        state.pathParameters['playlistId'] ?? '',
                      ),
                    ),
                  ),
                ],
              ),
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
