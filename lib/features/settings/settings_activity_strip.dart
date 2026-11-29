import 'package:material_ui/material_ui.dart';

import '../../core/theme/tacet_theme.dart';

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
