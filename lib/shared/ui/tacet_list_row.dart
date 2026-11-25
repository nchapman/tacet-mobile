// dart format off
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Pressable list row built with Mix [PressableBox], providing consistent
/// hover, active/selected highlight, and press feedback.
class TacetListRow extends StatelessWidget {
  const TacetListRow({
    super.key,
    required this.child,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.horizontalPadding = 12,
    this.verticalPadding = 9,
  });

  final Widget child;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final double horizontalPadding;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final boxStyle = BoxStyler()
        .padding(
          .symmetric(
            horizontal: horizontalPadding,
            vertical: verticalPadding,
          ),
        )
        .borderRadius(.all(TacetTokens.radiusMd()))
        .color(selected ? TacetTokens.navActive() : const Color(0x00000000))
        .onHovered(
          .color(selected ? TacetTokens.navActive() : TacetTokens.muted()),
        )
        .onPressed(.color(TacetTokens.secondary()))
        .animate(.easeOut(const Duration(milliseconds: 120)));

    final row = Row(
      children: [
        if (leading != null) ...[
          leading!,
          const SizedBox(width: 12),
        ],
        Expanded(child: child),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );

    if (onTap == null) {
      return boxStyle(child: row);
    }

    return PressableBox(style: boxStyle, onPress: onTap, child: row);
  }
}
