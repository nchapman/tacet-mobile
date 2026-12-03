import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/player/local_player_controller.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';

Future<void> showZonePickerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: TacetColors.popover,
    builder: (_) => const ZonePickerSheet(),
  );
}

class ZonePickerSheet extends ConsumerStatefulWidget {
  const ZonePickerSheet({super.key});

  @override
  ConsumerState<ZonePickerSheet> createState() => _ZonePickerSheetState();
}

class _ZonePickerSheetState extends ConsumerState<ZonePickerSheet> {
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
    // Subscribe only to zone list, selection, play/pause state, and quality
    // so position/revision/volume/queue ticks do not rebuild the picker sheet.
    ref.watch(
      tacetSessionProvider.select((s) {
        final sb = StringBuffer(s.activeZone?.zoneId ?? '')
          ..write('|t:')
          ..write(s.settings?.transcodeAvailable ?? false);
        for (final z in s.zones) {
          sb
            ..write('|')
            ..write(z.zoneId)
            ..write(':')
            ..write(z.renderer.kind)
            ..write(':')
            ..write(z.renderer.name)
            ..write(':')
            ..write(z.renderer.model)
            ..write(':')
            ..write(z.renderer.host)
            ..write(':')
            ..write(z.state == PlaybackState.playing ? '1' : '0')
            ..write(':')
            ..write(z.audioQuality)
            ..write(':')
            ..write(z.activeQuality ?? '');
        }
        return sb.toString();
      }),
    );
    final session = ref.read(tacetSessionProvider);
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
                    onPressed: notifier.discoverZones,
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
                          // Web (dd261bd): model name, else the renderer
                          // kind — never the protocol badge or IP.
                          zone.renderer.model ??
                              (zone.renderer.kind == 'openhome'
                                  ? 'OpenHome'
                                  : (zone.renderer.kind ?? 'upnp')
                                        .toUpperCase()),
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
