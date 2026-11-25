import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/playback_clock.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';
import 'now_playing_sheet.dart';

/// Floating frosted-glass mobile mini-player rendered above [MobileBottomNav],
/// matching web's `rounded-2xl` glass pill with a subtle progress bar.
class MobileMiniPlayer extends ConsumerWidget {
  const MobileMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tacetSessionProvider);
    final livePos = ref.watch(playbackPositionProvider);
    final zone = session.activeZone;
    final track = zone?.currentTrack;
    final isPlaying = zone?.state == PlaybackState.playing;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final duration = zone?.durationSec ?? track?.durationSec ?? 0;
    final progress = duration > 0 ? (livePos / duration).clamp(0.0, 1.0) : 0.0;
    final subtitle = track != null
        ? (zone != null
              ? '${track.artist} · ${zone.renderer.name}'
              : track.artist)
        : (zone?.renderer.name ?? 'No zone');

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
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
                    if (progress > 0)
                      SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(
                          value: progress,
                          backgroundColor: Colors.transparent,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            TacetColors.emerald,
                          ),
                        ),
                      ),
                    SizedBox(
                      height: 60,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            AlbumArt(
                              artworkUrl: track?.artworkUrl,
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
                                    track?.title ?? 'Not Playing',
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
                            IconButton(
                              icon: Icon(
                                LucideIcons.speaker,
                                size: 18,
                                color: zone != null
                                    ? TacetColors.emerald
                                    : TacetColors.mutedForeground,
                              ),
                              onPressed: () => showZonePickerSheet(context),
                              tooltip: 'Zones',
                            ),
                            IconButton(
                              icon: Icon(
                                isPlaying
                                    ? LucideIcons.pause
                                    : LucideIcons.play,
                                size: 20,
                                color: zone != null
                                    ? TacetColors.foreground
                                    : TacetColors.mutedForeground,
                              ),
                              onPressed: zone == null
                                  ? null
                                  : () => notifier.transport(
                                      isPlaying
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
  double? _draggingSeek;
  double? _draggingVolume;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(tacetSessionProvider);
    final livePos = ref.watch(playbackPositionProvider);
    final zone = session.activeZone;
    final track = zone?.currentTrack;
    final isPlaying = zone?.state == PlaybackState.playing;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final duration = (zone?.durationSec ?? track?.durationSec ?? 0).clamp(
      0.0,
      double.infinity,
    );
    final effectivePos = (_draggingSeek ?? livePos).clamp(
      0.0,
      duration > 0 ? duration : 1.0,
    );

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
                        artworkUrl: track?.artworkUrl,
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
                              track?.title ?? 'Nothing Playing',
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
                              track?.artist ?? zone?.renderer.name ?? 'No zone',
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
                            color: (zone?.shuffle ?? false)
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
                          ),
                          onPressed: zone == null
                              ? null
                              : () => notifier.setShuffle(!zone.shuffle),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            LucideIcons.skipBack,
                            size: 18,
                            color: TacetColors.foreground,
                          ),
                          onPressed: zone == null
                              ? null
                              : () => notifier.transport(TransportAction.prev),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 34,
                          height: 34,
                          child: FilledButton(
                            onPressed: zone == null
                                ? null
                                : () => notifier.transport(
                                    isPlaying
                                        ? TransportAction.pause
                                        : TransportAction.play,
                                  ),
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: EdgeInsets.zero,
                            ),
                            child: Icon(
                              isPlaying ? LucideIcons.pause : LucideIcons.play,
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
                          onPressed: zone == null
                              ? null
                              : () => notifier.transport(TransportAction.next),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            zone?.repeat == PlaybackRepeatMode.one
                                ? LucideIcons.repeat1
                                : LucideIcons.repeat,
                            size: 16,
                            color: zone?.repeat != PlaybackRepeatMode.off
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
                          ),
                          onPressed: zone == null
                              ? null
                              : () {
                                  final next = switch (zone.repeat) {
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
                    SizedBox(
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
                                      notifier.seek(v);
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
                          zone?.renderer.name ?? 'Zones',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    if (zone != null && zone.renderer.hasVolume) ...[
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          zone.muted
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          size: 16,
                        ),
                        onPressed: () => notifier.setMute(!zone.muted),
                      ),
                      if (showInlineVolumeSlider)
                        SizedBox(
                          width: 80,
                          child: Slider(
                            value: (_draggingVolume ?? zone.volume.toDouble())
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
