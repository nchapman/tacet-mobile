import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/api/models.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/tacet_session.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/track_overflow_menu.dart';

/// Lazy track row for [AlbumDetailScreen] with an isolated playback `.select()`
/// subscription so only the active/previous rows rebuild on track changes.
class AlbumTrackRow extends ConsumerWidget {
  const AlbumTrackRow({
    super.key,
    required this.album,
    required this.track,
    required this.trackIndex,
    required this.isRemote,
    required this.onAddRemoteTrack,
  });

  final Album album;
  final Track track;
  final int trackIndex;
  final bool isRemote;
  final Future<void> Function(Track track) onAddRemoteTrack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowState = ref.watch(
      tacetSessionProvider.select((s) {
        final isCurrent = s.activeZone?.currentTrack?.id == track.id;
        return (
          isCurrent: isCurrent,
          isPlaying: isCurrent && s.activeZone?.state == PlaybackState.playing,
        );
      }),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
    void playFromHere() =>
        notifier.playSource(AlbumQueueSource(album.id), startIndex: trackIndex);

    return TacetListRow(
      selected: rowState.isCurrent,
      horizontalPadding: 6,
      verticalPadding: 8,
      leading: SizedBox(
        width: 28,
        child: rowState.isCurrent
            ? Center(
                child: rowState.isPlaying
                    ? const PlayingBars()
                    : const Icon(
                        LucideIcons.volume2,
                        size: 15,
                        color: TacetColors.emerald,
                      ),
              )
            : Text(
                '${track.trackNumber ?? (trackIndex + 1)}',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 13,
                  color: TacetColors.subtleForeground,
                ),
              ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Hidden on phones, like web's `hidden sm:block` duration.
          if (TacetBreakpoints.isSmUp(context))
            Text(
              formatDuration(track.durationSec),
              style: const TextStyle(
                fontSize: 12.5,
                color: TacetColors.subtleForeground,
              ),
            ),
          TrackOverflowMenu(
            track: track,
            playLabel: 'Play from here',
            onPlay: playFromHere,
            onAddToLibrary: isRemote && track.externalId != null
                ? () => onAddRemoteTrack(track)
                : null,
          ),
        ],
      ),
      onTap: playFromHere,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: rowState.isCurrent
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: rowState.isCurrent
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
          if (track.artist != album.artist) ...[
            const SizedBox(height: 2),
            TacetLink(
              label: track.artist,
              onPressed: track.artist.isEmpty
                  ? null
                  : () => context.push(
                      artistDetailPath(track.artist, from: album.title),
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
