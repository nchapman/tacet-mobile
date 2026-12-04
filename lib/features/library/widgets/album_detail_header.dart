import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/models.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/tacet_session.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/add_to_playlist_dialog.dart';
import '../../../shared/widgets/album_art.dart';

/// Hero cover art, metadata, playback/library actions, editorial note, and
/// version selector for [AlbumDetailScreen].
class AlbumDetailHeader extends ConsumerWidget {
  const AlbumDetailHeader({
    super.key,
    required this.album,
    required this.trackIds,
    required this.tracks,
    required this.isWideHeader,
    required this.isRemote,
    required this.togglingLibrary,
    required this.savingPrimary,
    required this.backLabel,
    required this.onToggleRemoteLibrary,
    required this.onMakePrimary,
  });

  final Album album;
  final Set<String> trackIds;

  /// The album's tracks, for the hero's "Add to Playlist" action (web).
  final List<Track> tracks;
  final bool isWideHeader;
  final bool isRemote;
  final bool togglingLibrary;
  final bool savingPrimary;
  final String? backLabel;
  final VoidCallback onToggleRemoteLibrary;
  final VoidCallback onMakePrimary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(tacetSessionProvider.notifier);
    final totalMins = album.durationSec != null
        ? (album.durationSec! / 60).round()
        : null;
    final description = stripHtml(album.description);
    // Phones drop the record label from the hero to prevent an orphaned
    // leading-dot wrap (web `11ad22a`); the credits sheet still shows it.
    final showLabel =
        album.label != null &&
        album.label!.isNotEmpty &&
        TacetBreakpoints.isSmUp(context);

    // (text, font size): release facts first, then the subtler label/plays.
    final metaParts = <(String, double)>[
      if (album.year != null) ('${album.year}', 13.5),
      (
        '${album.trackCount} ${album.trackCount == 1 ? 'track' : 'tracks'}',
        13.5,
      ),
      if (totalMins != null && totalMins > 0) ('$totalMins min', 13.5),
      if (showLabel) (album.label!, 12.5),
      if (album.playCount != null && album.playCount! > 0)
        ('${album.playCount} ${album.playCount == 1 ? 'play' : 'plays'}', 12.5),
    ];
    final metadataColumn = Column(
      crossAxisAlignment: isWideHeader
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        // Web: `{album.genre || "Album"}` as the uppercase eyebrow.
        Text(
          (album.genre?.trim().isNotEmpty ?? false)
              ? album.genre!.toUpperCase()
              : 'Album',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.4,
            color: TacetColors.mutedForeground,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          album.title,
          textAlign: isWideHeader ? TextAlign.left : TextAlign.center,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: TacetColors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        // "Adele · 2008 · 12 tracks · 44 min · XL Recordings · 2 plays" (web
        // joins the same parts with " · "). Each separator trails its item,
        // so a wrapped line never starts with a bare "·".
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: isWideHeader ? WrapAlignment.start : WrapAlignment.center,
          children: [
            InkWell(
              onTap: () => context.push(
                artistDetailPath(album.artist, from: album.title),
              ),
              borderRadius: BorderRadius.circular(4),
              child: Text(
                metaParts.isEmpty ? album.artist : '${album.artist} ·',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
            ),
            for (var i = 0; i < metaParts.length; i++)
              Text(
                i < metaParts.length - 1
                    ? '${metaParts[i].$1} ·'
                    : metaParts[i].$1,
                style: TextStyle(
                  fontSize: metaParts[i].$2,
                  color: TacetColors.mutedForeground,
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: isWideHeader ? WrapAlignment.start : WrapAlignment.center,
          children: [
            Consumer(
              builder: (context, ref, _) {
                final albumPlay = ref.watch(
                  tacetSessionProvider.select((s) {
                    final id = s.activeZone?.currentTrack?.id;
                    final active = id != null && trackIds.contains(id);
                    return (
                      active: active,
                      playing:
                          active &&
                          s.activeZone?.state == PlaybackState.playing,
                    );
                  }),
                );
                return TacetButton.primary(
                  label: albumPlay.playing ? 'Pause' : 'Play',
                  leadingIcon: albumPlay.playing
                      ? LucideIcons.pause
                      : LucideIcons.play,
                  pill: true,
                  onPressed: () {
                    if (albumPlay.active) {
                      notifier.transport(
                        albumPlay.playing
                            ? TransportAction.pause
                            : TransportAction.play,
                      );
                    } else {
                      notifier.playSource(AlbumQueueSource(album.id));
                    }
                  },
                );
              },
            ),
            // Web (`ac2a87c`): Play is the only labelled pill; Play Next →
            // Add to Queue → Radio → Add to Playlist → Library are circles.
            TacetIconButton.subtle(
              icon: LucideIcons.skipForward,
              semanticLabel: 'Play ${album.title} next',
              onPressed: () => notifier.addSource(
                AlbumQueueSource(album.id),
                position: QueuePosition.next,
              ),
            ),
            TacetIconButton.subtle(
              icon: LucideIcons.listPlus,
              semanticLabel: 'Add ${album.title} to queue',
              onPressed: () => notifier.addSource(
                AlbumQueueSource(album.id),
                position: QueuePosition.end,
              ),
            ),
            TacetRadioButton.circle(
              kind: RadioSeedKind.album,
              seedId: album.id,
              fallbackLabel: album.title,
            ),
            if (tracks.isNotEmpty)
              TacetIconButton.subtle(
                icon: LucideIcons.listMusic,
                semanticLabel: 'Add ${album.title} to playlist',
                onPressed: () => showAddToPlaylistDialog(
                  context,
                  tracks: [
                    for (final t in tracks) PlaylistTrackInput.fromTrack(t),
                  ],
                  defaultName: album.title,
                ),
              ),
            if (isRemote && album.externalId != null)
              TacetIconButton.subtle(
                icon: album.inLibrary == true
                    ? LucideIcons.check
                    : LucideIcons.plus,
                semanticLabel: togglingLibrary
                    ? 'Syncing library status'
                    : album.inLibrary == true
                    ? 'Remove from Library'
                    : 'Add to Library',
                iconColor: album.inLibrary == true ? TacetColors.emerald : null,
                loading: togglingLibrary,
                style: album.inLibrary == true
                    ? IconButtonStyler()
                          .color(TacetColors.emerald.withValues(alpha: 0.12))
                          .border(
                            .color(
                              TacetColors.emerald.withValues(alpha: 0.35),
                            ).width(1),
                          )
                    : null,
                onPressed: onToggleRemoteLibrary,
              ),
          ],
        ),
        if (album.awards != null && album.awards!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: isWideHeader
                ? WrapAlignment.start
                : WrapAlignment.center,
            children: [
              for (final award in album.awards!.take(2))
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: TacetColors.sky.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: TacetColors.sky.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.award,
                        size: 12,
                        color: TacetColors.sky,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        award,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: TacetColors.sky,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWideHeader)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _HeroArtwork(artworkUrl: album.artworkUrl),
              const SizedBox(width: 24),
              Expanded(child: metadataColumn),
            ],
          )
        else
          Column(
            children: [
              _HeroArtwork(artworkUrl: album.artworkUrl),
              const SizedBox(height: 18),
              metadataColumn,
            ],
          ),
        if (description != null) ...[
          const SizedBox(height: 20),
          EditorialNote(
            text: description,
            title: album.title,
            subtitle: album.artist,
          ),
        ],
        if (album.versions != null && album.versions!.length > 1) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Versions (${album.versions!.length})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.mutedForeground,
                ),
              ),
              const Spacer(),
              if (album.versions!.any((v) => v.id == album.id && !v.isPrimary))
                TacetButton.ghost(
                  label: savingPrimary ? 'Saving…' : 'Make Primary',
                  compact: true,
                  onPressed: savingPrimary ? null : onMakePrimary,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in album.versions!)
                TacetChip(
                  label:
                      '${v.provider == 'qobuz' ? 'Qobuz' : 'Local'}'
                      '${v.primaryFormat != null ? ' · ${v.primaryFormat!.toUpperCase()}' : ''}'
                      ' · ${v.trackCount}t'
                      '${v.isPrimary ? ' · Primary' : ''}',
                  selected: v.id == album.id,
                  onTap: v.id == album.id
                      ? null
                      : () => context.pushReplacement(
                          albumDetailPath(v.id, from: backLabel),
                        ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        const Divider(height: 1),
      ],
    );
  }
}

class _HeroArtwork extends StatelessWidget {
  const _HeroArtwork({required this.artworkUrl});

  final String? artworkUrl;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TacetRadius.xl),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73000000),
            blurRadius: 32,
            offset: Offset(0, 16),
          ),
        ],
      ),
      // Reuse the ?w=400 bucket already cached from Home / Albums cards so
      // opening an album renders the hero cover immediately on frame 0 without
      // a 1000px network fetch or GPU decode stall mid-transition.
      child: AlbumArt(
        artworkUrl: artworkUrl,
        size: 208,
        borderRadius: TacetRadius.xl,
        highRes: false,
      ),
    );
  }
}
