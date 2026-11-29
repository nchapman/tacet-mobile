import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/player/local_player_controller.dart';
import '../../core/router/app_router.dart';
import '../../core/state/playback_clock.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import 'queue_panel.dart';

Future<void> showNowPlayingSheet(BuildContext context) {
  final outerMediaQuery = MediaQuery.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: false,
    enableDrag: true,
    backgroundColor: TacetColors.background,
    builder: (_) =>
        MediaQuery(data: outerMediaQuery, child: const NowPlayingSheet()),
  );
}

Future<void> showZonePickerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: TacetColors.popover,
    builder: (_) => const _ZonePickerSheet(),
  );
}

class NowPlayingSheet extends ConsumerStatefulWidget {
  const NowPlayingSheet({super.key});

  @override
  ConsumerState<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends ConsumerState<NowPlayingSheet> {
  double? _draggingVolume;

  @override
  Widget build(BuildContext context) {
    final zone = ref.watch(tacetSessionProvider.select((s) => s.activeZone));
    final track = zone?.currentTrack;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final duration = (zone?.durationSec ?? track?.durationSec ?? 0).clamp(
      0.0,
      double.infinity,
    );
    final isPlaying = zone?.state == PlaybackState.playing;
    final isBuffering = zone?.state == PlaybackState.buffering;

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
            artworkUrl: track?.artworkUrl,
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
                          IconButton(
                            icon: const Icon(LucideIcons.chevronDown, size: 22),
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
                                    zone?.renderer.name ?? 'No Zone Selected',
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
                          IconButton(
                            icon: const Icon(LucideIcons.listMusic, size: 20),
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
                              artworkUrl: track?.artworkUrl,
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
                        track?.title ?? 'Nothing Playing',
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
                      if (track != null)
                        Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () {
                                final router = GoRouter.of(context);
                                Navigator.of(context).pop();
                                router.push(
                                  artistDetailPath(
                                    track.artist,
                                    from: 'Now Playing',
                                  ),
                                );
                              },
                              child: Text(
                                track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: TacetColors.mutedForeground,
                                ),
                              ),
                            ),
                            if (track.album.isNotEmpty) ...[
                              const Text(
                                '·',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: TacetColors.subtleForeground,
                                ),
                              ),
                              GestureDetector(
                                onTap: track.albumId != null
                                    ? () {
                                        final router = GoRouter.of(context);
                                        Navigator.of(context).pop();
                                        router.push(
                                          albumDetailPath(
                                            track.albumId!,
                                            from: 'Now Playing',
                                          ),
                                        );
                                      }
                                    : null,
                                child: Text(
                                  track.album,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: TacetColors.mutedForeground,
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
                      if (track != null) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            SignalPathTrigger(
                              track: track,
                              zone: zone,
                              streamMode: ref.watch(
                                tacetSessionProvider.select(
                                  (s) => s.settings?.streamMode,
                                ),
                              ),
                            ),
                            const Spacer(),
                            TacetRadioIconButton(
                              kind: RadioSeedKind.track,
                              seedId: track.id,
                              fallbackLabel: track.title,
                              size: 18,
                              tooltip: 'Start Track Radio',
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      _NowPlayingScrubber(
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
                            iconSize: 20,
                            iconColor: (zone?.shuffle ?? false)
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
                            onPressed: zone == null
                                ? null
                                : () => notifier.setShuffle(!zone.shuffle),
                          ),
                          TacetIconButton.ghost(
                            icon: LucideIcons.skipBack,
                            semanticLabel: 'Previous track',
                            size: 44,
                            iconSize: 26,
                            onPressed: zone == null
                                ? null
                                : () =>
                                      notifier.transport(TransportAction.prev),
                          ),
                          if (isBuffering)
                            SizedBox(
                              width: 58,
                              height: 58,
                              child: FilledButton(
                                onPressed: zone == null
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
                              onPressed: zone == null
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
                            onPressed: zone == null
                                ? null
                                : () =>
                                      notifier.transport(TransportAction.next),
                          ),
                          TacetIconButton.ghost(
                            icon: zone?.repeat == PlaybackRepeatMode.one
                                ? LucideIcons.repeat1
                                : LucideIcons.repeat,
                            semanticLabel: 'Repeat mode',
                            iconSize: 20,
                            iconColor: zone?.repeat != PlaybackRepeatMode.off
                                ? TacetColors.primary
                                : TacetColors.mutedForeground,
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
                      if (zone != null && zone.renderer.hasVolume) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            TacetIconButton.ghost(
                              icon: zone.muted
                                  ? LucideIcons.volumeX
                                  : LucideIcons.volume2,
                              semanticLabel: zone.muted ? 'Unmute' : 'Mute',
                              iconSize: 18,
                              onPressed: () => notifier.setMute(!zone.muted),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TacetSlider(
                                value:
                                    (_draggingVolume ?? zone.volume.toDouble())
                                        .clamp(0, 100),
                                max: 100,
                                compact: true,
                                semanticLabel: 'Volume',
                                onChanged: (v) =>
                                    setState(() => _draggingVolume = v),
                                onChangeEnd: (v) {
                                  setState(() => _draggingVolume = null);
                                  notifier.setVolume(v.round());
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      TacetButton.outline(
                        label: zone?.renderer.name ?? 'Select Output Zone',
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

class _ZonePickerSheet extends ConsumerStatefulWidget {
  const _ZonePickerSheet();

  @override
  ConsumerState<_ZonePickerSheet> createState() => _ZonePickerSheetState();
}

class _ZonePickerSheetState extends ConsumerState<_ZonePickerSheet> {
  String? _editingQualityZoneId;

  String _qualityShortLabel(String? quality) {
    return switch (quality) {
      'wav' => 'WAV',
      'opus_256' => 'Opus 256',
      'opus_160' => 'Opus 160',
      'opus_128' => 'Opus 128',
      'opus_96' => 'Opus 96',
      _ => 'Original',
    };
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(tacetSessionProvider);
    final notifier = ref.read(tacetSessionProvider.notifier);
    final localPlayer = ref.watch(localPlayerProvider);
    final localNotifier = ref.read(localPlayerProvider.notifier);
    final isLocalSelected =
        localPlayer.zoneId != null &&
        session.activeZone?.zoneId == localPlayer.zoneId;
    final otherZones = session.zones
        .where((z) => z.zoneId != localPlayer.zoneId)
        .toList(growable: false);
    final editingZoneId = _editingQualityZoneId ?? session.activeZone?.zoneId;
    final editingZone = session.zones
        .where((z) => z.zoneId == editingZoneId)
        .firstOrNull;

    final localSubtitle = switch (localPlayer.status) {
      LocalPlayerStatus.connected => 'Active on-device player',
      LocalPlayerStatus.connecting => 'Connecting audio…',
      LocalPlayerStatus.reconnecting => 'Reconnecting audio…',
      LocalPlayerStatus.error => localPlayer.error ?? 'Connection error',
      LocalPlayerStatus.disabled => 'Listen directly on this device',
    };

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Output Zones',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TacetColors.foreground,
                      ),
                    ),
                  ),
                  TacetButton.ghost(
                    label: 'Discover',
                    leadingIcon: LucideIcons.refreshCw,
                    compact: true,
                    onPressed: () => notifier.discoverZones(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TacetListRow(
                selected: isLocalSelected,
                leading: Icon(
                  LucideIcons.smartphone,
                  size: 18,
                  color: isLocalSelected
                      ? TacetColors.emerald
                      : TacetColors.foreground,
                ),
                trailing: isLocalSelected
                    ? (session.activeZone?.state == PlaybackState.playing
                          ? const PlayingBars()
                          : const Icon(
                              LucideIcons.check,
                              size: 16,
                              color: TacetColors.emerald,
                            ))
                    : (localPlayer.status == LocalPlayerStatus.connecting ||
                          localPlayer.status == LocalPlayerStatus.reconnecting)
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: () {
                  if (localPlayer.zoneId != null &&
                      localPlayer.status == LocalPlayerStatus.connected) {
                    notifier.selectZone(localPlayer.zoneId!);
                  } else {
                    localNotifier.enable(selectAfter: true);
                  }
                  Navigator.of(context).pop();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localPlayer.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                    Text(
                      localSubtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              if (otherZones.isNotEmpty) ...[
                const TacetDivider(verticalMargin: 8),
                for (final zone in otherZones)
                  TacetListRow(
                    selected: zone.zoneId == session.activeZone?.zoneId,
                    leading: Icon(
                      zone.renderer.kind?.toLowerCase() == 'cast'
                          ? LucideIcons.cast
                          : LucideIcons.speaker,
                      size: 18,
                      color: zone.zoneId == session.activeZone?.zoneId
                          ? TacetColors.emerald
                          : TacetColors.mutedForeground,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (zone.audioQuality != null &&
                            zone.audioQuality != 'original') ...[
                          TacetBadge.mono(
                            label: _qualityShortLabel(zone.audioQuality),
                          ),
                          const SizedBox(width: 6),
                        ],
                        TacetIconButton.ghost(
                          icon: LucideIcons.slidersHorizontal,
                          semanticLabel:
                              'Audio quality for ${zone.renderer.name}',
                          size: 30,
                          iconSize: 15,
                          iconColor: editingZone?.zoneId == zone.zoneId
                              ? TacetColors.foreground
                              : TacetColors.mutedForeground,
                          onPressed: () => setState(
                            () => _editingQualityZoneId = zone.zoneId,
                          ),
                        ),
                        if (zone.zoneId == session.activeZone?.zoneId) ...[
                          const SizedBox(width: 4),
                          zone.state == PlaybackState.playing
                              ? const PlayingBars()
                              : const Icon(
                                  LucideIcons.check,
                                  size: 16,
                                  color: TacetColors.primary,
                                ),
                        ],
                      ],
                    ),
                    onTap: () {
                      notifier.selectZone(zone.zoneId);
                      Navigator.of(context).pop();
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          zone.renderer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: TacetColors.foreground,
                          ),
                        ),
                        Text(
                          zone.renderer.model ?? zone.renderer.host,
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
              if (editingZone != null) ...[
                const TacetDivider(verticalMargin: 12),
                _ZoneQualitySelector(
                  zone: editingZone,
                  transcodeAvailable:
                      session.settings?.transcodeAvailable ?? false,
                  onSelect: (q) =>
                      notifier.setZoneQuality(editingZone.zoneId, q),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoneQualitySelector extends StatelessWidget {
  const _ZoneQualitySelector({
    required this.zone,
    required this.transcodeAvailable,
    required this.onSelect,
  });

  final ZoneSnapshot zone;
  final bool transcodeAvailable;
  final ValueChanged<String> onSelect;

  static const _fullOptions = <(String, String)>[
    ('original', 'Original'),
    ('wav', 'WAV'),
    ('opus_256', 'Opus 256'),
    ('opus_160', 'Opus 160'),
    ('opus_128', 'Opus 128'),
    ('opus_96', 'Opus 96'),
  ];

  static const _losslessOptions = <(String, String)>[
    ('original', 'Original'),
    ('wav', 'WAV'),
  ];

  @override
  Widget build(BuildContext context) {
    final current = zone.audioQuality ?? 'original';
    final options = transcodeAvailable ? _fullOptions : _losslessOptions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Audio Quality · ${zone.renderer.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Applies on next track',
              style: TextStyle(
                fontSize: 11,
                color: TacetColors.mutedForeground.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (value, label) in options)
              TacetChip(
                label: label,
                selected: current == value,
                onTap: () => onSelect(value),
              ),
          ],
        ),
        if (!transcodeAvailable) ...[
          const SizedBox(height: 8),
          Text(
            'Install ffmpeg with libopus on the server to enable Opus bandwidth profiles.',
            style: TextStyle(
              fontSize: 11,
              color: TacetColors.mutedForeground.withValues(alpha: 0.75),
            ),
          ),
        ],
      ],
    );
  }
}

/// Isolated 4Hz leaf widget so [NowPlayingSheet] (including [AmbientBackdrop]
/// and high-res [AlbumArt]) does not rebuild on every playback tick.
class _NowPlayingScrubber extends ConsumerStatefulWidget {
  const _NowPlayingScrubber({required this.duration, required this.onSeek});

  final double duration;
  final Future<void> Function(double seconds) onSeek;

  @override
  ConsumerState<_NowPlayingScrubber> createState() =>
      _NowPlayingScrubberState();
}

class _NowPlayingScrubberState extends ConsumerState<_NowPlayingScrubber> {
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TacetSlider(
            value: duration > 0 ? effectivePos : 0,
            max: duration > 0 ? duration : 1,
            semanticLabel: 'Playback position',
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
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatDuration(effectivePos),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
              Text(
                formatDuration(duration),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
