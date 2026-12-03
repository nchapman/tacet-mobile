import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/playlist_artwork.dart';

/// Grid card for a playlist, matching web's `PlaylistCard`: artwork with a
/// play affordance when non-empty, then name and a
/// "Qobuz · N tracks · duration" subtitle.
class PlaylistCard extends ConsumerWidget {
  const PlaylistCard({
    super.key,
    required this.playlist,
    required this.onOpen,
    required this.onPlay,
  });

  final PlaylistSummary playlist;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final durationLabel = playlist.durationSec > 0
        ? formatTotalDuration(playlist.durationSec)
        : null;
    final subtitle = StringBuffer(playlist.isQobuz ? 'Qobuz · ' : '')
      ..write(
        '${formatCount(playlist.trackCount)} ${playlist.trackCount == 1 ? 'track' : 'tracks'}',
      );
    if (durationLabel != null) subtitle.write(' · $durationLabel');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PlaylistArtwork(playlist: playlist),
                if (playlist.trackCount > 0)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: TacetIconButton.ghost(
                      icon: LucideIcons.play,
                      size: 40,
                      iconSize: 16,
                      semanticLabel: 'Play ${playlist.name}',
                      onPressed: onPlay,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: onOpen,
          behavior: HitTestBehavior.opaque,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: TacetColors.foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle.toString(),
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
      ],
    );
  }
}
