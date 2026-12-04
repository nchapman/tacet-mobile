import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/router/app_router.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import 'queue_panel.dart';
import 'widgets/playback_scrubber.dart';
import 'zone_picker_sheet.dart';

export 'zone_picker_sheet.dart';

Future<void> showNowPlayingSheet(BuildContext context) {
  final outerMediaQuery = MediaQuery.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: false,
    enableDrag: true,
    backgroundColor: TacetColors.background,
    builder: (_) => MediaQuery(
      data: outerMediaQuery,
      child: const ChromeTextScaling(child: NowPlayingSheet()),
    ),
  );
}

class NowPlayingSheet extends ConsumerWidget {
  const NowPlayingSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      tacetSessionProvider.select((s) {
        final zone = s.activeZone;
        final track = zone?.currentTrack;
        return (
          hasZone: zone != null,
          rendererName: zone?.renderer.name,
          isPlaying: zone?.state == PlaybackState.playing,
          isBuffering: zone?.state == PlaybackState.buffering,
          shuffle: zone?.shuffle ?? false,
          repeat: zone?.repeat ?? PlaybackRepeatMode.off,
          duration: (zone?.durationSec ?? track?.durationSec ?? 0).clamp(
            0.0,
            double.infinity,
          ),
          trackId: track?.id,
          title: track?.title,
          artist: track?.artist,
          album: track?.album,
          albumId: track?.albumId,
          artworkUrl: track?.artworkUrl,
        );
      }),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);

    final duration = snap.duration;
    final isPlaying = snap.isPlaying;
    final isBuffering = snap.isBuffering;

    // showModalBottomSheet(useSafeArea: false) calls
    // MediaQuery.removePadding(removeTop: true), which zeros both padding.top
    // and viewPadding.top. Combine MediaQuery.viewPaddingOf with the hardware
    // FlutterView.viewPadding so the header always clears the status bar /
    // Dynamic Island and bottom controls clear the home indicator.
    final view = View.of(context);
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    final mqViewPadding = MediaQuery.viewPaddingOf(context);
    final topInset = math.max(mqViewPadding.top, view.viewPadding.top / dpr);
    final bottomInset = math.max(
      mqViewPadding.bottom,
      view.viewPadding.bottom / dpr,
    );

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AmbientBackdrop(
            artworkUrl: snap.artworkUrl,
            intensity: AmbientIntensity.full,
          ),
          Padding(
            padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final artSize = math.min(
                  constraints.maxWidth - 48,
                  (constraints.maxHeight * 0.30).clamp(152.0, 248.0),
                );
                final isCompactHeight = constraints.maxHeight < 580;

                final content = Padding(
                  padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0x40FFFFFF),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          TacetIconButton.ghost(
                            icon: LucideIcons.chevronDown,
                            semanticLabel: 'Close Now Playing',
                            size: 40,
                            iconSize: 22,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => showZonePickerSheet(context),
                              child: Column(
                                children: [
                                  const Text(
                                    'PLAYING ON',
                                    style: TextStyle(
                                      fontSize: 10,
                                      letterSpacing: 1.1,
                                      fontWeight: FontWeight.w600,
                                      color: TacetColors.subtleForeground,
                                    ),
                                  ),
                                  Text(
                                    snap.rendererName ?? 'No Zone Selected',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: TacetColors.foreground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          TacetIconButton.ghost(
                            icon: LucideIcons.listOrdered,
                            semanticLabel: 'Queue',
                            size: 40,
                            iconSize: 20,
                            onPressed: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: TacetColors.popover,
                                builder: (ctx) => SizedBox(
                                  height: MediaQuery.sizeOf(ctx).height * 0.72,
                                  child: QueuePanel(
                                    onClose: () => Navigator.of(ctx).pop(),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      if (isCompactHeight)
                        const SizedBox(height: 14)
                      else
                        const Spacer(flex: 2),
                      Center(
                        child: SizedBox(
                          width: artSize,
                          height: artSize,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                TacetRadius.xl,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x73000000),
                                  blurRadius: 32,
                                  offset: Offset(0, 14),
                                ),
                              ],
                            ),
                            child: AlbumArt(
                              artworkUrl: snap.artworkUrl,
                              size: artSize,
                              borderRadius: TacetRadius.xl,
                              highRes: true,
                            ),
                          ),
                        ),
                      ),
                      if (isCompactHeight)
                        const SizedBox(height: 16)
                      else
                        const Spacer(flex: 2),
                      Text(
                        snap.title ?? 'Nothing Playing',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                          color: TacetColors.foreground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (snap.trackId?.isNotEmpty ?? false)
                        Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                final router = GoRouter.of(context);
                                Navigator.of(context).pop();
                                router.push(
                                  artistDetailPath(
                                    snap.artist!,
                                    from: 'Now Playing',
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Text(
                                  snap.artist!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                              ),
                            ),
                            if (snap.album != null &&
                                snap.album!.isNotEmpty) ...[
                              const Text(
                                '·',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: TacetColors.subtleForeground,
                                ),
                              ),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: snap.albumId != null
                                    ? () {
                                        final router = GoRouter.of(context);
                                        Navigator.of(context).pop();
                                        router.push(
                                          albumDetailPath(
                                            snap.albumId!,
                                            from: 'Now Playing',
                                          ),
                                        );
                                      }
                                    : null,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    snap.album!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        const Text(
                          'Select an album or track to start listening',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: TacetColors.mutedForeground,
                          ),
                        ),
                      if (snap.trackId?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const _NowPlayingSignalPath(),
                            const Spacer(),
                            TacetRadioIconButton(
                              kind: RadioSeedKind.track,
                              seedId: snap.trackId!,
                              fallbackLabel: snap.title,
                              size: 18,
                              tooltip: 'Start Song Radio',
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      PlaybackScrubber(
                        duration: duration,
                        onSeek: notifier.seek,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          TacetIconButton.ghost(
                            icon: LucideIcons.shuffle,
                            semanticLabel: 'Shuffle',
                            size: 42,
                            iconSize: 20,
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
                            size: 44,
                            iconSize: 26,
                            onPressed: !snap.hasZone
                                ? null
                                : () =>
                                      notifier.transport(TransportAction.prev),
                          ),
                          if (isBuffering)
                            SizedBox(
                              width: 58,
                              height: 58,
                              child: FilledButton(
                                onPressed: !snap.hasZone
                                    ? null
                                    : () => notifier.transport(
                                        TransportAction.pause,
                                      ),
                                style: FilledButton.styleFrom(
                                  shape: const CircleBorder(),
                                  backgroundColor: TacetColors.primary,
                                  foregroundColor: Colors.black,
                                  padding: EdgeInsets.zero,
                                ),
                                child: const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            )
                          else
                            TacetIconButton.primary(
                              icon: isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              semanticLabel: isPlaying ? 'Pause' : 'Play',
                              size: 58,
                              iconSize: 25,
                              onPressed: !snap.hasZone
                                  ? null
                                  : () => notifier.transport(
                                      isPlaying
                                          ? TransportAction.pause
                                          : TransportAction.play,
                                    ),
                            ),
                          TacetIconButton.ghost(
                            icon: LucideIcons.skipForward,
                            semanticLabel: 'Next track',
                            size: 44,
                            iconSize: 26,
                            onPressed: !snap.hasZone
                                ? null
                                : () =>
                                      notifier.transport(TransportAction.next),
                          ),
                          TacetIconButton.ghost(
                            icon: snap.repeat == PlaybackRepeatMode.one
                                ? LucideIcons.repeat1
                                : LucideIcons.repeat,
                            semanticLabel: 'Repeat mode',
                            size: 42,
                            iconSize: 20,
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
                      const _NowPlayingVolumeRow(),
                      const SizedBox(height: 10),
                      TacetButton.outline(
                        label: snap.rendererName ?? 'Select Output Zone',
                        leadingIcon: LucideIcons.speaker,
                        pill: true,
                        onPressed: () => showZonePickerSheet(context),
                      ),
                      if (!isCompactHeight) const Spacer(),
                    ],
                  ),
                );

                if (isCompactHeight) {
                  return SingleChildScrollView(child: content);
                }
                return content;
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingSignalPath extends ConsumerWidget {
  const _NowPlayingSignalPath();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamMode = ref.watch(
      tacetSessionProvider.select((s) {
        final z = s.activeZone;
        final t = z?.currentTrack;
        return (
          trackId: t?.id,
          ext: t?.ext,
          bitDepth: t?.bitDepth,
          sampleRate: t?.sampleRate,
          activeQuality: z?.activeQuality,
          audioQuality: z?.audioQuality,
          streamMode: s.settings?.streamMode,
        );
      }),
    );
    final zone = ref.read(tacetSessionProvider).activeZone;
    final track = zone?.currentTrack;
    if (track == null) return const SizedBox.shrink();
    return SignalPathTrigger(
      track: track,
      zone: zone,
      streamMode: streamMode.streamMode,
    );
  }
}

class _NowPlayingVolumeRow extends ConsumerStatefulWidget {
  const _NowPlayingVolumeRow();

  @override
  ConsumerState<_NowPlayingVolumeRow> createState() =>
      _NowPlayingVolumeRowState();
}

class _NowPlayingVolumeRowState extends ConsumerState<_NowPlayingVolumeRow> {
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
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          TacetIconButton.ghost(
            icon: vol.muted ? LucideIcons.volumeX : LucideIcons.volume2,
            semanticLabel: vol.muted ? 'Unmute' : 'Mute',
            size: 42,
            iconSize: 18,
            onPressed: () => notifier.setMute(!vol.muted),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TacetSlider(
              value: (_draggingVolume ?? vol.volume.toDouble()).clamp(0, 100),
              max: 100,
              semanticLabel: 'Volume',
              onChanged: (v) => setState(() => _draggingVolume = v),
              onChangeEnd: (v) {
                setState(() => _draggingVolume = null);
                notifier.setVolume(v.round());
              },
            ),
          ),
        ],
      ),
    );
  }
}
