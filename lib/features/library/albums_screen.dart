import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_card.dart';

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
  bool _groupVersions = true;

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

  Future<void> _loadInitial() async {
    final client = ref.read(tacetClientProvider);
    if (client == null) {
      setState(() {
        _items.clear();
        _total = 0;
        _loading = false;
      });
      return;
    }
    final reqId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await client.listLibraryAlbums(
        sort: _sort,
        source: _source,
        groupVersions: _groupVersions,
        limit: _kAlbumsPageSize,
        offset: 0,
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
    if (client == null || _loadingMore || _items.length >= _total) return;
    final reqId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final page = await client.listLibraryAlbums(
        sort: _sort,
        source: _source,
        groupVersions: _groupVersions,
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
        onRefresh: _loadInitial,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _total > 0 ? 'Albums ($_total)' : 'Albums',
                            style: const TextStyle(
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
                          onSelected: (v) {
                            if (v == _sort) return;
                            setState(() => _sort = v);
                            _loadInitial();
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'artist',
                              child: Text('Artist'),
                            ),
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
                              borderRadius: BorderRadius.circular(
                                TacetRadius.md,
                              ),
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
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (value, label) in const [
                            ('all', 'All'),
                            ('local', 'Local'),
                            ('remote', 'Qobuz'),
                          ]) ...[
                            ChoiceChip(
                              label: Text(label),
                              selected: _source == value,
                              onSelected: (selected) {
                                if (!selected || _source == value) return;
                                setState(() => _source = value);
                                _loadInitial();
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          FilterChip(
                            label: const Text('Group versions'),
                            selected: _groupVersions,
                            onSelected: (v) {
                              setState(() => _groupVersions = v);
                              _loadInitial();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Failed to load albums: $_error',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              )
            else if (_items.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'No albums match these filters',
                    style: TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              )
            else ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad - 6, 4, hPad - 6, 20),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.76,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final album = _items[index];
                    return AlbumCard(
                      album: album,
                      onTap: () => context.push(
                        '/albums/${Uri.encodeComponent(album.id)}',
                      ),
                    );
                  }, childCount: _items.length),
                ),
              ),
              if (_loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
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
