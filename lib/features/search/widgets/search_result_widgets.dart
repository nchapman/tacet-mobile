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
import '../../../shared/widgets/album_art.dart';
import '../../../shared/widgets/track_overflow_menu.dart';

/// Track row displayed in Library and Qobuz search results.
class SearchTrackRow extends ConsumerWidget {
  const SearchTrackRow({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(tacetSessionProvider.notifier);
    void playTrack() => notifier.playSource(TracksQueueSource([track.id]));

    return TacetListRow(
      horizontalPadding: 6,
      verticalPadding: 8,
      leading: AlbumArt(
        artworkUrl: track.artworkUrl,
        size: 42,
        borderRadius: TacetRadius.sm,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Phones drop the duration for a calmer row, as mobile web does in
          // `11ad22a` (its track lists hide duration below `sm` too).
          if (TacetBreakpoints.isSmUp(context))
            Text(
              formatDuration(track.durationSec),
              style: const TextStyle(
                fontFamily: TacetTheme.monoFontFamily,
                fontSize: 12,
                color: TacetColors.subtleForeground,
              ),
            ),
          // Inline song-radio trigger, matching web's TrackResultRow
          // (`RadioIconButton kind="track"`), which also surfaces the action
          // instead of burying it in the overflow menu.
          const SizedBox(width: 6),
          TacetRadioIconButton(
            kind: RadioSeedKind.track,
            seedId: track.id,
            fallbackLabel: track.title,
            size: 18,
            tooltip: 'Start Song Radio from ${track.title}',
          ),
          const SizedBox(width: 2),
          TrackOverflowMenu(
            track: track,
            onPlay: playTrack,
            onOpenAlbum: (track.albumId ?? '').isNotEmpty
                ? () => context.push(
                    albumDetailPath(track.albumId!, from: 'Search'),
                  )
                : null,
            onOpenArtist: track.artist.isNotEmpty
                ? () => context.push(
                    artistDetailPath(track.artist, from: 'Search'),
                  )
                : null,
          ),
        ],
      ),
      onTap: playTrack,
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
          const SizedBox(height: 2),
          Text(
            '${track.artist} · ${track.album}',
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

/// Top Result hero card shown at the top of library search results.
class TopResultCard extends ConsumerWidget {
  const TopResultCard({super.key, required this.result});

  final TopSearchResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(tacetSessionProvider.notifier);

    if (result.type == 'artist' && result.artist != null) {
      final artist = result.artist!;
      return _SearchHeroCard(
        artworkUrl: artist.artworkUrl,
        isCircular: true,
        badge: 'ARTIST',
        title: artist.name,
        subtitle:
            '${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'} · ${artist.trackCount} tracks',
        onTap: () =>
            context.push(artistDetailPath(artist.name, from: 'Search')),
      );
    }
    if (result.type == 'track' && result.track != null) {
      final track = result.track!;
      return _SearchHeroCard(
        artworkUrl: track.artworkUrl,
        badge: 'SONG',
        title: track.title,
        subtitle: '${track.artist} · ${track.album}',
        onTap: () => notifier.playSource(TracksQueueSource([track.id])),
        onPlay: () => notifier.playSource(TracksQueueSource([track.id])),
        onQueue: () => notifier.addSource(
          TracksQueueSource([track.id]),
          position: QueuePosition.end,
        ),
      );
    }
    final album = result.album;
    if (album == null) return const SizedBox.shrink();
    return _SearchHeroCard(
      artworkUrl: album.artworkUrl,
      badge: 'ALBUM',
      title: album.title,
      subtitle: album.artist,
      onTap: () => context.push(albumDetailPath(album.id, from: 'Search')),
      onPlay: () => notifier.playSource(AlbumQueueSource(album.id)),
      onQueue: () => notifier.addSource(
        AlbumQueueSource(album.id),
        position: QueuePosition.end,
      ),
    );
  }
}

class _SearchHeroCard extends StatelessWidget {
  const _SearchHeroCard({
    required this.artworkUrl,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onPlay,
    this.onQueue,
    this.isCircular = false,
  });

  final String? artworkUrl;
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final VoidCallback? onQueue;
  final bool isCircular;

  @override
  Widget build(BuildContext context) {
    return TacetPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: TacetColors.primary.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(TacetRadius.lg),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          children: [
            AlbumArt(
              artworkUrl: artworkUrl,
              size: 72,
              borderRadius: isCircular ? 36 : TacetRadius.md,
              placeholderIcon: isCircular
                  ? LucideIcons.user
                  : LucideIcons.disc3,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: TacetColors.subtleForeground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: TacetColors.foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            if (onPlay != null)
              TacetIconButton.ghost(
                icon: LucideIcons.play,
                semanticLabel: 'Play',
                onPressed: onPlay,
              ),
            if (onQueue != null)
              TacetIconButton.ghost(
                icon: LucideIcons.listPlus,
                semanticLabel: 'Add to Queue',
                onPressed: onQueue,
              ),
          ],
        ),
      ),
    );
  }
}
