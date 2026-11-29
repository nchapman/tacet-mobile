import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';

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

/// "Similar" tab inside [QueuePanel], mirroring
/// `web/src/components/QueueRelatedTab.tsx`.
class QueueRelatedTab extends ConsumerStatefulWidget {
  const QueueRelatedTab({super.key, required this.currentTrackId});

  final String? currentTrackId;

  @override
  ConsumerState<QueueRelatedTab> createState() => _QueueRelatedTabState();
}

class _QueueRelatedTabState extends ConsumerState<QueueRelatedTab> {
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          itemCount: tracks.length,
          itemBuilder: (context, index) {
            final item = tracks[index];
            final added = _recentlyAdded.contains(item.id);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: TacetListRow(
                horizontalPadding: 10,
                verticalPadding: 8,
                leading: AlbumArt(
                  artworkUrl: item.artworkUrl,
                  size: 40,
                  borderRadius: TacetRadius.sm,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TacetIconButton.ghost(
                      icon: added ? LucideIcons.check : LucideIcons.plus,
                      semanticLabel: added ? 'Added to queue' : 'Add to queue',
                      size: 40,
                      iconSize: 16,
                      iconColor: added
                          ? TacetColors.emerald
                          : TacetColors.mutedForeground,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                    const SizedBox(height: 2),
                    Text(
                      item.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
