import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';

const _kSongsPageSize = 80;

class SongsScreen extends ConsumerStatefulWidget {
  const SongsScreen({super.key});

  @override
  ConsumerState<SongsScreen> createState() => _SongsScreenState();
}

class _SongsScreenState extends ConsumerState<SongsScreen> {
  final _scrollController = ScrollController();
  String _source = 'all';

  final List<Track> _items = <Track>[];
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
      final page = await client.listLibraryTracks(
        source: _source,
        sort: 'album',
        limit: _kSongsPageSize,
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
      final page = await client.listLibraryTracks(
        source: _source,
        sort: 'album',
        limit: _kSongsPageSize,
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
    final notifier = ref.read(tacetSessionProvider.notifier);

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
                    Text(
                      _total > 0 ? 'Songs (${formatCount(_total)})' : 'Songs',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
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
                      ],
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
                    'Failed to load songs: $_error',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              )
            else if (_items.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'No songs in library',
                    style: TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              )
            else ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad - 8, 24),
                sliver: SliverList.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final track = _items[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.only(top: 2, bottom: 2),
                      leading: AlbumArt(
                        artworkUrl: track.artworkUrl,
                        size: 42,
                        borderRadius: TacetRadius.sm,
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: TacetColors.foreground,
                        ),
                      ),
                      subtitle: Text(
                        '${track.artist} · ${track.album}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: TacetColors.mutedForeground,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatDuration(track.durationSec),
                            style: const TextStyle(
                              fontSize: 12,
                              color: TacetColors.subtleForeground,
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: const Icon(
                              LucideIcons.ellipsisVertical,
                              size: 16,
                              color: TacetColors.mutedForeground,
                            ),
                            color: TacetColors.popover,
                            onSelected: (action) {
                              switch (action) {
                                case 'next':
                                  notifier.addSource(
                                    TracksQueueSource([track.id]),
                                    position: QueuePosition.next,
                                  );
                                case 'end':
                                  notifier.addSource(
                                    TracksQueueSource([track.id]),
                                    position: QueuePosition.end,
                                  );
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'next',
                                child: Text('Play Next'),
                              ),
                              PopupMenuItem(
                                value: 'end',
                                child: Text('Add to Queue'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      onTap: () =>
                          notifier.playSource(TracksQueueSource([track.id])),
                    );
                  },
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
}
