import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/prefetch_intent_region.dart';
import '../../shared/widgets/scroll_settle_listener.dart';

const _kArtistsPageSize = 100;

class ArtistsScreen extends ConsumerStatefulWidget {
  const ArtistsScreen({super.key});

  @override
  ConsumerState<ArtistsScreen> createState() => _ArtistsScreenState();
}

class _ArtistsScreenState extends ConsumerState<ArtistsScreen> {
  final _scrollController = ScrollController();
  final List<ArtistSummary> _items = [];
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
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loadingMore || _loading) return;
    if (_items.length >= _total) return;
    if (_scrollController.position.extentAfter < 500) {
      _loadMore();
    }
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final reqId = ++_requestId;
    if (_items.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      _loadingMore = false;
      _error = null;
    }
    try {
      final page = await client.listLibraryArtists(
        limit: _kArtistsPageSize,
        offset: 0,
        forceRefresh: forceRefresh,
        onRevalidated: (fresh) {
          if (!mounted || reqId != _requestId) return;
          if (_items.length > _kArtistsPageSize) return;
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _prefetchVisibleViewport(_scrollController.position);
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
      final page = await client.listLibraryArtists(
        limit: _kArtistsPageSize,
        offset: _items.length,
      );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted && reqId == _requestId) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _prefetchVisibleViewport(ScrollMetrics metrics) {
    if (_items.isEmpty || !mounted) return;
    final prefetcher = ref.read(prefetcherProvider);
    if (prefetcher == null) return;

    const rowExtent = 62.0;
    final offset = (metrics.pixels - 8.0).clamp(0.0, double.infinity);
    final startIdx = (offset / rowExtent).floor().clamp(0, _items.length);
    final endIdx = ((offset + metrics.viewportDimension) / rowExtent)
        .ceil()
        .clamp(0, _items.length);
    var count = 0;
    for (var i = startIdx; i < endIdx && count < 6; i++) {
      prefetcher.prefetchArtist(
        _items[i].name,
        highPriority: false,
        includeQobuz: false,
      );
      count++;
    }
  }

  @override
  Widget build(BuildContext context) {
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

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageHeader(
            title: 'Artists',
            trailing: _total > 0
                ? Text(
                    formatCount(_total),
                    style: TextStyle(
                      fontFamily: TacetTheme.monoFontFamily,
                      fontSize: 13,
                      color: TacetColors.mutedForeground.withValues(alpha: 0.8),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadInitial(forceRefresh: true),
              child: _loading && _items.isEmpty
                  ? ArtistListSkeleton(horizontalPadding: hPad)
                  : _error != null && _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Failed to load artists: $_error',
                                style: const TextStyle(
                                  color: TacetColors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: const Center(
                            child: Text(
                              'No artists in library',
                              style: TextStyle(
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ScrollSettleListener(
                      onSettled: _prefetchVisibleViewport,
                      child: CustomScrollView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              hPad,
                              8,
                              hPad,
                              _loadingMore ? 8 : (isTablet ? 36 : 104),
                            ),
                            sliver: SliverPrototypeExtentList.builder(
                              prototypeItem: _buildArtistRow(
                                context,
                                _items.first,
                              ),
                              itemCount: _items.length,
                              itemBuilder: (context, index) =>
                                  _buildArtistRow(context, _items[index]),
                            ),
                          ),
                          if (_loadingMore)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  0,
                                  12,
                                  0,
                                  isTablet ? 36 : 104,
                                ),
                                child: const Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtistRow(BuildContext context, ArtistSummary artist) {
    return PrefetchIntentRegion(
      onIntent: () => ref.read(prefetcherProvider)?.prefetchArtist(artist.name),
      child: TacetListRow(
        horizontalPadding: 6,
        verticalPadding: 8,
        leading: AlbumArt(
          artworkUrl: artist.artworkUrl,
          size: 46,
          borderRadius: 23,
          placeholderIcon: LucideIcons.user,
        ),
        trailing: const Icon(
          LucideIcons.chevronRight,
          size: 16,
          color: TacetColors.subtleForeground,
        ),
        onTap: () =>
            context.push(artistDetailPath(artist.name, from: 'Artists')),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: TacetColors.foreground,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'} · ${artist.trackCount} ${artist.trackCount == 1 ? 'track' : 'tracks'}',
              style: const TextStyle(
                fontSize: 12,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
