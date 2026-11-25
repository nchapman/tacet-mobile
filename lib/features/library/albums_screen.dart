import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/page_header.dart';

const _kAlbumsPageSize = 60;

class AlbumsScreen extends ConsumerStatefulWidget {
  const AlbumsScreen({super.key});

  @override
  ConsumerState<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends ConsumerState<AlbumsScreen> {
  final _scrollController = ScrollController();
  String _sort = 'artist';
  String _source = 'all';

  final List<Album> _items = <Album>[];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore || _items.length >= _total) return;
    if (_scrollController.position.extentAfter < 500) {
      _loadMore();
    }
  }

  Future<void> _loadInitial({
    bool? groupVersionsOverride,
    bool forceRefresh = false,
  }) async {
    final client = ref.read(tacetClientProvider);
    final groupVersions =
        groupVersionsOverride ?? ref.read(groupVersionsProvider);
    if (client == null) {
      setState(() {
        _items.clear();
        _total = 0;
        _loading = false;
      });
      return;
    }
    final reqId = ++_requestId;
    if (_items.isEmpty) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
      });
    } else {
      _loadingMore = false;
      _error = null;
    }
    try {
      final page = await client.listLibraryAlbums(
        sort: _sort,
        source: _source,
        groupVersions: groupVersions,
        limit: _kAlbumsPageSize,
        offset: 0,
        forceRefresh: forceRefresh,
        onRevalidated: (fresh) {
          if (!mounted || reqId != _requestId) return;
          // Avoid wiping out already-paginated pages and jumping scroll.
          if (_items.length > _kAlbumsPageSize) return;
          setState(() {
            _items
              ..clear()
              ..addAll(fresh.items);
            _total = fresh.total;
          });
        },
      );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final client = ref.read(tacetClientProvider);
    final groupVersions = ref.read(groupVersionsProvider);
    if (client == null || _loadingMore || _items.length >= _total) return;
    final reqId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final page = await client.listLibraryAlbums(
        sort: _sort,
        source: _source,
        groupVersions: groupVersions,
        limit: _kAlbumsPageSize,
        offset: _items.length,
      );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || reqId != _requestId) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(groupVersionsProvider, (prev, next) {
      if (prev != next) {
        _loadInitial(groupVersionsOverride: next);
      }
    });
    ref.listen(tacetClientProvider, (prev, next) {
      if (prev != next && next != null) {
        _loadInitial(forceRefresh: true);
      }
    });
    ref.listen<String?>(
      tacetSessionProvider.select((s) => s.libraryStatus?.etag),
      (prev, next) {
        if (prev != null && next != null && prev != next) {
          _loadInitial(forceRefresh: true);
        }
      },
    );

    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final hasRemote = ref.watch(
      tacetSessionProvider.select(
        (s) =>
            (s.qobuzStatus?.authenticated ?? false) ||
            (s.libraryStatus?.providers.any(
                  (p) => p.sourceType == 'remote' && p.albums > 0,
                ) ??
                false),
      ),
    );
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final crossAxisCount = TacetBreakpoints.albumGridColumns(contentWidth);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageHeader(
            title: 'Albums',
            count: _total > 0 ? '$_total' : null,
            bottom: Row(
              children: [
                if (hasRemote) ...[
                  _SourceSegmentedPill(
                    value: _source,
                    onChanged: (next) {
                      if (next == _source) return;
                      setState(() => _source = next);
                      _loadInitial();
                    },
                  ),
                  const SizedBox(width: 10),
                ],
                _SortDropdownPill(
                  value: _sort,
                  onChanged: (next) {
                    if (next == _sort) return;
                    setState(() => _sort = next);
                    _loadInitial();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadInitial(forceRefresh: true),
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  if (_loading && _items.isEmpty)
                    SliverAlbumGridSkeleton(
                      crossAxisCount: crossAxisCount,
                      horizontalPadding: hPad,
                      bottomPadding: isTablet ? 36 : 104,
                    )
                  else if (_error != null && _items.isEmpty)
                    SliverFillRemaining(
                      child: Center(
                        child: Text(
                          'Failed to load albums: $_error',
                          style: const TextStyle(
                            color: TacetColors.mutedForeground,
                          ),
                        ),
                      ),
                    )
                  else if (_items.isEmpty)
                    const SliverFillRemaining(
                      child: Center(
                        child: Text(
                          'No matching albums in your library.',
                          style: TextStyle(color: TacetColors.mutedForeground),
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        16,
                        hPad,
                        isTablet ? 36 : 104,
                      ),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          mainAxisSpacing: 18,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.74,
                        ),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final album = _items[index];
                          return AlbumCard(
                            key: ValueKey(album.id),
                            album: album,
                            onTap: () => context.push(
                              albumDetailPath(album.id, from: 'Albums'),
                            ),
                          );
                        }, childCount: _items.length),
                      ),
                    ),
                    if (_loadingMore)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 104),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceSegmentedPill extends StatelessWidget {
  const _SourceSegmentedPill({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = <(String, String)>[
    ('all', 'All'),
    ('local', 'Local'),
    ('remote', 'Qobuz'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: TacetColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (id, label) in _options)
            GestureDetector(
              onTap: () => onChanged(id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: value == id
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: value == id
                        ? TacetColors.foreground
                        : TacetColors.mutedForeground,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SortDropdownPill extends StatelessWidget {
  const _SortDropdownPill({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _labels = <String, String>{
    'artist': 'Artist',
    'title': 'Title',
    'year': 'Year',
    'added': 'Recently Added',
    'plays': 'Most Played',
  };

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onChanged,
      color: TacetColors.popover,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: TacetColors.borderStrong),
      ),
      itemBuilder: (_) => [
        for (final entry in _labels.entries)
          PopupMenuItem(
            value: entry.key,
            child: Row(
              children: [
                Expanded(child: Text(entry.value)),
                if (entry.key == value)
                  const Icon(
                    LucideIcons.check,
                    size: 14,
                    color: TacetColors.emerald,
                  ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _labels[value] ?? 'Artist',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: TacetColors.foreground,
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: TacetColors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}
