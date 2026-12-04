import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Hover, keyboard-focus and long-press description for an action.
class TacetTooltip extends StatelessWidget {
  const TacetTooltip({super.key, required this.message, required this.child});

  final String message;
  final Widget child;

  static final _style = TooltipStyler()
      .color(TacetTokens.popover())
      .borderRadius(.all(TacetTokens.radiusMd()))
      .border(.color(TacetTokens.borderStrong()).width(1))
      .padding(.symmetric(horizontal: 10, vertical: 6))
      .label(TextStyler().fontSize(12).color(TacetTokens.foreground()));

  @override
  Widget build(BuildContext context) =>
      RemixTooltip(tooltipChild: Text(message), style: _style, child: child);
}
