import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';

const _kIndigo = Color(0xFF818CF8);

class ActivityStage {
  const ActivityStage({required this.id, required this.label, this.pct});

  final String id;
  final String label;
  final int? pct;
}

/// Live SSE progress strip matching `web/src/components/SettingsActivityStrip.tsx`.
class SettingsActivityStrip extends StatelessWidget {
  const SettingsActivityStrip({
    super.key,
    required this.stages,
    this.accentColor = TacetColors.emerald,
  });

  final List<ActivityStage> stages;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    if (stages.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < stages.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _ActivityStageRow(stage: stages[i], accentColor: accentColor),
          ],
        ],
      ),
    );
  }
}

class _ActivityStageRow extends StatelessWidget {
  const _ActivityStageRow({required this.stage, required this.accentColor});

  final ActivityStage stage;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final pct = stage.pct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                stage.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
            if (pct != null) ...[
              const SizedBox(width: 8),
              Text(
                '$pct%',
                style: const TextStyle(
                  fontFamily: TacetTheme.monoFontFamily,
                  fontSize: 11,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 4,
            child: LinearProgressIndicator(
              value: pct != null ? (pct.clamp(0, 100) / 100.0) : null,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
        ),
      ],
    );
  }
}

const _variantOptions = <(RecommendBundleVariant, String, String)>[
  (RecommendBundleVariant.mini, 'Mini', '474 MB'),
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

String _formatSummarySubtitle(
  RecommendStatus? rec,
  SonicStatus? sonic,
  bool localConfigured,
) {
  if (rec == null && sonic == null) return 'Loading status…';

  if (rec?.downloading == true) {
    final prog = rec!.downloadProgress;
    if (prog != null && prog.totalBytes > 0) {
      final pct = ((prog.downloadedBytes / prog.totalBytes) * 100)
          .round()
          .clamp(0, 100);
      return 'Downloading ${_variantLabel(rec.variant)} model ($pct%)…';
    }
    return 'Downloading ${_variantLabel(rec.variant)} model…';
  }
  if (rec?.loading == true) {
    return 'Loading ${_variantLabel(rec!.variant)} model…';
  }
  if (sonic?.downloading == true) {
    return 'Downloading sonic audio model…';
  }
  if (sonic?.running == true) {
    return 'Analyzing audio (${formatCount(sonic!.analyzedTracks)} of ${formatCount(sonic.totalLocalTracks)})…';
  }

  final parts = <String>[];
  if (rec?.enabled == true) {
    if (rec!.loaded) {
      parts.add(rec.modelVersion ?? '${_variantLabel(rec.variant)} model');
    } else if (rec.bundleReady) {
      parts.add('${_variantLabel(rec.variant)} downloaded');
    } else {
      parts.add('${_variantLabel(rec.variant)} pending');
    }
  }
  if (localConfigured && sonic?.enabled == true) {
    if (sonic!.totalLocalTracks > 0) {
      parts.add(
        '${formatCount(sonic.analyzedTracks)} of ${formatCount(sonic.totalLocalTracks)} tracks analyzed',
      );
    } else if (sonic.modelsReady) {
      parts.add('Sonic ready');
    }
  }
  return parts.isNotEmpty ? parts.join(' · ') : 'Off';
}

/// Unified Recommendations & Sonic Analysis Settings card matching
/// `web/src/components/RecommendationsSettingsSection.tsx`.
class RecommendationsSettingsSection extends ConsumerStatefulWidget {
  const RecommendationsSettingsSection({super.key});

  @override
  ConsumerState<RecommendationsSettingsSection> createState() =>
      _RecommendationsSettingsSectionState();
}

class _RecommendationsSettingsSectionState
    extends ConsumerState<RecommendationsSettingsSection> {
  bool _recBusy = false;
  bool _sonicBusy = false;

  Future<void> _updateRec({
    required bool enabled,
    RecommendBundleVariant? variant,
  }) async {
    if (_recBusy) return;
    setState(() => _recBusy = true);
    try {
      await ref
          .read(tacetSessionProvider.notifier)
          .updateRecommendConfig(enabled: enabled, variant: variant);
      if (enabled) {
        final rec = ref.read(tacetSessionProvider).recommendStatus;
        if (rec != null && !rec.loaded) {
          ref
              .read(tacetToastProvider.notifier)
              .show(
                'Music Graph Model Enabled',
                detail: rec.bundleReady
                    ? 'Loading recommendation model…'
                    : 'Downloading ${_variantLabel(rec.variant)} model (~${rec.approxSizeMb} MB)…',
              );
        }
      }
    } catch (err) {
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not update recommendations',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    } finally {
      if (mounted) setState(() => _recBusy = false);
    }
  }

  Future<void> _toggleSonic(bool enabled) async {
    if (_sonicBusy) return;
    setState(() => _sonicBusy = true);
    try {
      await ref.read(tacetSessionProvider.notifier).runSonic(enable: enabled);
      if (enabled) {
        final sonic = ref.read(tacetSessionProvider).sonicStatus;
        ref
            .read(tacetToastProvider.notifier)
            .show(
              'Sonic Analysis Enabled',
              detail: sonic?.modelsReady == true
                  ? 'Analyzing local audio in the background…'
                  : 'Downloading audio model (~25 MB) and starting analysis…',
            );
      }
    } catch (err) {
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not update Sonic Analysis',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    } finally {
      if (mounted) setState(() => _sonicBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = ref.watch(
      tacetSessionProvider.select((s) => s.recommendStatus),
    );
    final sonic = ref.watch(tacetSessionProvider.select((s) => s.sonicStatus));
    final localConfigured = ref.watch(
      tacetSessionProvider.select((s) => s.libraryStatus?.configured == true),
    );

    final stages = <ActivityStage>[];
    if (rec?.downloading == true) {
      final prog = rec!.downloadProgress;
      final pct = (prog != null && prog.totalBytes > 0)
          ? ((prog.downloadedBytes / prog.totalBytes) * 100).round().clamp(
              0,
              100,
            )
          : null;
      stages.add(
        ActivityStage(
          id: 'rec-download',
          label: 'Downloading ${_variantLabel(rec.variant)} model…',
          pct: pct,
        ),
      );
    } else if (rec?.loading == true) {
      stages.add(
        ActivityStage(
          id: 'rec-loading',
          label: 'Loading ${_variantLabel(rec!.variant)} model into memory…',
        ),
      );
    }
    if (sonic?.downloading == true) {
      stages.add(
        const ActivityStage(
          id: 'sonic-download',
          label: 'Downloading sonic audio model…',
        ),
      );
    } else if (sonic?.running == true) {
      final total = sonic!.totalLocalTracks;
      final pct = total > 0
          ? ((sonic.analyzedTracks / total) * 100).round().clamp(0, 100)
          : null;
      stages.add(
        ActivityStage(
          id: 'sonic-run',
          label:
              'Analyzing local audio (${formatCount(sonic.analyzedTracks)} of ${formatCount(total)})',
          pct: pct,
        ),
      );
    }

    final tasteProfile = rec?.tasteProfile;

    return TacetCard.glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _kIndigo.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kIndigo.withValues(alpha: 0.25)),
                ),
                child: const Icon(
                  LucideIcons.sparkles,
                  size: 18,
                  color: _kIndigo,
                ),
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
                      _formatSummarySubtitle(rec, sonic, localConfigured),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (stages.isNotEmpty) ...[
            const SizedBox(height: 14),
            SettingsActivityStrip(stages: stages, accentColor: _kIndigo),
          ],
          if (rec?.lastError != null && rec!.lastError!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              rec.lastError!,
              style: const TextStyle(
                fontSize: 12,
                color: TacetColors.destructive,
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Music Graph Model',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Powers personalized Radio, Similar Albums, and Queue Related tracks locally.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: TacetColors.mutedForeground,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TacetSwitch(
                value: rec?.enabled ?? false,
                onChanged: _recBusy
                    ? (_) {}
                    : (v) => _updateRec(enabled: v, variant: rec?.variant),
                semanticLabel: 'Music Graph Model',
              ),
            ],
          ),
          if (rec?.enabled == true) ...[
            const SizedBox(height: 14),
            const Text(
              'Model Bundle Size',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: TacetColors.mutedForeground,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (variant, label, size) in _variantOptions)
                  TacetChip(
                    label: '$label · $size',
                    selected: rec!.variant == variant,
                    onTap: _recBusy || rec.variant == variant
                        ? () {}
                        : () => _updateRec(enabled: true, variant: variant),
                  ),
              ],
            ),
          ],
          if (localConfigured) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sonic Audio Analysis',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: TacetColors.foreground,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sonic != null && sonic.totalLocalTracks > 0
                            ? '${formatCount(sonic.analyzedTracks)} of ${formatCount(sonic.totalLocalTracks)} local tracks analyzed'
                                  '${sonic.pendingTracks > 0 ? ' (${formatCount(sonic.pendingTracks)} pending)' : ''}.'
                            : 'Extracts acoustic embeddings from local audio files for sonically similar tracks.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: TacetColors.mutedForeground,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                TacetSwitch(
                  value: sonic?.enabled ?? false,
                  onChanged: _sonicBusy ? (_) {} : (v) => _toggleSonic(v),
                  semanticLabel: 'Sonic Audio Analysis',
                ),
              ],
            ),
            if (sonic?.enabled == true &&
                sonic?.running != true &&
                (sonic?.pendingTracks ?? 0) > 0) ...[
              const SizedBox(height: 10),
              TacetButton.secondary(
                label: 'Analyze Pending Tracks',
                leadingIcon: LucideIcons.play,
                compact: true,
                onPressed: _sonicBusy ? null : () => _toggleSonic(true),
              ),
            ],
          ],
          if (tasteProfile != null && tasteProfile.clusters.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                const Text(
                  'Taste Profile',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: TacetColors.foreground,
                  ),
                ),
                const Spacer(),
                Text(
                  '${formatCount(tasteProfile.itemCount)} tracks',
                  style: const TextStyle(
                    fontFamily: TacetTheme.monoFontFamily,
                    fontSize: 11.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cluster in tasteProfile.clusters.take(5))
                  if (cluster.topGenres.isNotEmpty)
                    TacetBadge(
                      label:
                          '${cluster.topGenres.take(2).join(' · ')} ${(cluster.weight * 100).round()}%',
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
