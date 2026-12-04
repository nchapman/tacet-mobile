import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/add_to_playlist_dialog.dart';
import '../../shared/widgets/scroll_settle_listener.dart';
import '../shell/shell_page_header.dart';
import 'playlist_card.dart';
import 'playlist_providers.dart';

/// All / Local / Qobuz filter pill (shown only when Qobuz playlists exist),
/// matching the segmented control in `web/src/components/PlaylistsView.tsx`.
class PlaylistSourcePill extends StatelessWidget {
  const PlaylistSourcePill({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PlaylistSourceFilter value;
  final ValueChanged<PlaylistSourceFilter> onChanged;

  static const _labels = <(PlaylistSourceFilter, String)>[
    (PlaylistSourceFilter.all, 'All'),
    (PlaylistSourceFilter.local, 'Local'),
    (PlaylistSourceFilter.qobuz, 'Qobuz'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: TacetColors.primary.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: TacetColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (filter, label) in _labels)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(filter),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: filter == value
                      ? TacetColors.primary.withValues(alpha: 0.14)
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: filter == value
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

class PlaylistsScreen extends ConsumerStatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  ConsumerState<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends ConsumerState<PlaylistsScreen> {
  PlaylistSourceFilter _filter = PlaylistSourceFilter.all;
  bool _syncing = false;

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(tacetClientProvider);
    final playlistsAsync = ref.watch(playlistsProvider);
    final qobuzConnected = ref.watch(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final crossAxisCount = TacetBreakpoints.albumGridColumns(contentWidth);

    final all = playlistsAsync.value ?? const <PlaylistSummary>[];
    final hasQobuz = all.any((p) => p.isQobuz);
    final effectiveFilter = hasQobuz ? _filter : PlaylistSourceFilter.all;
    final visible = effectiveFilter == PlaylistSourceFilter.all
        ? all
        : all
              .where((p) => p.source == effectiveFilter.name)
              .toList(growable: false);
    final isLoading = playlistsAsync.isLoading && all.isEmpty;

    Future<void> syncQobuz() async {
      if (_syncing || client == null) return;
      setState(() => _syncing = true);
      final toast = ref.read(tacetToastProvider.notifier);
      try {
        final res = await client.syncPlaylists();
        client.cache.invalidateByPrefix('/api/v1/playlists');
        ref.invalidate(playlistsProvider);
        toast.show(
          'Qobuz Playlists Synced',
          detail:
              '${formatCount(res.synced ?? 0)} ${(res.synced ?? 0) == 1 ? 'playlist' : 'playlists'}',
        );
      } catch (err) {
        toast.show(
          'Sync Failed',
          detail: err.toString(),
          tone: TacetToastTone.error,
        );
      } finally {
        if (mounted) setState(() => _syncing = false);
      }
    }

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          ShellPageHeader(
            title: 'Playlists',
            // Web: the filtered count, shown whenever not loading.
            count: isLoading ? null : formatCount(visible.length),
            // The source pill gets its own row (like Albums/Songs): inline
            // with the actions it overflows the title row on phones.
            bottom: hasQobuz
                ? Row(
                    children: [
                      PlaylistSourcePill(
                        value: effectiveFilter,
                        onChanged: (f) => setState(() => _filter = f),
                      ),
                    ],
                  )
                : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (qobuzConnected) ...[
                  TacetIconButton.ghost(
                    icon: LucideIcons.refreshCw,
                    semanticLabel: 'Sync Qobuz playlists',
                    onPressed: _syncing ? null : syncQobuz,
                  ),
                  const SizedBox(width: 8),
                ],
                TacetButton.secondary(
                  label: 'New Playlist',
                  leadingIcon: LucideIcons.plus,
                  compact: true,
                  // Web: `onDone: (id) => onOpenPlaylist(id)` opens the new
                  // playlist.
                  onPressed: () => showAddToPlaylistDialog(
                    context,
                    title: 'New Playlist',
                    tracks: const <PlaylistTrackInput>[],
                    onDone: (id) => context.push(playlistPath(id)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TacetRefresh(
              onRefresh: () async {
                client?.cache.invalidateByPrefix('/api/v1/playlists');
                ref.invalidate(playlistsProvider);
                // Let the invalidated provider emit before the spinner closes.
                await Future<void>.delayed(const Duration(milliseconds: 300));
              },
              child: ScrollSettleListener(
                onSettled: (_) {},
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (isLoading)
                      SliverAlbumGridSkeleton(
                        crossAxisCount: crossAxisCount,
                        horizontalPadding: hPad,
                        bottomPadding: isTablet ? 36 : 104,
                      )
                    else if (playlistsAsync.hasError && all.isEmpty)
                      SliverFillRemaining(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Failed to load playlists: ${playlistsAsync.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: TacetColors.destructive,
                              ),
                            ),
                          ),
                        ),
                      )
                    else if (visible.isEmpty)
                      SliverFillRemaining(
                        child: _EmptyPlaylists(
                          filter: effectiveFilter,
                          onCreate: () => showAddToPlaylistDialog(
                            context,
                            title: 'New Playlist',
                            tracks: const <PlaylistTrackInput>[],
                            onDone: (id) => context.push(playlistPath(id)),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          16,
                          hPad,
                          isTablet ? 36 : 104,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 18,
                                crossAxisSpacing: 14,
                                childAspectRatio: 0.74,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final pl = visible[index];
                            return PlaylistCard(
                              key: ValueKey(pl.id),
                              playlist: pl,
                              onOpen: () => context.push(playlistPath(pl.id)),
                              onPlay: () => ref
                                  .read(tacetSessionProvider.notifier)
                                  .playSource(PlaylistQueueSource(pl.id)),
                            );
                          }, childCount: visible.length),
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
}

class _EmptyPlaylists extends StatelessWidget {
  const _EmptyPlaylists({required this.filter, required this.onCreate});

  final PlaylistSourceFilter filter;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final (title, body, cta) = switch (filter) {
      PlaylistSourceFilter.local => (
        'No local playlists yet',
        'Create a playlist to mix local files and Qobuz tracks, or save your current queue anytime.',
        'Create a local playlist',
      ),
      PlaylistSourceFilter.qobuz => (
        'No Qobuz playlists synced',
        'Sync your Qobuz account to bring in your Qobuz playlists.',
        null,
      ),
      _ => (
        'No playlists yet',
        'Create a playlist to mix local files and Qobuz tracks, or save your current queue anytime.',
        'Create your first playlist',
      ),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: TacetColors.primary.withValues(alpha: 0.02),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: TacetColors.accent),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.listMusic,
                size: 40,
                color: TacetColors.mutedForeground.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: TacetColors.mutedForeground,
                  height: 1.4,
                ),
              ),
              if (cta != null) ...[
                const SizedBox(height: 18),
                TacetButton.primary(
                  label: cta,
                  leadingIcon: LucideIcons.plus,
                  compact: true,
                  // Web: the empty-state CTA is a `rounded-full` pill.
                  pill: true,
                  onPressed: onCreate,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Prefer the smaller `Prefetcher` surface only when available so the grid
/// stays decoupled from prefetch wiring; kept as a hook for later artwork
/// warming.
// ignore: unused_element
final _prefetcherProvider = prefetcherProvider;
