// dart format off
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Selectable pill chip built with Mix [PressableBox] + [FlexBoxStyler],
/// matching Tacet web's filter/source/genre pills.
class TacetChip extends StatelessWidget {
  const TacetChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  static final _selectedContainer = BoxStyler()
      .padding(.symmetric(horizontal: 13, vertical: 8))
      .borderRadius(.all(TacetTokens.radiusPill()))
      .color(TacetTokens.primary())
      .border(.color(TacetTokens.primary()).width(1))
      .onHovered(.color(const Color(0xEBFFFFFF)))
      .onPressed(.scale(0.96))
      .animate(.easeOut(const Duration(milliseconds: 140)));

  static final _unselectedContainer = BoxStyler()
      .padding(.symmetric(horizontal: 13, vertical: 8))
      .borderRadius(.all(TacetTokens.radiusPill()))
      .color(const Color(0x0DFFFFFF))
      .border(.color(TacetTokens.border()).width(1))
      .onHovered(.color(TacetTokens.secondary()))
      .onPressed(.scale(0.96))
      .animate(.easeOut(const Duration(milliseconds: 140)));

  static final _selectedText = TextStyler()
      .fontSize(12.5)
      .fontWeight(.w600)
      .color(TacetTokens.primaryForeground());

  static final _unselectedText = TextStyler()
      .fontSize(12.5)
      .fontWeight(.w500)
      .color(TacetTokens.secondaryForeground());

  @override
  Widget build(BuildContext context) {
    final container = selected ? _selectedContainer : _unselectedContainer;
    final text = selected ? _selectedText : _unselectedText;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 13,
            color: selected
                ? const Color(0xFF09090B)
                : const Color(0xE0FFFFFF),
          ),
          const SizedBox(width: 6),
        ],
        text(label),
      ],
    );

    return Semantics(
      selected: selected,
      button: onTap != null,
      child: onTap == null
          ? container(child: content)
          : PressableBox(style: container, onPress: onTap, child: content),
    );
  }
}
