import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';
import 'now_playing_sheet.dart';

/// Compact mobile mini-player rendered above [MobileBottomNav].
class MobileMiniPlayer extends ConsumerWidget {
  const MobileMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tacetSessionProvider);
    final zone = session.activeZone;
    final track = zone?.currentTrack;
    final isPlaying = zone?.state == PlaybackState.playing;
    final notifier = ref.read(tacetSessionProvider.notifier);

    return Material(
      color: TacetColors.card,
      child: InkWell(
        onTap: () => showNowPlayingSheet(context),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: TacetColors.border)),
          ),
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
                      track?.title ?? 'Nothing Playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 1),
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
              IconButton(
                icon: const Icon(LucideIcons.speaker, size: 18),
                onPressed: () => showZonePickerSheet(context),
                tooltip: 'Zones',
              ),
              IconButton(
                icon: Icon(
                  isPlaying ? LucideIcons.pause : LucideIcons.play,
                  size: 20,
                  color: TacetColors.foreground,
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
    );
  }
}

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
    final session = ref.watch(tacetSessionProvider);
    final zone = session.activeZone;
    final track = zone?.currentTrack;
    final isPlaying = zone?.state == PlaybackState.playing;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final duration = (zone?.durationSec ?? track?.durationSec ?? 0).clamp(
      0.0,
      double.infinity,
    );
    final position = (zone?.positionSec ?? 0).clamp(
      0.0,
      duration > 0 ? duration : 1.0,
    );

    final width = MediaQuery.sizeOf(context).width;
    final showInlineVolumeSlider = width >= 980;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xE609090B),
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
                            formatDuration(position),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: TacetColors.subtleForeground,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: duration > 0 ? position : 0,
                              max: duration > 0 ? duration : 1,
                              onChanged: duration > 0
                                  ? (v) => notifier.seek(v)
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
                            value: zone.volume.toDouble().clamp(0, 100),
                            max: 100,
                            onChanged: (v) => notifier.setVolume(v.round()),
                          ),
                        ),
                    ],
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Queue',
                      icon: Icon(
                        LucideIcons.listMusic,
                        size: 18,
                        color: queueOpen
                            ? TacetColors.primary
                            : TacetColors.mutedForeground,
                      ),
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
