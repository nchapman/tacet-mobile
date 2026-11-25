import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/tacet_theme.dart';

/// Top page header bar matching web's `PageHeader.tsx` — consistent title
/// typography, optional muted monospace count or trailing widget, optional
/// second row (filter pills), and subtle bottom hairline divider.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
    this.bottom,
    this.showDivider = true,
  });

  final String title;
  final String? count;
  final Widget? trailing;
  final Widget? bottom;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return Container(
      decoration: showDivider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: TacetColors.border)),
            )
          : null,
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, bottom != null ? 12 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: TacetColors.foreground,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 10),
                Text(
                  count!,
                  style: TextStyle(
                    fontFamily: TacetTheme.monoFontFamily,
                    fontSize: 13,
                    color: TacetColors.mutedForeground.withValues(alpha: 0.75),
                  ),
                ),
              ],
              const Spacer(),
              ?trailing,
            ],
          ),
          if (bottom != null) ...[const SizedBox(height: 12), bottom!],
        ],
      ),
    );
  }
}
