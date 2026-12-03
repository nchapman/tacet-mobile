import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';
import 'album_art.dart';

/// Renders a playlist's cover artwork, matching
/// `web/src/components/playlists/PlaylistArtwork.tsx`:
/// - a crisp 2x2 mosaic when 4+ distinct album covers exist,
/// - a single cover when a custom artwork or 1–3 covers exist,
/// - a dark-glass [LucideIcons.listMusic] placeholder when empty.
class PlaylistArtwork extends ConsumerWidget {
  const PlaylistArtwork({
    super.key,
    required this.playlist,
    this.borderRadius = 12,
    this.iconSize = 48,
  });

  final PlaylistSummary playlist;
  final double borderRadius;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final urls = playlist.mosaicArtworkUrls.take(4).toList(growable: false);
    final clip = BorderRadius.circular(borderRadius);
    if (urls.length >= 4) {
      return ClipRRect(
        borderRadius: clip,
        child: SizedBox.expand(
          child: Column(
            children: [
              for (var row = 0; row < 2; row++)
                Expanded(
                  child: Row(
                    children: [
                      for (var col = 0; col < 2; col++)
                        Expanded(
                          child: AlbumArt(
                            artworkUrl: urls[row * 2 + col],
                            borderRadius: 0,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final single = (playlist.artworkUrl?.isNotEmpty ?? false)
        ? playlist.artworkUrl!
        : (urls.isNotEmpty ? urls.first : null);
    if (single != null) {
      return AlbumArt(artworkUrl: single, borderRadius: borderRadius);
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: clip,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x14FFFFFF), Color(0x0AFFFFFF), Color(0x00FFFFFF)],
        ),
      ),
      child: Center(
        child: Icon(
          LucideIcons.listMusic,
          size: iconSize,
          color: TacetColors.mutedForeground.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
