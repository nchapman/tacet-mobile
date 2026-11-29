import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/playback_clock.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import 'now_playing_sheet.dart';

/// Floating frosted-glass mobile mini-player rendered above [MobileBottomNav],
/// matching web's `rounded-2xl` glass pill with a subtle progress bar.
class MobileMiniPlayer extends ConsumerWidget {
  const MobileMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      tacetSessionProvider.select((s) {
        final zone = s.activeZone;
        final track = zone?.currentTrack;
        if (track == null) return null;
        return (
          hasZone: zone != null,
          rendererName: zone?.renderer.name,
          isPlaying: zone?.state == PlaybackState.playing,
          isBuffering: zone?.state == PlaybackState.buffering,
          title: track.title,
          artist: track.artist,
          artworkUrl: track.artworkUrl,
          duration: zone?.durationSec ?? track.durationSec,
        );
      }),
    );
    if (snap == null) return const SizedBox.shrink();

    final notifier = ref.read(tacetSessionProvider.notifier);
    final subtitle = snap.rendererName != null
        ? '${snap.artist} · ${snap.rendererName}'
        : snap.artist;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 3),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: const Color(0xEB141418),
          child: InkWell(
            onTap: () => showNowPlayingSheet(context),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniPlayerProgressBar(duration: snap.duration),
                  SizedBox(
                    height: 60,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          AlbumArt(
                            artworkUrl: snap.artworkUrl,
                            size: 42,
                            borderRadius: TacetRadius.sm,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  snap.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: TacetColors.foreground,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  subtitle,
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
                          TacetIconButton.ghost(
                            icon: LucideIcons.speaker,
                            semanticLabel: 'Zones',
                            size: 44,
                            iconSize: 18,
                            iconColor: snap.hasZone
                                ? TacetColors.emerald
                                : TacetColors.mutedForeground,
                            onPressed: () => showZonePickerSheet(context),
                          ),
                          const SizedBox(width: 2),
                          if (snap.isBuffering)
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton(
                                tooltip: 'Buffering — tap to pause',
                                onPressed: !snap.hasZone
                                    ? null
                                    : () => notifier.transport(
                                        TransportAction.pause,
                                      ),
                                icon: const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: TacetColors.foreground,
                                  ),
                                ),
                              ),
                            )
                          else
                            TacetIconButton.ghost(
                              icon: snap.isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              semanticLabel: snap.isPlaying ? 'Pause' : 'Play',
                              size: 44,
                              iconSize: 20,
                              iconColor: snap.hasZone
                                  ? TacetColors.foreground
                                  : TacetColors.mutedForeground,
                              onPressed: !snap.hasZone
                                  ? null
                                  : () => notifier.transport(
                                      snap.isPlaying
                                          ? TransportAction.pause
                                          : TransportAction.play,
                                    ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Isolated 4Hz leaf widget so [MobileMiniPlayer] does not rebuild on every
/// playback tick; uses a lightweight [FractionallySizedBox] instead of a
/// LayoutBuilder-backed Remix progress bar.
class _MiniPlayerProgressBar extends ConsumerWidget {
  const _MiniPlayerProgressBar({required this.duration});

  final double duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (duration <= 0) return const SizedBox.shrink();
    final livePos = ref.watch(playbackPositionProvider);
    final progress = (livePos / duration).clamp(0.0, 1.0);
    if (progress <= 0) return const SizedBox.shrink();
    return RepaintBoundary(
      child: SizedBox(
        height: 2,
        width: double.infinity,
        child: ColoredBox(
          color: TacetColors.border,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress,
              heightFactor: 1,
              child: const ColoredBox(color: TacetColors.primary),
            ),
          ),
        ),
      ),
    );
  }
}
