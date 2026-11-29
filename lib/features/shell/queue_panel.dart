import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';

enum _QueueTab { upNext, similar }

final _queueRelatedTracksProvider = FutureProvider.autoDispose
    .family<List<Track>, String>((ref, trackId) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null || trackId.isEmpty) return const [];

      Object? firstError;
      var anySucceeded = false;

      final results = await Future.wait([
        client
            .getUnifiedSimilarTracks(trackId, limit: 20)
            .then((r) {
              anySucceeded = true;
              return r.items.map((i) => i.track).toList(growable: false);
            })
            .catchError((Object err) {
              firstError ??= err;
              return const <Track>[];
            }),
        client
            .previewRadio(kind: RadioSeedKind.track, id: trackId, limit: 20)
            .then((r) {
              anySucceeded = true;
              return r.tracks;
            })
            .catchError((Object err) {
              firstError ??= err;
              return const <Track>[];
            }),
      ]);

      if (!anySucceeded && firstError != null) {
        throw firstError!;
      }

      final similar = results[0];
      if (similar.isNotEmpty) return similar;
      // Fallback to Radio preview for cold tracks without similarity neighbors.
      return results[1].where((t) => t.id != trackId).toList(growable: false);
    });

class QueuePanel extends ConsumerStatefulWidget {
  const QueuePanel({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  ConsumerState<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends ConsumerState<QueuePanel> {
  _QueueTab _tab = _QueueTab.upNext;

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          items: s.activeZone?.queue ?? const <QueueItem>[],
          currentItemId: s.activeZone?.currentItemId,
          currentTrackId: s.activeZone?.currentTrack?.id,
        ),
      ),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
    final items = snap.items;
    final currentItemId = snap.currentItemId;
    final currentTrackId = snap.currentTrackId;
    final currentIdx = currentItemId == null
        ? -1
        : items.indexWhere((q) => q.itemId == currentItemId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Row(
            children: [
              const Icon(
                LucideIcons.listMusic,
                size: 16,
                color: TacetColors.mutedForeground,
              ),
              const SizedBox(width: 8),
              const Text(
                'Queue',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(width: 8),
                TacetBadge.mono(label: '${items.length}'),
              ],
              const Spacer(),
              if (_tab == _QueueTab.upNext && items.isNotEmpty)
                TextButton(
                  onPressed: () => notifier.clearQueue(),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ),
              if (widget.onClose != null)
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: widget.onClose,
                ),
            ],
          ),
        ),
        // Up Next | Similar tab bar matching web's QueueDrawer.tsx
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _QueueTabButton(
                label: 'Up Next',
                selected: _tab == _QueueTab.upNext,
                onTap: () => setState(() => _tab = _QueueTab.upNext),
              ),
              const SizedBox(width: 18),
              _QueueTabButton(
                label: 'Similar',
                selected: _tab == _QueueTab.similar,
                onTap: () => setState(() => _tab = _QueueTab.similar),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          // Isolate ListTile ink/highlight painting inside a clipped Material
          // so scrolled active-row highlights never bleed into the header.
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.hardEdge,
            child: _tab == _QueueTab.similar
                ? _QueueRelatedTab(currentTrackId: currentTrackId)
                : items.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Queue is empty',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: TacetColors.foreground,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Play an album or add tracks to build a queue.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    itemCount: items.length,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    onReorderItem: (oldIndex, newIndex) {
                      if (newIndex == oldIndex) return;
                      notifier.moveItem(items[oldIndex].itemId, newIndex);
                    },
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isCurrent = item.itemId == currentItemId;
                      final isPlayed = currentIdx > 0 && index < currentIdx;
                      final sectionHeader = index == 0 && isPlayed
                          ? 'PLAYED EARLIER'
                          : isCurrent
                          ? 'NOW PLAYING'
                          : (currentIdx >= 0 && index == currentIdx + 1)
                          ? 'NEXT UP'
                          : null;

                      return Column(
                        key: ValueKey(item.itemId),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sectionHeader != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                              child: Text(
                                sectionHeader,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.0,
                                  color: TacetColors.subtleForeground,
                                ),
                              ),
                            ),
                          Opacity(
                            opacity: isPlayed ? 0.55 : 1.0,
                            child: Dismissible(
                              key: ValueKey('dismiss-${item.itemId}'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 16),
                                color: TacetColors.destructive.withValues(
                                  alpha: 0.25,
                                ),
                                child: const Icon(
                                  LucideIcons.trash2,
                                  size: 18,
                                  color: TacetColors.destructive,
                                ),
                              ),
                              onDismissed: (_) =>
                                  notifier.removeItem(item.itemId),
                              child: ListTile(
                                dense: true,
                                selected: isCurrent,
                                selectedTileColor: TacetColors.navActive,
                                leading: AlbumArt(
                                  artworkUrl: item.track.artworkUrl,
                                  size: 40,
                                  borderRadius: TacetRadius.sm,
                                ),
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: isCurrent
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: isCurrent
                                              ? TacetColors.emerald
                                              : TacetColors.foreground,
                                        ),
                                      ),
                                    ),
                                    if (item.track.explicit == true) ...[
                                      const SizedBox(width: 5),
                                      const ExplicitBadge(),
                                    ],
                                  ],
                                ),
                                subtitle: GestureDetector(
                                  onTap: item.track.artist.isEmpty
                                      ? null
                                      : () {
                                          widget.onClose?.call();
                                          context.push(
                                            artistDetailPath(item.track.artist),
                                          );
                                        },
                                  child: Text(
                                    item.track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      formatDuration(item.track.durationSec),
                                      style: const TextStyle(
                                        fontFamily: TacetTheme.monoFontFamily,
                                        fontSize: 11.5,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: const Icon(
                                        LucideIcons.gripVertical,
                                        size: 15,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () => notifier.jumpItem(item.itemId),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _QueueTabButton extends StatelessWidget {
  const _QueueTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? Colors.white : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? TacetColors.foreground
                : TacetColors.mutedForeground,
          ),
        ),
      ),
    );
  }
}

class _QueueRelatedTab extends ConsumerStatefulWidget {
  const _QueueRelatedTab({required this.currentTrackId});

  final String? currentTrackId;

  @override
  ConsumerState<_QueueRelatedTab> createState() => _QueueRelatedTabState();
}

class _QueueRelatedTabState extends ConsumerState<_QueueRelatedTab> {
  final Set<String> _recentlyAdded = <String>{};
  final Map<String, Timer> _timers = <String, Timer>{};

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }

  Future<void> _queueTrack(
    Track track, {
    QueuePosition position = QueuePosition.end,
  }) async {
    try {
      await ref
          .read(tacetSessionProvider.notifier)
          .addSource(TracksQueueSource([track.id]), position: position);
      if (!mounted) return;
      setState(() => _recentlyAdded.add(track.id));
      _timers.remove(track.id)?.cancel();
      _timers[track.id] = Timer(const Duration(milliseconds: 1400), () {
        _timers.remove(track.id);
        if (mounted) {
          setState(() => _recentlyAdded.remove(track.id));
        }
      });
    } catch (err) {
      if (!mounted) return;
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not add track to queue',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    }
  }

  Future<void> _playTrack(Track track) async {
    try {
      await ref
          .read(tacetSessionProvider.notifier)
          .playSource(TracksQueueSource([track.id]));
    } catch (err) {
      if (!mounted) return;
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not play track',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trackId = widget.currentTrackId;
    if (trackId == null || trackId.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Nothing playing',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Start playing a track to discover similar music.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final asyncTracks = ref.watch(_queueRelatedTracksProvider(trackId));
    return asyncTracks.when(
      loading: () => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(height: 12),
            Text(
              'Finding similar tracks…',
              style: TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not load similar tracks: $err',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: TacetColors.mutedForeground,
            ),
          ),
        ),
      ),
      data: (tracks) {
        if (tracks.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No similar tracks yet',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: TacetColors.foreground,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Enable Sonic Analysis or Recommendations in Settings to discover related tracks.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: tracks.length,
          itemBuilder: (context, index) {
            final item = tracks[index];
            final added = _recentlyAdded.contains(item.id);
            return ListTile(
              dense: true,
              leading: AlbumArt(
                artworkUrl: item.artworkUrl,
                size: 40,
                borderRadius: TacetRadius.sm,
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                  ),
                  if (item.explicit == true) ...[
                    const SizedBox(width: 5),
                    const ExplicitBadge(),
                  ],
                ],
              ),
              subtitle: Text(
                item.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: TacetColors.mutedForeground,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: added ? 'Added to queue' : 'Add to queue',
                    icon: Icon(
                      added ? LucideIcons.check : LucideIcons.plus,
                      size: 16,
                      color: added
                          ? TacetColors.emerald
                          : TacetColors.mutedForeground,
                    ),
                    onPressed: () => _queueTrack(item),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(
                      LucideIcons.ellipsisVertical,
                      size: 15,
                      color: TacetColors.mutedForeground,
                    ),
                    color: TacetColors.popover,
                    onSelected: (action) {
                      if (action == 'next') {
                        _queueTrack(item, position: QueuePosition.next);
                      } else if (action == 'play') {
                        _playTrack(item);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'play', child: Text('Play Now')),
                      PopupMenuItem(value: 'next', child: Text('Play Next')),
                    ],
                  ),
                ],
              ),
              onTap: () => _playTrack(item),
            );
          },
        );
      },
    );
  }
}
