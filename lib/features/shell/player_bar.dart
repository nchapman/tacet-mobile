import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/playback_clock.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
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
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Material(
            color: const Color(0xCC141418),
            child: InkWell(
              onTap: () => showNowPlayingSheet(context),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.11),
                  ),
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
                              iconSize: 18,
                              iconColor: snap.hasZone
                                  ? TacetColors.emerald
                                  : TacetColors.mutedForeground,
                              onPressed: () => showZonePickerSheet(context),
                            ),
                            const SizedBox(width: 2),
                            if (snap.isBuffering)
                              SizedBox(
                                width: 40,
                                height: 40,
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
                                semanticLabel: snap.isPlaying
                                    ? 'Pause'
                                    : 'Play',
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
      ),
    );
  }
}

/// Isolated 4Hz leaf widget so [MobileMiniPlayer] and its [BackdropFilter]
/// do not rebuild on every playback tick.
class _MiniPlayerProgressBar extends ConsumerWidget {
  const _MiniPlayerProgressBar({required this.duration});

  final double duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (duration <= 0) return const SizedBox.shrink();
    final livePos = ref.watch(playbackPositionProvider);
    final progress = (livePos / duration).clamp(0.0, 1.0);
    if (progress <= 0) return const SizedBox.shrink();
    return RepaintBoundary(child: TacetProgress(value: progress, height: 2));
  }
}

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
                    _DesktopPlaybackScrubber(
                      duration: snap.duration,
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

class _DesktopPlaybackScrubber extends ConsumerStatefulWidget {
  const _DesktopPlaybackScrubber({
    required this.duration,
    required this.onSeek,
  });

  final double duration;
  final Future<void> Function(double seconds) onSeek;

  @override
  ConsumerState<_DesktopPlaybackScrubber> createState() =>
      _DesktopPlaybackScrubberState();
}

class _DesktopPlaybackScrubberState
    extends ConsumerState<_DesktopPlaybackScrubber> {
  double? _draggingSeek;

  @override
  Widget build(BuildContext context) {
    final livePos = ref.watch(playbackPositionProvider);
    final duration = widget.duration;
    final effectivePos = (_draggingSeek ?? livePos).clamp(
      0.0,
      duration > 0 ? duration : 1.0,
    );

    return RepaintBoundary(
      child: SizedBox(
        height: 22,
        child: Row(
          children: [
            Text(
              formatDuration(effectivePos),
              style: const TextStyle(
                fontSize: 10.5,
                color: TacetColors.subtleForeground,
              ),
            ),
            Expanded(
              child: Slider(
                value: duration > 0 ? effectivePos : 0,
                max: duration > 0 ? duration : 1,
                onChanged: duration > 0
                    ? (v) => setState(() => _draggingSeek = v)
                    : null,
                onChangeEnd: duration > 0
                    ? (v) {
                        setState(() => _draggingSeek = null);
                        widget.onSeek(v);
                      }
                    : null,
              ),
            ),
            Text(
              formatDuration(duration),
              style: const TextStyle(
                fontSize: 10.5,
                color: TacetColors.subtleForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
