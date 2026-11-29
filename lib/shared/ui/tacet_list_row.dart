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

  static final _defaultSelected = BoxStyler()
      .padding(.symmetric(horizontal: 12, vertical: 9))
      .borderRadius(.all(TacetTokens.radiusMd()))
      .color(TacetTokens.navActive())
      .onHovered(.color(TacetTokens.navActive()))
      .onPressed(.color(TacetTokens.secondary()))
      .animate(.easeOut(const Duration(milliseconds: 120)));

  static final _defaultUnselected = BoxStyler()
      .padding(.symmetric(horizontal: 12, vertical: 9))
      .borderRadius(.all(TacetTokens.radiusMd()))
      .color(const Color(0x00000000))
      .onHovered(.color(TacetTokens.muted()))
      .onPressed(.color(TacetTokens.secondary()))
      .animate(.easeOut(const Duration(milliseconds: 120)));

  static final _compact6Selected =
      _defaultSelected.padding(.symmetric(horizontal: 6, vertical: 8));
  static final _compact6Unselected =
      _defaultUnselected.padding(.symmetric(horizontal: 6, vertical: 8));
  static final _compact10Selected =
      _defaultSelected.padding(.symmetric(horizontal: 10, vertical: 8));
  static final _compact10Unselected =
      _defaultUnselected.padding(.symmetric(horizontal: 10, vertical: 8));

  @override
  Widget build(BuildContext context) {
    final BoxStyler boxStyle;
    if (horizontalPadding == 12 && verticalPadding == 9) {
      boxStyle = selected ? _defaultSelected : _defaultUnselected;
    } else if (horizontalPadding == 6 && verticalPadding == 8) {
      boxStyle = selected ? _compact6Selected : _compact6Unselected;
    } else if (horizontalPadding == 10 && verticalPadding == 8) {
      boxStyle = selected ? _compact10Selected : _compact10Unselected;
    } else {
      final base = selected ? _defaultSelected : _defaultUnselected;
      boxStyle = base.padding(
        .symmetric(
          horizontal: horizontalPadding,
          vertical: verticalPadding,
        ),
      );
    }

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

    final widget = onTap == null
        ? boxStyle(child: row)
        : PressableBox(style: boxStyle, onPress: onTap, child: row);

    return Semantics(selected: selected, child: widget);
  }
}
