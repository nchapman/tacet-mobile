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
import '../../../shared/widgets/album_art.dart';

/// Hero cover art, metadata, playback/library actions, editorial note, and
/// version selector for [AlbumDetailScreen].
class AlbumDetailHeader extends ConsumerWidget {
  const AlbumDetailHeader({
    super.key,
    required this.album,
    required this.trackIds,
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

    final metadataColumn = Column(
      crossAxisAlignment: isWideHeader
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (album.genre != null && album.genre!.trim().isNotEmpty) ...[
          Text(
            album.genre!.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
              color: TacetColors.mutedForeground,
            ),
          ),
          const SizedBox(height: 6),
        ],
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
                album.artist,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
            ),
            if (album.year != null)
              Text(
                '· ${album.year}',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
            Text(
              '· ${album.trackCount} ${album.trackCount == 1 ? 'track' : 'tracks'}',
              style: const TextStyle(
                fontSize: 13.5,
                color: TacetColors.mutedForeground,
              ),
            ),
            if (totalMins != null && totalMins > 0)
              Text(
                '· $totalMins min',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
          ],
        ),
        if (showLabel || (album.playCount != null && album.playCount! > 0)) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            alignment: isWideHeader
                ? WrapAlignment.start
                : WrapAlignment.center,
            children: [
              if (showLabel)
                Text(
                  '· ${album.label}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              if (album.playCount != null && album.playCount! > 0)
                Text(
                  '· ${album.playCount} ${album.playCount == 1 ? 'play' : 'plays'}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
            ],
          ),
        ],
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
            TacetButton.secondary(
              label: 'Play Next',
              leadingIcon: LucideIcons.listStart,
              pill: true,
              onPressed: () => notifier.addSource(
                AlbumQueueSource(album.id),
                position: QueuePosition.next,
              ),
            ),
            TacetButton.secondary(
              label: 'Queue',
              leadingIcon: LucideIcons.listPlus,
              pill: true,
              onPressed: () => notifier.addSource(
                AlbumQueueSource(album.id),
                position: QueuePosition.end,
              ),
            ),
            TacetRadioButton(
              kind: RadioSeedKind.album,
              seedId: album.id,
              fallbackLabel: album.title,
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
        if (isRemote && album.externalId != null) ...[
          const SizedBox(height: 12),
          _GlassPillButton(
            icon: album.inLibrary == true
                ? LucideIcons.check
                : LucideIcons.plus,
            label: album.inLibrary == true ? 'In Library' : 'Add to Library',
            tintColor: album.inLibrary == true ? TacetColors.emerald : null,
            onTap: togglingLibrary ? null : onToggleRemoteLibrary,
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

class _GlassPillButton extends StatelessWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tintColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final tint = tintColor;
    return TacetButton.secondary(
      label: label,
      leadingIcon: icon,
      pill: true,
      onPressed: onTap,
      style: tint == null
          ? null
          : ButtonStyler()
                .color(tint.withValues(alpha: 0.12))
                .border(.color(tint.withValues(alpha: 0.35)).width(1))
                .labelColor(tint)
                .iconColor(tint),
    );
  }
}
