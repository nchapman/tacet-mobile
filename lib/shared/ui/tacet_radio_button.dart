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

/// Kind label for a started station, matching `handleStartRadio` in
/// `web/src/App.tsx`: shelf-scoped stations name their shelf, otherwise the
/// station's seed kind.
String radioStartedKindLabel({
  required RadioStationSummary station,
  required RadioStartOptions? options,
}) {
  if (options?.candidateAlbumIds?.isNotEmpty ?? false) {
    return 'Suggested Albums Radio';
  }
  if (options?.candidateArtistIds?.isNotEmpty ?? false) {
    return 'Suggested Artists Radio';
  }
  return switch (station.seedKind) {
    RadioSeedKind.album => 'Album Radio',
    RadioSeedKind.artist => 'Artist Radio',
    RadioSeedKind.track => 'Song Radio',
  };
}

/// Toast title for a started station, matching `handleStartRadio` in
/// `web/src/App.tsx`: `<seedLabel> Radio Started` when the server names the
/// seed, otherwise `<Kind> Started`. Only the server's `seedLabel` is used,
/// exactly like web.
String radioStartedTitle({
  required RadioStationSummary station,
  required RadioStartOptions? options,
}) {
  final label = station.seedLabel.trim();
  if (label.isNotEmpty) return '$label Radio Started';
  return '${radioStartedKindLabel(station: station, options: options)} Started';
}

/// Starts a Tacet Radio station and displays a frosted toast notification
/// matching `web/src/components/RadioButton.tsx`.
Future<void> triggerRadioStation(
  WidgetRef ref, {
  required RadioSeedKind kind,
  required String id,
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
    final kindLabel = radioStartedKindLabel(station: station, options: options);
    // Web: `detail: \`${kindLabel} · ${countLabel}\``.
    toast.show(
      radioStartedTitle(station: station, options: options),
      detail: '$kindLabel · $count ${count == 1 ? 'track' : 'tracks'}',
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
    this.label,
    this.options,
  }) : circle = false;

  /// Icon-only circle (web's `RadioIconButton variant="circle"`) for hero
  /// action rows where Play is the only labelled button. The full
  /// "Start … Radio from …" sentence stays as the accessible name.
  const TacetRadioButton.circle({
    super.key,
    required this.kind,
    required this.seedId,
    this.fallbackLabel,
    this.label,
    this.options,
  }) : circle = true;
  final RadioSeedKind kind;
  final String seedId;

  /// Seed name used for the default button text (web's hero label).
  final String? fallbackLabel;

  /// Button text; defaults in [build] to web's hero label
  /// ("Start Album Radio from <title>").
  final String? label;
  final RadioStartOptions? options;
  final bool circle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedKey = radioSeedKey(kind, seedId, keySuffix: options?.keySuffix);
    final isBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey == seedKey),
    );
    final anyBusy = ref.watch(
      tacetSessionProvider.select((s) => s.startingRadioKey != null),
    );
    final accessibleLabel =
        label ?? 'Start ${kind.label} from ${fallbackLabel ?? seedId}';

    if (circle) {
      return Tooltip(
        message: accessibleLabel,
        child: TacetIconButton.subtle(
          icon: LucideIcons.radio,
          semanticLabel: accessibleLabel,
          iconSize: 16,
          loading: isBusy,
          enabled: !anyBusy,
          onPressed: () => triggerRadioStation(
            ref,
            kind: kind,
            id: seedId,
            options: options,
          ),
        ),
      );
    }

    return TacetButton.secondary(
      label: isBusy ? 'Starting…' : accessibleLabel,
      leadingIcon: isBusy ? null : LucideIcons.radio,
      loading: isBusy,
      pill: true,
      onPressed: anyBusy
          ? null
          : () => triggerRadioStation(
              ref,
              kind: kind,
              id: seedId,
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
    // Web's RadioIconButton returns null for an empty seed (external tracks
    // carry `id: ""`); a station can't be started from nothing.
    if (seedId.isEmpty) return const SizedBox.shrink();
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
