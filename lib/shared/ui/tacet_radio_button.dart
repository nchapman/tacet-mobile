import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import 'tacet_button.dart';
import 'tacet_toast.dart';

/// Starts a Tacet Radio station and displays a frosted toast notification
/// matching `web/src/components/RadioButton.tsx`.
Future<void> triggerRadioStation(
  WidgetRef ref, {
  required RadioSeedKind kind,
  required String id,
  String? fallbackLabel,
}) async {
  try {
    final station = await ref
        .read(tacetSessionProvider.notifier)
        .startRadio(kind: kind, id: id);
    if (station == null) {
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'No active speaker selected',
            detail: 'Select a playback device to start Radio.',
            tone: TacetToastTone.error,
          );
      return;
    }
    final label = station.seedLabel.isNotEmpty
        ? station.seedLabel
        : (fallbackLabel ?? '');
    ref
        .read(tacetToastProvider.notifier)
        .show(
          label.isNotEmpty ? 'Radio Started — $label' : 'Radio Started',
          detail: '${station.trackCount} tracks queued',
          tone: TacetToastTone.radio,
        );
  } catch (err) {
    ref
        .read(tacetToastProvider.notifier)
        .show(
          'Could not start Radio',
          detail: err.toString(),
          tone: TacetToastTone.error,
        );
  }
}

/// Pill Radio button used in Album Detail and Artist Detail headers.
class TacetRadioButton extends ConsumerWidget {
  const TacetRadioButton({
    super.key,
    required this.kind,
    required this.seedId,
    this.fallbackLabel,
    this.label = 'Radio',
  });

  final RadioSeedKind kind;
  final String seedId;
  final String? fallbackLabel;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedKey = '${kind.name}:$seedId';
    final isBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey == seedKey),
    );
    final anyBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey != null),
    );

    return TacetButton.secondary(
      label: isBusy ? 'Starting…' : label,
      leadingIcon: isBusy ? null : LucideIcons.radio,
      loading: isBusy,
      pill: true,
      onPressed: anyBusy
          ? null
          : () => triggerRadioStation(
              ref,
              kind: kind,
              id: seedId,
              fallbackLabel: fallbackLabel,
            ),
    );
  }
}

/// Compact icon-only Radio trigger used in PlayerBar, NowPlayingSheet, and
/// track rows.
class TacetRadioIconButton extends ConsumerWidget {
  const TacetRadioIconButton({
    super.key,
    required this.kind,
    required this.seedId,
    this.fallbackLabel,
    this.size = 18,
    this.tooltip = 'Start Radio',
  });

  final RadioSeedKind kind;
  final String seedId;
  final String? fallbackLabel;
  final double size;
  final String tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedKey = '${kind.name}:$seedId';
    final isBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey == seedKey),
    );
    final anyBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey != null),
    );

    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: anyBusy
            ? null
            : () => triggerRadioStation(
                ref,
                kind: kind,
                id: seedId,
                fallbackLabel: fallbackLabel,
              ),
        icon: isBusy
            ? SizedBox(
                width: size,
                height: size,
                child: const CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: Colors.white,
                ),
              )
            : Icon(
                LucideIcons.radio,
                size: size,
                color: TacetColors.mutedForeground,
              ),
      ),
    );
  }
}
