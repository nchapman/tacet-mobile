import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/state/debug_mode.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import 'settings_activity_strip.dart';

export 'settings_activity_strip.dart';

const _kIndigo = Color(0xFF818CF8);

const _variantOptions = <(RecommendBundleVariant, String, String)>[
  (RecommendBundleVariant.mini, 'Mini', '527 MB'),
  (RecommendBundleVariant.lite, 'Lite', '1.0 GB'),
  (RecommendBundleVariant.full, 'Full', '3.2 GB'),
];

String _variantLabel(RecommendBundleVariant variant) {
  return switch (variant) {
    RecommendBundleVariant.mini => 'Mini',
    RecommendBundleVariant.lite => 'Lite',
    RecommendBundleVariant.full => 'Full',
  };
}

/// Matches `formatSummarySubtitle` in
/// `web/src/components/settings/RecommendationsSettingsSection.tsx`.
String formatRecommendSummarySubtitle(RecommendStatus? rec) {
  if (rec == null) return 'Loading status…';

  if (rec.downloading) {
    final prog = rec.downloadProgress;
    if (prog != null && prog.totalBytes > 0) {
      final pct = ((prog.downloadedBytes / prog.totalBytes) * 100)
          .round()
          .clamp(0, 100);
      return 'Downloading ${_variantLabel(rec.variant)} model ($pct%)…';
    }
    return 'Downloading ${_variantLabel(rec.variant)} model…';
  }
  if (rec.loading) return 'Loading ${_variantLabel(rec.variant)} model…';

  if (rec.enabled) {
    if (rec.loaded) {
      return rec.modelVersion ?? '${_variantLabel(rec.variant)} model';
    }
    if (rec.bundleReady) return '${_variantLabel(rec.variant)} downloaded';
    return '${_variantLabel(rec.variant)} pending';
  }
  return 'Off';
}

/// One discovered taste interest, with its weight normalized to a display
/// percentage so bars read correctly regardless of how the model scales them.
class TasteInterest {
  const TasteInterest({
    required this.genres,
    required this.itemCount,
    required this.percent,
  });

  final List<String> genres;
  final int itemCount;
  final int percent;
}

/// Matches `tasteInterests` in the web Recommendations settings card: clusters
/// sorted largest share first, genres deduped/trimmed (max 4), weights
/// normalized across clusters.
List<TasteInterest> buildTasteInterests(TasteProfileSummary? profile) {
  if (profile == null) return const [];
  final weightTotal = profile.clusters.fold<double>(
    0,
    (sum, c) => sum + (c.weight > 0 ? c.weight : 0),
  );
  final sorted = [...profile.clusters]
    ..sort((a, b) => b.weight.compareTo(a.weight));
  return sorted
      .map((c) {
        final genres = c.topGenres
            .map((g) => g.trim())
            .where((g) => g.isNotEmpty)
            .toSet()
            .take(4)
            .toList(growable: false);
        final weight = c.weight > 0 ? c.weight : 0;
        return TasteInterest(
          genres: genres,
          itemCount: c.itemCount,
          percent: weightTotal > 0 ? ((weight / weightTotal) * 100).round() : 0,
        );
      })
      .toList(growable: false);
}

/// Recommendations Settings card matching
/// `web/src/components/settings/RecommendationsSettingsSection.tsx`: the
/// toggle lives in the card header, the model-size selector is a Developer
/// Mode diagnostic directly under the header, and the taste profile is the
/// card body (falling back to the value proposition when no profile exists).
/// Web's `useRecommendationsStatus`: `GET /recommendations/status` once
/// (`staleTime: ∞`); live updates arrive via SSE into the session. The
/// session snapshot normally already carries the status, so the card only
/// consults this while the session has none.
final _recommendStatusFetchProvider =
    FutureProvider.autoDispose<RecommendStatus?>((ref) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null) return null;
      return client.getRecommendStatus();
    });

class RecommendationsSettingsSection extends ConsumerStatefulWidget {
  const RecommendationsSettingsSection({super.key});

  @override
  ConsumerState<RecommendationsSettingsSection> createState() =>
      _RecommendationsSettingsSectionState();
}

class _RecommendationsSettingsSectionState
    extends ConsumerState<RecommendationsSettingsSection> {
  bool _recBusy = false;

  Future<void> _updateRec({
    required bool enabled,
    RecommendBundleVariant? variant,
    bool announce = true,
  }) async {
    if (_recBusy) return;
    final session = ref.read(tacetSessionProvider.notifier);
    final toast = ref.read(tacetToastProvider.notifier);
    setState(() => _recBusy = true);
    try {
      final next = await session.updateRecommendConfig(
        enabled: enabled,
        variant: variant,
      );
      if (!mounted || next == null) return;
      // Announce an enable or retry, but not a model-size switch.
      if (announce && enabled && !next.loaded) {
        toast.show(
          'Recommendations Enabled',
          detail: next.bundleReady
              ? 'Loading recommendation model…'
              : 'Downloading ${_variantLabel(next.variant)} model (~${next.approxSizeMb} MB)…',
        );
      }
    } catch (err) {
      toast.show(
        'Could not update recommendations',
        detail: err.toString(),
        tone: TacetToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _recBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionRec = ref.watch(
      tacetSessionProvider.select((s) => s.recommendStatus),
    );
    final statusFetch = sessionRec == null
        ? ref.watch(_recommendStatusFetchProvider)
        : null;
    final rec = sessionRec ?? statusFetch?.value;
    // Web: `disabled={recBusy || recQuery.isLoading}`.
    final loadingStatus = rec == null && (statusFetch?.isLoading ?? false);
    final debugMode = ref.watch(debugModeProvider);

    final stages = <ActivityStage>[];
    if (rec?.downloading == true) {
      final prog = rec!.downloadProgress;
      final pct = (prog != null && prog.totalBytes > 0)
          ? ((prog.downloadedBytes / prog.totalBytes) * 100).round().clamp(
              0,
              100,
            )
          : null;
      final mbDone = prog != null
          ? (prog.downloadedBytes / (1024 * 1024)).round()
          : 0;
      final mbTotal = prog != null && prog.totalBytes > 0
          ? (prog.totalBytes / (1024 * 1024)).round()
          : rec.approxSizeMb;
      final fileNote = prog != null && prog.totalFiles > 1
          ? ' · file ${(prog.completedFiles + 1).clamp(1, prog.totalFiles)}/${prog.totalFiles}'
          : '';
      stages.add(
        ActivityStage(
          id: 'rec-download',
          label:
              'Downloading ${_variantLabel(rec.variant)} model · $mbDone / $mbTotal MB$fileNote',
          pct: pct,
        ),
      );
    } else if (rec?.loading == true) {
      stages.add(
        ActivityStage(
          id: 'rec-load',
          label: 'Loading ${_variantLabel(rec!.variant)} model…',
        ),
      );
    }

    final tasteProfile =
        rec?.loaded == true && (rec!.tasteProfile?.clusters.isNotEmpty ?? false)
        ? rec.tasteProfile
        : null;
    final interests = buildTasteInterests(tasteProfile);
    final busy = _recBusy || rec?.downloading == true || rec?.loading == true;

    return TacetCard.glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TacetIconBadge(
                icon: LucideIcons.sparkles,
                color: _kIndigo,
                size: 40,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Recommendations',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRecommendSummarySubtitle(rec),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TacetSwitch(
                value: rec?.enabled ?? false,
                onChanged: _recBusy || loadingStatus
                    ? null
                    : (v) => _updateRec(enabled: v, variant: rec?.variant),
                semanticLabel: 'Recommendations',
              ),
            ],
          ),
          // Model size is a diagnostic control: Mini is baked into the server
          // image; larger variants are opt-in under Developer Mode.
          if (debugMode) ...[
            const SizedBox(height: 12),
            // Wrap (not Row) so the pill group drops below the label on narrow
            // phones or with a large text scale instead of overflowing.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Model size',
                  style: TextStyle(
                    fontSize: 12,
                    color: TacetColors.mutedForeground,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: TacetColors.primary.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: TacetColors.primary.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Wrap(
                    spacing: 2,
                    runSpacing: 2,
                    children: [
                      for (final (variant, label, size) in _variantOptions)
                        _ModelSizePill(
                          label: '$label $size',
                          active:
                              (rec?.variant ?? RecommendBundleVariant.mini) ==
                              variant,
                          enabled: !busy,
                          onPressed: () {
                            if ((rec?.variant ?? RecommendBundleVariant.mini) !=
                                variant) {
                              // Switching size is a diagnostic; it must not flip
                              // the Recommendations toggle on behind the user's back.
                              _updateRec(
                                enabled: rec?.enabled ?? false,
                                variant: variant,
                                announce: false,
                              );
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (stages.isNotEmpty) ...[
            const SizedBox(height: 14),
            SettingsActivityStrip(stages: stages, accentColor: _kIndigo),
          ],
          if (rec?.lastError != null && rec!.lastError!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x59450A0A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x40EF4444)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Model error: ${rec.lastError}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFFECACA),
                      ),
                    ),
                  ),
                  if (rec.enabled && !rec.downloading && !rec.loading)
                    TacetButton.ghost(
                      label: 'Retry',
                      compact: true,
                      onPressed: _recBusy
                          ? null
                          : () =>
                                _updateRec(enabled: true, variant: rec.variant),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (tasteProfile != null)
            _TasteProfileBody(
              interests: interests,
              itemCount: tasteProfile.itemCount,
            )
          else
            const Text(
              'Curates recommendations, radio, and Discover, privately, on your server.',
              style: TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
                height: 1.35,
              ),
            ),
        ],
      ),
    );
  }
}

class _ModelSizePill extends StatelessWidget {
  const _ModelSizePill({
    required this.label,
    required this.active,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = enabled || active ? 1.0 : 0.5;
    return TacetPressable(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? onPressed : null,
      child: Semantics(
        selected: active,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? TacetColors.primary : const Color(0x00000000),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: active
                  ? const Color(0xFF000000)
                  : TacetColors.mutedForeground.withValues(alpha: ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _TasteProfileBody extends StatelessWidget {
  const _TasteProfileBody({required this.interests, required this.itemCount});

  final List<TasteInterest> interests;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final styleLabel = interests.length == 1 ? 'style' : 'styles';
    final itemLabel = itemCount == 1 ? 'item' : 'items';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your taste spans ${interests.length} $styleLabel · '
          '${formatCount(itemCount)} matched $itemLabel',
          style: const TextStyle(
            fontSize: 12,
            color: TacetColors.mutedForeground,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < interests.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _TasteInterestRow(interest: interests[i]),
        ],
      ],
    );
  }
}

class _TasteInterestRow extends StatelessWidget {
  const _TasteInterestRow({required this.interest});

  final TasteInterest interest;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (interest.genres.isEmpty)
                    const Text(
                      'Mixed styles',
                      style: TextStyle(
                        fontSize: 11,
                        color: TacetColors.mutedForeground,
                      ),
                    )
                  else
                    for (final genre in interest.genres)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: TacetColors.primary.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: TacetColors.primary.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Text(
                          genre,
                          style: TextStyle(
                            fontSize: 11,
                            color: TacetColors.primary.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${interest.percent}% · ${formatCount(interest.itemCount)}',
              style: const TextStyle(
                fontFamily: TacetTheme.monoFontFamily,
                fontSize: 11,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: ColoredBox(
            color: TacetColors.muted,
            child: TacetProgress(
              value: interest.percent / 100,
              height: 4,
              indicatorColor: const Color(0xB3818CF8),
            ),
          ),
        ),
      ],
    );
  }
}
