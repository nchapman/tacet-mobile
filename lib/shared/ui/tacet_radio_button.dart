import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import 'tacet_button.dart';
import 'tacet_toast.dart';

/// User-facing name for a radio seed kind, matching `radioKindLabel` in
/// `web/src/components/RadioButton.tsx`.
String radioKindLabel(RadioSeedKind kind) => kind.label;

/// Optional shelf candidates for a station, mirroring `RadioStartOptions`.
class RadioStartOptions {
  const RadioStartOptions({
    this.candidateAlbumIds,
    this.candidateArtistIds,
    this.keySuffix,
  });

  final List<String>? candidateAlbumIds;
  final List<String>? candidateArtistIds;
  final String? keySuffix;
}

/// Toast title for a started station, matching `handleStartRadio` in
/// `web/src/App.tsx`: shelf-scoped stations name their shelf, otherwise the
/// seed kind; a seed label wins when present.
String radioStartedTitle({
  required RadioStationSummary station,
  required RadioStartOptions? options,
  String? fallbackLabel,
}) {
  final label = station.seedLabel.trim().isNotEmpty
      ? station.seedLabel.trim()
      : (fallbackLabel ?? '').trim();
  if (label.isNotEmpty) return '$label Radio Started';
  final kindLabel = (options?.candidateAlbumIds?.isNotEmpty ?? false)
      ? 'Suggested Albums Radio'
      : (options?.candidateArtistIds?.isNotEmpty ?? false)
      ? 'Suggested Artists Radio'
      : radioKindLabel(station.seedKind);
  return '$kindLabel Started';
}

/// Starts a Tacet Radio station and displays a frosted toast notification
/// matching `web/src/components/RadioButton.tsx`.
Future<void> triggerRadioStation(
  WidgetRef ref, {
  required RadioSeedKind kind,
  required String id,
  String? fallbackLabel,
  RadioStartOptions? options,
}) async {
  // Capture notifiers before awaiting so navigating away mid-request never
  // uses a disposed WidgetRef.
  final session = ref.read(tacetSessionProvider.notifier);
  final toast = ref.read(tacetToastProvider.notifier);
  try {
    final station = await session.startRadio(
      kind: kind,
      id: id,
      candidateAlbumIds: options?.candidateAlbumIds,
      candidateArtistIds: options?.candidateArtistIds,
      keySuffix: options?.keySuffix,
    );
    if (station == null) {
      toast.show(
        'No active speaker selected',
        detail: 'Select a playback device to start Radio.',
        tone: TacetToastTone.error,
      );
      return;
    }
    final count = station.trackCount;
    toast.show(
      radioStartedTitle(
        station: station,
        options: options,
        fallbackLabel: fallbackLabel,
      ),
      detail: '$count ${count == 1 ? 'track' : 'tracks'} queued',
      tone: TacetToastTone.radio,
    );
  } catch (err) {
    toast.show(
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
    this.options,
  });

  final RadioSeedKind kind;
  final String seedId;
  final String? fallbackLabel;
  final String label;
  final RadioStartOptions? options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedKey = radioSeedKey(kind, seedId, keySuffix: options?.keySuffix);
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
              options: options,
            ),
    );
  }
}

/// Compact icon-only Radio trigger used in PlayerBar, NowPlayingSheet, and
/// track rows. [tooltip] defaults to "Start Song, Album, or Artist Radio".
class TacetRadioIconButton extends ConsumerWidget {
  const TacetRadioIconButton({
    super.key,
    required this.kind,
    required this.seedId,
    this.fallbackLabel,
    this.size = 18,
    this.tooltip,
    this.options,
  });

  final RadioSeedKind kind;
  final String seedId;
  final String? fallbackLabel;
  final double size;
  final String? tooltip;
  final RadioStartOptions? options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedKey = radioSeedKey(kind, seedId, keySuffix: options?.keySuffix);
    final isBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey == seedKey),
    );
    final anyBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey != null),
    );

    final label = tooltip ?? 'Start ${radioKindLabel(kind)}';
    // Explicit label so screen readers announce the action (web's
    // aria-label) rather than an unlabeled icon button.
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: IconButton(
          onPressed: anyBusy
              ? null
              : () => triggerRadioStation(
                  ref,
                  kind: kind,
                  id: seedId,
                  fallbackLabel: fallbackLabel,
                  options: options,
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
      ),
    );
  }
}
