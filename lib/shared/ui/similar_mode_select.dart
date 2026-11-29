import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';

/// Compact segmented selector for unified similarity mode (`Auto` / `Sonic` /
/// `Qobuz`), matching `web/src/components/SimilarModeSelect.tsx`.
class SimilarModeSelect extends StatelessWidget {
  const SimilarModeSelect({
    super.key,
    required this.value,
    required this.onChanged,
    this.showSonic = true,
    this.showQobuz = true,
  });

  final SimilarMode value;
  final ValueChanged<SimilarMode> onChanged;
  final bool showSonic;
  final bool showQobuz;

  @override
  Widget build(BuildContext context) {
    final options = <(SimilarMode, String)>[
      (SimilarMode.personalized, 'Auto'),
      if (showSonic) (SimilarMode.sonic, 'Sonic'),
      if (showQobuz) (SimilarMode.qobuz, 'Qobuz'),
    ];
    if (options.length <= 1) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (mode, label) in options)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (mode != value) onChanged(mode);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: mode == value
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: mode == value
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: mode == value
                        ? TacetColors.foreground
                        : TacetColors.mutedForeground,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
