import 'package:material_ui/material_ui.dart';

import '../../core/theme/tacet_theme.dart';

/// Compact explicit content badge matching `web/src/components/ui/ExplicitBadge.tsx`.
class ExplicitBadge extends StatelessWidget {
  const ExplicitBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Explicit',
      child: Container(
        width: 15,
        height: 15,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(3),
        ),
        child: const Text(
          'E',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            height: 1,
            color: TacetColors.mutedForeground,
          ),
        ),
      ),
    );
  }
}
