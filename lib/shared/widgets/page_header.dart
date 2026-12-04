import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/tacet_tokens.dart';
import '../ui/ui.dart';

/// Top page header bar matching `web/src/components/ui/PageHeader.tsx` —
/// consistent title typography, optional muted monospace count or trailing
/// widget, optional second row (filter pills), and subtle bottom hairline.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
    this.bottom,
    this.showDivider = true,
    this.onPickZone,
  });

  final String title;
  final String? count;
  final Widget? trailing;
  final Widget? bottom;
  final bool showDivider;

  /// Opens the output-zone picker; the header's speaker button (phones only)
  /// is hidden when null so shared code need not know about the shell.
  final VoidCallback? onPickZone;

  // A title wider than the whole header ellipsizes rather than overflowing.
  static final _titleStyle = TextStyler()
      .fontSize(22)
      .fontWeight(.w700)
      .letterSpacing(-0.5)
      .color(TacetTokens.foreground())
      .maxLines(1)
      .overflow(TextOverflow.ellipsis);

  static final _countStyle = TextStyler()
      .style(TacetTokens.mono.mix())
      .fontSize(13)
      .color(const Color(0x78FFFFFF));

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            14,
            hPad,
            bottom != null ? 12 : 14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Title on the left and actions on the right when they fit;
              // otherwise the actions wrap to their own line (web's
              // `flex-wrap` header) instead of squeezing the title. The Wrap
              // must span the header's width for spaceBetween to apply; the
              // start-aligned Column would otherwise shrink-wrap it.
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: _titleStyle(title)),
                        if (count != null) ...[
                          const SizedBox(width: 10),
                          _countStyle(count!),
                        ],
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ?trailing,
                        if (onPickZone != null &&
                            !TacetBreakpoints.isTablet(context)) ...[
                          if (trailing != null) const SizedBox(width: 8),
                          TacetIconButton.ghost(
                            icon: LucideIcons.speaker,
                            size: 36,
                            iconSize: 18,
                            semanticLabel: 'Output devices',
                            onPressed: onPickZone,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (bottom != null) ...[const SizedBox(height: 12), bottom!],
            ],
          ),
        ),
        if (showDivider) const TacetDivider(),
      ],
    );
  }
}
