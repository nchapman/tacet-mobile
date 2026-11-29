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
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/page_header.dart';

const _kSongsPageSize = 80;

final _libraryGenresProvider = FutureProvider.autoDispose<List<GenreSummary>>((
  ref,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) return const [];
  return client.listLibraryGenres().catchError((_) => const <GenreSummary>[]);
});

class SongsScreen extends ConsumerStatefulWidget {
  const SongsScreen({super.key});

  @override
  ConsumerState<SongsScreen> createState() => _SongsScreenState();
}

class _SongsScreenState extends ConsumerState<SongsScreen> {
  final _scrollController = ScrollController();
  String? _genre;
  String _sort = 'artist';

  final List<Track> _items = <Track>[];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;

  static const _sortLabels = <String, String>{
    'artist': 'Artist',
    'title': 'Title',
    'album': 'Album',
    'added': 'Recently Added',
    'plays': 'Most Played',
    'quality': 'Highest Quality',
  };

  static const _descSorts = <String>{'added', 'plays', 'quality'};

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

  Future<void> _loadInitial({bool forceRefresh = false}) async {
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
      final page = await client.listLibraryTracks(
        genre: _genre,
        sort: _sort,
        dir: _descSorts.contains(_sort) ? 'desc' : 'asc',
        limit: _kSongsPageSize,
        offset: 0,
        forceRefresh: forceRefresh,
        onRevalidated: (fresh) {
          if (!mounted || reqId != _requestId) return;
          if (_items.length > _kSongsPageSize) return;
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
    if (client == null || _loadingMore || _items.length >= _total) return;
    final reqId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final page = await client.listLibraryTracks(
        genre: _genre,
        sort: _sort,
        dir: _descSorts.contains(_sort) ? 'desc' : 'asc',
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
    final genres =
        ref.watch(_libraryGenresProvider).value ?? const <GenreSummary>[];
    final currentTrackId = ref.watch(
      tacetSessionProvider.select((s) => s.activeZone?.currentTrack?.id),
    );
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final notifier = ref.read(tacetSessionProvider.notifier);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageHeader(
            title: 'Songs',
            count: _total > 0 ? formatCount(_total) : null,
            bottom: Row(
              children: [
                if (genres.isNotEmpty) ...[
                  _DropdownPill<String?>(
                    label: _genre ?? 'All genres',
                    value: _genre,
                    items: [
                      const (null, 'All genres'),
                      for (final g in genres)
                        (
                          g.name,
                          g.trackCount > 0
                              ? '${g.name} (${g.trackCount})'
                              : g.name,
                        ),
                    ],
                    onSelected: (next) {
                      if (next == _genre) return;
                      setState(() => _genre = next);
                      _loadInitial();
                    },
                  ),
                  const SizedBox(width: 10),
                ],
                _DropdownPill<String>(
                  label: _sortLabels[_sort] ?? 'Artist',
                  value: _sort,
                  items: [
                    for (final e in _sortLabels.entries) (e.key, e.value),
                  ],
                  onSelected: (next) {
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
                    SliverSongListSkeleton(horizontalPadding: hPad)
                  else if (_error != null && _items.isEmpty)
                    SliverFillRemaining(
                      child: Center(
                        child: Text(
                          _error!,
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
                          'No matching songs.',
                          style: TextStyle(color: TacetColors.mutedForeground),
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        8,
                        hPad,
                        isTablet ? 36 : 104,
                      ),
                      sliver: SliverList.builder(
                        itemCount: _items.length,
                        itemBuilder: (context, index) {
                          final track = _items[index];
                          final isCurrent = track.id == currentTrackId;
                          final qual = formatAudioQualityBadge(
                            format: track.ext,
                            bitDepth: track.bitDepth,
                            sampleRate: track.sampleRate,
                          );
                          return Container(
                            decoration: isCurrent
                                ? BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(10),
                                  )
                                : null,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              leading: AlbumArt(
                                artworkUrl: track.artworkUrl,
                                size: 42,
                                borderRadius: TacetRadius.sm,
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: isCurrent
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: isCurrent
                                            ? TacetColors.emerald
                                            : TacetColors.foreground,
                                      ),
                                    ),
                                  ),
                                  if (track.explicit == true) ...[
                                    const SizedBox(width: 6),
                                    const ExplicitBadge(),
                                  ],
                                ],
                              ),
                              subtitle: Row(
                                children: [
                                  Flexible(
                                    child: GestureDetector(
                                      onTap: () => context.push(
                                        artistDetailPath(
                                          track.artist,
                                          from: 'Songs',
                                        ),
                                      ),
                                      child: Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (track.album.isNotEmpty) ...[
                                    const Text(
                                      ' · ',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                    Flexible(
                                      child: GestureDetector(
                                        onTap: track.albumId != null
                                            ? () => context.push(
                                                albumDetailPath(
                                                  track.albumId!,
                                                  from: 'Songs',
                                                ),
                                              )
                                            : null,
                                        child: Text(
                                          track.album,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: TacetColors.subtleForeground,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isCurrent) ...[
                                    const PlayingBars(height: 12),
                                    const SizedBox(width: 10),
                                  ],
                                  if (isTablet && qual != null) ...[
                                    Text(
                                      qual,
                                      style: TextStyle(
                                        fontFamily: TacetTheme.monoFontFamily,
                                        fontSize: 11,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                  ],
                                  Text(
                                    formatDuration(track.durationSec),
                                    style: TextStyle(
                                      fontFamily: TacetTheme.monoFontFamily,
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
                                        case 'radio':
                                          triggerRadioStation(
                                            ref,
                                            kind: RadioSeedKind.track,
                                            id: track.id,
                                            fallbackLabel: track.title,
                                          );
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
                                        case 'album':
                                          final albumId = track.albumId;
                                          if (albumId != null &&
                                              albumId.isNotEmpty) {
                                            context.push(
                                              albumDetailPath(
                                                albumId,
                                                from: 'Songs',
                                              ),
                                            );
                                          }
                                        case 'artist':
                                          if (track.artist.isNotEmpty) {
                                            context.push(
                                              artistDetailPath(
                                                track.artist,
                                                from: 'Songs',
                                              ),
                                            );
                                          }
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'radio',
                                        child: Text('Start Track Radio'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'next',
                                        child: Text('Play Next'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'end',
                                        child: Text('Append to Queue'),
                                      ),
                                      if ((track.albumId ?? '').isNotEmpty)
                                        const PopupMenuItem(
                                          value: 'album',
                                          child: Text('Go to Album'),
                                        ),
                                      if (track.artist.isNotEmpty)
                                        const PopupMenuItem(
                                          value: 'artist',
                                          child: Text('Go to Artist'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              onTap: () => notifier.playSource(
                                TracksQueueSource([track.id]),
                              ),
                            ),
                          );
                        },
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

class _DropdownPill<T> extends StatelessWidget {
  const _DropdownPill({
    required this.label,
    required this.value,
    required this.items,
    required this.onSelected,
  });

  final String label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      onSelected: (index) => onSelected(items[index].$1),
      color: TacetColors.popover,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: TacetColors.borderStrong),
      ),
      itemBuilder: (_) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem(
            value: i,
            child: Row(
              children: [
                Expanded(child: Text(items[i].$2)),
                if (items[i].$1 == value)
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
              label,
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
