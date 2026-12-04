import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Inline navigation that becomes ordinary text when there is no destination.
class TacetLink extends StatelessWidget {
  const TacetLink({
    super.key,
    required this.label,
    required this.onPressed,
    required this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.padding = EdgeInsets.zero,
  });

  final String label;
  final VoidCallback? onPressed;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final EdgeInsets padding;

  static final _style = LinkStyler()
      .onHovered(.color(TacetTokens.muted()))
      .onFocused(.color(TacetTokens.accent()))
      .onPressed(.color(TacetTokens.secondary()));

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
    final child = padding == EdgeInsets.zero
        ? text
        : Padding(padding: padding, child: text);
    if (onPressed == null) return child;
    return RemixLink(style: _style, onPressed: onPressed, child: child);
  }
}
