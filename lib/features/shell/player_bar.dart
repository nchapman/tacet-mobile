import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import 'now_playing_sheet.dart';
import 'widgets/playback_scrubber.dart';

export 'mobile_mini_player.dart';

/// Full-width tablet/desktop bottom player bar mirroring `web/src/components/PlayerBar.tsx`.
class DesktopPlayerBar extends ConsumerWidget {
  const DesktopPlayerBar({
    super.key,
    required this.queueOpen,
    required this.onToggleQueue,
  });

  final bool queueOpen;
  final VoidCallback onToggleQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      tacetSessionProvider.select((s) {
        final z = s.activeZone;
        final t = z?.currentTrack;
        return (
          hasZone: z != null,
          rendererName: z?.renderer.name,
          shuffle: z?.shuffle ?? false,
          repeat: z?.repeat ?? PlaybackRepeatMode.off,
          isPlaying: z?.state == PlaybackState.playing,
          isBuffering: z?.state == PlaybackState.buffering,
          artworkUrl: t?.artworkUrl,
          trackId: t?.id,
          activeQuality: z?.activeQuality,
          audioQuality: z?.audioQuality,
          streamMode: s.settings?.streamMode,
          title: t?.title,
          artist: t?.artist,
          duration: (z?.durationSec ?? t?.durationSec ?? 0).clamp(
            0.0,
            double.infinity,
          ),
        );
      }),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);

    final width = MediaQuery.sizeOf(context).width;
    final showInlineVolumeSlider = width >= 980;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xD909090B),
        border: Border(top: BorderSide(color: TacetColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Container(
          height: 82,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              // Left: current track info
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: () => showNowPlayingSheet(context),
                  borderRadius: BorderRadius.circular(TacetRadius.md),
                  child: Row(
                    children: [
                      AlbumArt(
                        artworkUrl: snap.artworkUrl,
                        size: 48,
                        borderRadius: TacetRadius.sm,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              snap.title ?? 'Nothing Playing',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: TacetColors.foreground,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                if (snap.trackId?.isNotEmpty ?? false)
                                  Consumer(
                                    builder: (context, ref, _) {
                                      // Subscribe to track/zone audio fields so
                                      // SignalPathTrigger stays fresh without
                                      // rebuilding DesktopPlayerBar on ticks.
                                      ref.watch(
                                        tacetSessionProvider.select(
                                          (s) => (
                                            s.activeZone?.zoneId,
                                            s.activeZone?.renderer.name,
                                            s.activeZone?.renderer.kind,
                                            s.activeZone?.audioQuality,
                                            s.activeZone?.activeQuality,
                                            s.activeZone?.currentTrack?.id,
                                            s.activeZone?.currentTrack?.mime,
                                            s.activeZone?.currentTrack?.ext,
                                            s
                                                .activeZone
                                                ?.currentTrack
                                                ?.sampleRate,
                                            s
                                                .activeZone
                                                ?.currentTrack
                                                ?.bitDepth,
                                            s.activeZone?.currentTrack?.source,
                                          ),
                                        ),
                                      );
                                      final activeZone = ref
                                          .read(tacetSessionProvider)
                                          .activeZone;
                                      final currentTrack =
                                          activeZone?.currentTrack;
                                      if (currentTrack == null) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          right: 4,
                                        ),
                                        child: SignalPathTrigger(
                                          track: currentTrack,
                                          zone: activeZone,
                                          streamMode: snap.streamMode,
                                          compact: true,
                                        ),
                                      );
                                    },
                                  ),
                                Expanded(
                                  child: Text(
                                    snap.artist ??
                                        snap.rendererName ??
                                        'No zone',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Center: transport & seek bar
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TacetIconButton.ghost(
                          icon: LucideIcons.shuffle,
                          semanticLabel: 'Shuffle',
                          size: 32,
                          iconSize: 16,
                          iconColor: snap.shuffle
                              ? TacetColors.primary
                              : TacetColors.mutedForeground,
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.setShuffle(!snap.shuffle),
                        ),
                        TacetIconButton.ghost(
                          icon: LucideIcons.skipBack,
                          semanticLabel: 'Previous track',
                          size: 32,
                          iconSize: 18,
                          iconColor: TacetColors.foreground,
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.transport(TransportAction.prev),
                        ),
                        const SizedBox(width: 6),
                        if (snap.isBuffering)
                          GestureDetector(
                            onTap: !snap.hasZone
                                ? null
                                : () =>
                                      notifier.transport(TransportAction.pause),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: TacetColors.primary,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          )
                        else
                          TacetIconButton.primary(
                            icon: snap.isPlaying
                                ? LucideIcons.pause
                                : LucideIcons.play,
                            semanticLabel: snap.isPlaying ? 'Pause' : 'Play',
                            size: 34,
                            iconSize: 16,
                            onPressed: !snap.hasZone
                                ? null
                                : () => notifier.transport(
                                    snap.isPlaying
                                        ? TransportAction.pause
                                        : TransportAction.play,
                                  ),
                          ),
                        const SizedBox(width: 6),
                        TacetIconButton.ghost(
                          icon: LucideIcons.skipForward,
                          semanticLabel: 'Next track',
                          size: 32,
                          iconSize: 18,
                          iconColor: TacetColors.foreground,
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.transport(TransportAction.next),
                        ),
                        TacetIconButton.ghost(
                          icon: snap.repeat == PlaybackRepeatMode.one
                              ? LucideIcons.repeat1
                              : LucideIcons.repeat,
                          semanticLabel: 'Repeat',
                          size: 32,
                          iconSize: 16,
                          iconColor: snap.repeat != PlaybackRepeatMode.off
                              ? TacetColors.primary
                              : TacetColors.mutedForeground,
                          onPressed: !snap.hasZone
                              ? null
                              : () {
                                  final next = switch (snap.repeat) {
                                    PlaybackRepeatMode.off =>
                                      PlaybackRepeatMode.all,
                                    PlaybackRepeatMode.all =>
                                      PlaybackRepeatMode.one,
                                    PlaybackRepeatMode.one =>
                                      PlaybackRepeatMode.off,
                                  };
                                  notifier.setRepeat(next);
                                },
                        ),
                      ],
                    ),
                    PlaybackScrubber(
                      duration: snap.duration,
                      compact: true,
                      onSeek: notifier.seek,
                    ),
                  ],
                ),
              ),

              // Right: zone picker, volume, queue drawer toggle
              Expanded(
                flex: 3,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: TacetButton.ghost(
                        leadingIcon: LucideIcons.speaker,
                        label: snap.rendererName ?? 'Zones',
                        compact: true,
                        onPressed: () => showZonePickerSheet(context),
                      ),
                    ),
                    _DesktopVolumeControl(
                      showInlineSlider: showInlineVolumeSlider,
                    ),
                    if (snap.trackId?.isNotEmpty ?? false)
                      TacetRadioIconButton(
                        kind: RadioSeedKind.track,
                        seedId: snap.trackId!,
                        fallbackLabel: snap.title,
                        size: 16,
                        tooltip: 'Start Song Radio',
                      ),
                    TacetIconButton.ghost(
                      icon: LucideIcons.listOrdered,
                      semanticLabel: 'Queue',
                      size: 32,
                      iconSize: 18,
                      iconColor: queueOpen
                          ? TacetColors.primary
                          : TacetColors.mutedForeground,
                      onPressed: onToggleQueue,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopVolumeControl extends ConsumerStatefulWidget {
  const _DesktopVolumeControl({required this.showInlineSlider});

  final bool showInlineSlider;

  @override
  ConsumerState<_DesktopVolumeControl> createState() =>
      _DesktopVolumeControlState();
}

class _DesktopVolumeControlState extends ConsumerState<_DesktopVolumeControl> {
  double? _draggingVolume;

  @override
  Widget build(BuildContext context) {
    final vol = ref.watch(
      tacetSessionProvider.select((s) {
        final z = s.activeZone;
        return (
          hasVolume: z != null && z.renderer.hasVolume,
          muted: z?.muted ?? false,
          volume: z?.volume ?? 0,
        );
      }),
    );
    if (!vol.hasVolume) return const SizedBox.shrink();

    final notifier = ref.read(tacetSessionProvider.notifier);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TacetIconButton.ghost(
          icon: vol.muted ? LucideIcons.volumeX : LucideIcons.volume2,
          semanticLabel: vol.muted ? 'Unmute' : 'Mute',
          size: 32,
          iconSize: 16,
          onPressed: () => notifier.setMute(!vol.muted),
        ),
        if (widget.showInlineSlider)
          SizedBox(
            width: 80,
            child: TacetSlider(
              value: (_draggingVolume ?? vol.volume.toDouble()).clamp(0, 100),
              max: 100,
              compact: true,
              semanticLabel: 'Volume',
              onChanged: (v) => setState(() => _draggingVolume = v),
              onChangeEnd: (v) {
                setState(() => _draggingVolume = null);
                notifier.setVolume(v.round());
              },
            ),
          ),
      ],
    );
  }
}
