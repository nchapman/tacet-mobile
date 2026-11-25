import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/section_header.dart';

class _HomeData {
  const _HomeData({
    required this.heavyRotation,
    required this.recentAlbums,
    this.discover,
  });

  final List<Album> heavyRotation;
  final List<Album> recentAlbums;
  final DiscoverFeed? discover;
}

final _homeDataProvider = FutureProvider.family<_HomeData, String>((
  ref,
  genreKey,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) {
    return const _HomeData(heavyRotation: [], recentAlbums: []);
  }
  final genreIds = genreKey.isEmpty
      ? null
      : genreKey.split(',').map(int.tryParse).whereType<int>().toList();

  final results = await Future.wait([
    client.getHeavyRotation(limit: 12).catchError((_) => const <Album>[]),
    client
        .listLibraryAlbums(sort: 'added', limit: 18)
        .then((p) => p.items)
        .catchError((_) => const <Album>[]),
    client
        .getDiscover(genreIds: genreIds)
        .then<DiscoverFeed?>((v) => v)
        .catchError((_) => null),
  ]);
  return _HomeData(
    heavyRotation: results[0] as List<Album>,
    recentAlbums: results[1] as List<Album>,
    discover: results[2] as DiscoverFeed?,
  );
});

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final Set<int> _selectedGenres = <int>{};

  String get _genreKey {
    final sorted = _selectedGenres.toList()..sort();
    return sorted.join(',');
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(_homeDataProvider(_genreKey));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(_homeDataProvider(_genreKey).future),
        child: asyncData.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not load home feed: $err',
                style: const TextStyle(color: TacetColors.mutedForeground),
              ),
            ),
          ),
          data: (data) => ListView(
            padding: const EdgeInsets.only(top: 20, bottom: 32),
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: const Text(
                  'Home',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (data.heavyRotation.isNotEmpty) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  child: SectionHeader(
                    title: 'Heavy Rotation',
                    subtitle: 'Most played over the last 30 days',
                    trailing: _SeeAllButton(
                      onTap: () => context.push('/heavy-rotation'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _AlbumHorizontalShelf(
                  albums: data.heavyRotation,
                  horizontalPadding: hPad - 6,
                ),
                const SizedBox(height: 28),
              ],
              if (data.recentAlbums.isNotEmpty) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  child: SectionHeader(
                    title: 'Recently Added',
                    subtitle: 'Latest additions to your library',
                    trailing: _SeeAllButton(onTap: () => context.go('/albums')),
                  ),
                ),
                const SizedBox(height: 12),
                _AlbumHorizontalShelf(
                  albums: data.recentAlbums,
                  horizontalPadding: hPad - 6,
                ),
                const SizedBox(height: 28),
              ],
              if (data.discover != null &&
                  data.discover!.genres.isNotEmpty) ...[
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    itemCount: data.discover!.genres.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final genre = data.discover!.genres[index];
                      final selected = _selectedGenres.contains(genre.id);
                      return FilterChip(
                        label: Text(genre.name),
                        selected: selected,
                        onSelected: (on) {
                          setState(() {
                            if (on) {
                              _selectedGenres.add(genre.id);
                            } else {
                              _selectedGenres.remove(genre.id);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],
              if (data.discover != null)
                for (final shelf in data.discover!.shelves)
                  if (shelf.items.isNotEmpty) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      child: SectionHeader(
                        title: shelf.title,
                        subtitle: shelf.subtitle,
                        trailing: shelf.hasMore
                            ? _SeeAllButton(
                                onTap: () => context.push(
                                  '/discover/${Uri.encodeComponent(shelf.slug)}',
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _AlbumHorizontalShelf(
                      albums: shelf.items,
                      horizontalPadding: hPad - 6,
                    ),
                    const SizedBox(height: 28),
                  ],
              if (data.heavyRotation.isEmpty && data.recentAlbums.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      'Your library is empty or still scanning.',
                      style: TextStyle(color: TacetColors.mutedForeground),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeeAllButton extends StatelessWidget {
  const _SeeAllButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onTap,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'See all',
            style: TextStyle(
              fontSize: 12.5,
              color: TacetColors.mutedForeground,
            ),
          ),
          SizedBox(width: 2),
          Icon(
            LucideIcons.chevronRight,
            size: 14,
            color: TacetColors.mutedForeground,
          ),
        ],
      ),
    );
  }
}

class _AlbumHorizontalShelf extends StatelessWidget {
  const _AlbumHorizontalShelf({
    required this.albums,
    required this.horizontalPadding,
  });

  final List<Album> albums;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        itemCount: albums.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final album = albums[index];
          return SizedBox(
            width: 154,
            child: AlbumCard(
              album: album,
              onTap: () =>
                  context.push('/albums/${Uri.encodeComponent(album.id)}'),
            ),
          );
        },
      ),
    );
  }
}
