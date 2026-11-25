import 'package:flutter/widgets.dart';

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
  });

  final String title;
  final String? count;
  final Widget? trailing;
  final Widget? bottom;
  final bool showDivider;

  static final _titleStyle = TextStyler()
      .fontSize(22)
      .fontWeight(.w700)
      .letterSpacing(-0.5)
      .color(TacetTokens.foreground());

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
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  _titleStyle(title),
                  if (count != null) ...[
                    const SizedBox(width: 10),
                    _countStyle(count!),
                  ],
                  const Spacer(),
                  ?trailing,
                ],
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
