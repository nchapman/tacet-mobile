import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';
import 'album_art.dart';

class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, required this.onTap});

  final Album album;
  final VoidCallback onTap;

  bool get _isHiRes =>
      (album.maxBitDepth ?? 0) > 16 || (album.maxSampleRate ?? 0) > 48000;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AlbumArt(
                artworkUrl: album.artworkUrl,
                borderRadius: TacetRadius.md,
              ),
              if (_isHiRes)
                Positioned(
                  right: 7,
                  bottom: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xB809090B),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: TacetColors.amber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Text(
                      'HI-RES',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: TacetColors.amber,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            album.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: TacetColors.foreground,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            album.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: TacetColors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}
