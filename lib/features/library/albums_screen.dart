import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_card.dart';

final _albumsProvider = FutureProvider.family<PagedResponse<Album>, String>((
  ref,
  sort,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) {
    return const PagedResponse(items: [], total: 0, limit: 0, offset: 0);
  }
  return client.listLibraryAlbums(sort: sort, groupVersions: true, limit: 120);
});

class AlbumsScreen extends ConsumerStatefulWidget {
  const AlbumsScreen({super.key});

  @override
  ConsumerState<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends ConsumerState<AlbumsScreen> {
  String _sort = 'artist';

  @override
  Widget build(BuildContext context) {
    final asyncAlbums = ref.watch(_albumsProvider(_sort));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final crossAxisCount = TacetBreakpoints.albumGridColumns(contentWidth);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(_albumsProvider(_sort).future),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 16),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Albums',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                          color: TacetColors.foreground,
                        ),
                      ),
                    ),
                    if (!isTablet) ...[
                      OutlinedButton.icon(
                        onPressed: () => context.go('/songs'),
                        icon: const Icon(LucideIcons.listMusic, size: 15),
                        label: const Text('Songs'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    PopupMenuButton<String>(
                      initialValue: _sort,
                      color: TacetColors.popover,
                      onSelected: (v) => setState(() => _sort = v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'artist', child: Text('Artist')),
                        PopupMenuItem(value: 'title', child: Text('Title')),
                        PopupMenuItem(value: 'year', child: Text('Year')),
                        PopupMenuItem(
                          value: 'added',
                          child: Text('Recently Added'),
                        ),
                        PopupMenuItem(
                          value: 'plays',
                          child: Text('Most Played'),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: TacetColors.muted,
                          borderRadius: BorderRadius.circular(TacetRadius.md),
                          border: Border.all(color: TacetColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.arrowUpDown,
                              size: 14,
                              color: TacetColors.mutedForeground,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _sortLabel(_sort),
                              style: const TextStyle(
                                fontSize: 13,
                                color: TacetColors.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            asyncAlbums.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Failed to load albums: $err',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return const SliverFillRemaining(
                    child: Center(
                      child: Text(
                        'No albums in library',
                        style: TextStyle(color: TacetColors.mutedForeground),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad - 6, 0, hPad - 6, 32),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.76,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final album = page.items[index];
                      return AlbumCard(
                        album: album,
                        onTap: () => context.push(
                          '/albums/${Uri.encodeComponent(album.id)}',
                        ),
                      );
                    }, childCount: page.items.length),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _sortLabel(String sort) {
    return switch (sort) {
      'title' => 'Title',
      'year' => 'Year',
      'added' => 'Added',
      'plays' => 'Plays',
      _ => 'Artist',
    };
  }
}
