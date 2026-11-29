import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/swr_cache.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_card.dart';

const _kDiscoverPageSize = 24;

final _heavyRotationFullProvider = StreamProvider.autoDispose<List<Album>>((
  ref,
) {
  final client = ref.watch(tacetClientProvider);
  ref.watch(tacetSessionProvider.select((s) => s.libraryRevision));
  if (client == null) return Stream.value(const []);
  return swrLiveStream<List<Album>>(
    (onRevalidated) => client.getHeavyRotation(
      days: 90,
      limit: 48,
      onRevalidated: onRevalidated,
    ),
  );
});

class HeavyRotationScreen extends ConsumerWidget {
  const HeavyRotationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncAlbums = ref.watch(_heavyRotationFullProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final cols = TacetBreakpoints.albumGridColumns(contentWidth);

    return Scaffold(
      backgroundColor: TacetColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _BackBar(
              label: 'Home',
              onBack: () => context.canPop() ? context.pop() : context.go('/'),
              hPad: hPad,
            ),
            Expanded(
              child: asyncAlbums.when(
                loading: () => AlbumGridSkeleton(
                  crossAxisCount: cols,
                  horizontalPadding: hPad,
                  bottomPadding: isTablet ? 36 : 104,
                ),
                error: (err, _) => Center(
                  child: Text(
                    '$err',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
                data: (albums) {
                  if (albums.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Play a few albums and your heavy rotation will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: TacetColors.mutedForeground),
                        ),
                      ),
                    );
                  }
                  return CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 18, hPad, 16),
                        sliver: const SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.flame,
                                    size: 20,
                                    color: TacetColors.amber,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Heavy Rotation',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.5,
                                      color: TacetColors.foreground,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 4),
                              Text(
                                "Albums you've been spinning most recently and frequently",
                                style: TextStyle(
                                  fontSize: 13,
                                  color: TacetColors.mutedForeground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          0,
                          hPad,
                          isTablet ? 40 : 104,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 18,
                                crossAxisSpacing: 14,
                                childAspectRatio: 0.74,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final album = albums[index];
                            return AlbumCard(
                              album: album,
                              onTap: () => context.push(
                                albumDetailPath(
                                  album.id,
                                  from: 'Heavy Rotation',
                                ),
                              ),
                            );
                          }, childCount: albums.length),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DiscoverShelfScreen extends ConsumerStatefulWidget {
  const DiscoverShelfScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<DiscoverShelfScreen> createState() =>
      _DiscoverShelfScreenState();
}

class _DiscoverShelfScreenState extends ConsumerState<DiscoverShelfScreen> {
  final List<Album> _items = <Album>[];
  String? _title;
  String? _subtitle;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  Future<void> _loadInitial() async {
    final client = ref.read(tacetClientProvider);
    final genreIds = ref.read(discoverGenreIdsProvider);
    if (client == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await client.getDiscoverShelf(
        widget.slug,
        genreIds: genreIds.isEmpty ? null : genreIds,
        limit: _kDiscoverPageSize,
        offset: 0,
        onRevalidated: (fresh) {
          if (!mounted) return;
          // Avoid wiping out already-paginated pages and jumping scroll.
          if (_items.length > _kDiscoverPageSize) return;
          setState(() {
            _title = fresh.title;
            _subtitle = fresh.subtitle;
            _items
              ..clear()
              ..addAll(fresh.items);
            _hasMore = fresh.hasMore;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _title = page.title;
        _subtitle = page.subtitle;
        _items
          ..clear()
          ..addAll(page.items);
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final client = ref.read(tacetClientProvider);
    final genreIds = ref.read(discoverGenreIdsProvider);
    if (client == null || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await client.getDiscoverShelf(
        widget.slug,
        genreIds: genreIds.isEmpty ? null : genreIds,
        limit: _kDiscoverPageSize,
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final cols = TacetBreakpoints.albumGridColumns(contentWidth);
    final title = _title ?? widget.slug;

    return Scaffold(
      backgroundColor: TacetColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _BackBar(
              label: 'Home',
              onBack: () => context.canPop() ? context.pop() : context.go('/'),
              hPad: hPad,
            ),
            Expanded(
              child: _loading
                  ? AlbumGridSkeleton(
                      crossAxisCount: cols,
                      horizontalPadding: hPad,
                      bottomPadding: isTablet ? 36 : 104,
                    )
                  : _error != null && _items.isEmpty
                  ? Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: TacetColors.mutedForeground,
                        ),
                      ),
                    )
                  : _items.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'No albums found for your selected genres.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: TacetColors.mutedForeground),
                        ),
                      ),
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(hPad, 18, hPad, 16),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.5,
                                    color: TacetColors.foreground,
                                  ),
                                ),
                                if (_subtitle != null &&
                                    _subtitle!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _subtitle!,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 20),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  mainAxisSpacing: 18,
                                  crossAxisSpacing: 14,
                                  childAspectRatio: 0.74,
                                ),
                            delegate: SliverChildBuilderDelegate((
                              context,
                              index,
                            ) {
                              final album = _items[index];
                              return AlbumCard(
                                album: album,
                                onTap: () => context.push(
                                  albumDetailPath(album.id, from: title),
                                ),
                              );
                            }, childCount: _items.length),
                          ),
                        ),
                        if (_hasMore)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: 8,
                                bottom: isTablet ? 40 : 108,
                              ),
                              child: Center(
                                child: TacetButton.outline(
                                  label: _loadingMore
                                      ? 'Loading…'
                                      : 'Load more',
                                  loading: _loadingMore,
                                  onPressed: _loadingMore ? null : _loadMore,
                                ),
                              ),
                            ),
                          )
                        else
                          SliverToBoxAdapter(
                            child: SizedBox(height: isTablet ? 20 : 88),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackBar extends StatelessWidget {
  const _BackBar({
    required this.label,
    required this.onBack,
    required this.hPad,
  });

  final String label;
  final VoidCallback onBack;
  final double hPad;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: EdgeInsets.symmetric(horizontal: hPad - 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TacetColors.border)),
      ),
      child: Row(
        children: [
          TacetButton.ghost(
            leadingIcon: LucideIcons.arrowLeft,
            label: label,
            compact: true,
            onPressed: onBack,
          ),
        ],
      ),
    );
  }
}
