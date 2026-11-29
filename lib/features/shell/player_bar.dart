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
class DesktopPlayerBar extends ConsumerStatefulWidget {
  const DesktopPlayerBar({
    super.key,
    required this.queueOpen,
    required this.onToggleQueue,
  });

  final bool queueOpen;
  final VoidCallback onToggleQueue;

  @override
  ConsumerState<DesktopPlayerBar> createState() => _DesktopPlayerBarState();
}

class _DesktopPlayerBarState extends ConsumerState<DesktopPlayerBar> {
  double? _draggingVolume;

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(
      tacetSessionProvider.select((s) {
        final z = s.activeZone;
        final t = z?.currentTrack;
        return (
          hasZone: z != null,
          rendererName: z?.renderer.name,
          hasVolume: z?.renderer.hasVolume ?? false,
          muted: z?.muted ?? false,
          volume: z?.volume ?? 0,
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
                                if (snap.trackId != null)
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
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            LucideIcons.shuffle,
                            size: 16,
                            color: snap.shuffle
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
                          ),
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.setShuffle(!snap.shuffle),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            LucideIcons.skipBack,
                            size: 18,
                            color: TacetColors.foreground,
                          ),
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.transport(TransportAction.prev),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 34,
                          height: 34,
                          child: FilledButton(
                            onPressed: !snap.hasZone
                                ? null
                                : () => notifier.transport(
                                    (snap.isPlaying || snap.isBuffering)
                                        ? TransportAction.pause
                                        : TransportAction.play,
                                  ),
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: EdgeInsets.zero,
                            ),
                            child: snap.isBuffering
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black,
                                    ),
                                  )
                                : Icon(
                                    snap.isPlaying
                                        ? LucideIcons.pause
                                        : LucideIcons.play,
                                    size: 16,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            LucideIcons.skipForward,
                            size: 18,
                            color: TacetColors.foreground,
                          ),
                          onPressed: !snap.hasZone
                              ? null
                              : () => notifier.transport(TransportAction.next),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            snap.repeat == PlaybackRepeatMode.one
                                ? LucideIcons.repeat1
                                : LucideIcons.repeat,
                            size: 16,
                            color: snap.repeat != PlaybackRepeatMode.off
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
                          ),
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
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => showZonePickerSheet(context),
                        icon: const Icon(LucideIcons.speaker, size: 15),
                        label: Text(
                          snap.rendererName ?? 'Zones',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    if (snap.hasZone && snap.hasVolume) ...[
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          snap.muted
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          size: 16,
                        ),
                        onPressed: () => notifier.setMute(!snap.muted),
                      ),
                      if (showInlineVolumeSlider)
                        SizedBox(
                          width: 80,
                          child: Slider(
                            value: (_draggingVolume ?? snap.volume.toDouble())
                                .clamp(0, 100),
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _draggingVolume = v),
                            onChangeEnd: (v) {
                              setState(() => _draggingVolume = null);
                              notifier.setVolume(v.round());
                            },
                          ),
                        ),
                    ],
                    if (snap.trackId != null)
                      TacetRadioIconButton(
                        kind: RadioSeedKind.track,
                        seedId: snap.trackId!,
                        fallbackLabel: snap.title,
                        size: 16,
                        tooltip: 'Start Track Radio',
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Queue',
                      icon: Icon(
                        LucideIcons.listMusic,
                        size: 18,
                        color: widget.queueOpen
                            ? TacetColors.primary
                            : TacetColors.mutedForeground,
                      ),
                      onPressed: widget.onToggleQueue,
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
