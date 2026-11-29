import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/models.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/album_art.dart';
import '../../../shared/widgets/album_card.dart';
import '../../../shared/widgets/track_overflow_menu.dart';

/// Popular track row displayed on [ArtistDetailScreen].
class ArtistPopularTrackRow extends StatelessWidget {
  const ArtistPopularTrackRow({
    super.key,
    required this.track,
    required this.onPlay,
    this.onOpenAlbum,
  });

  final Track track;
  final VoidCallback onPlay;
  final VoidCallback? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 2),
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
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: TacetColors.foreground,
              ),
            ),
          ),
          if (track.explicit == true) ...[
            const SizedBox(width: 6),
            const ExplicitBadge(),
          ],
        ],
      ),
      subtitle: track.album.isNotEmpty
          ? GestureDetector(
              onTap: onOpenAlbum,
              child: Text(
                track.album,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatDuration(track.durationSec),
            style: TextStyle(
              fontFamily: TacetTheme.monoFontFamily,
              fontSize: 12,
              color: TacetColors.subtleForeground,
            ),
          ),
          TrackOverflowMenu(
            track: track,
            onPlay: onPlay,
            onOpenAlbum: onOpenAlbum,
          ),
        ],
      ),
      onTap: onPlay,
    );
  }
}

/// Compact horizontal library album row for the "In Your Library" section of
/// [ArtistDetailScreen].
class StackedLibraryAlbumRow extends StatelessWidget {
  const StackedLibraryAlbumRow({
    super.key,
    required this.album,
    required this.onOpen,
    required this.onPlay,
    required this.onQueue,
  });

  final Album album;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) {
    final qual = formatAudioQualityBadge(
      format: album.primaryFormat,
      bitDepth: album.maxBitDepth,
      sampleRate: album.maxSampleRate,
    );
    final metaParts = <String>[
      if (album.year != null) '${album.year}',
      '${album.trackCount} ${album.trackCount == 1 ? 'track' : 'tracks'}',
      ?qual,
      if ((album.versionCount ?? 0) > 1) '${album.versionCount} versions',
    ];

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          children: [
            AlbumArt(
              artworkUrl: album.artworkUrl,
              size: 58,
              borderRadius: TacetRadius.md,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: TacetColors.foreground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    metaParts.join(' · '),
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
            IconButton(
              icon: const Icon(LucideIcons.play, size: 17),
              tooltip: 'Play',
              onPressed: onPlay,
            ),
            IconButton(
              icon: const Icon(LucideIcons.listPlus, size: 17),
              tooltip: 'Add to Queue',
              onPressed: onQueue,
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-scrolling discography album grid embedded inside [ArtistDetailScreen].
class ArtistAlbumGrid extends StatelessWidget {
  const ArtistAlbumGrid({
    super.key,
    required this.albums,
    required this.crossAxisCount,
    required this.backLabel,
  });

  final List<Album> albums;
  final int crossAxisCount;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: albums.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 16,
        crossAxisSpacing: 14,
        childAspectRatio: 0.74,
      ),
      itemBuilder: (context, index) {
        final album = albums[index];
        return AlbumCard(
          album: album,
          onTap: () => context.push(albumDetailPath(album.id, from: backLabel)),
        );
      },
    );
  }
}
