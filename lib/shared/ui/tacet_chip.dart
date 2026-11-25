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
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final container = BoxStyler()
        .padding(.symmetric(horizontal: 13, vertical: 7))
        .borderRadius(.all(TacetTokens.radiusPill()))
        .color(selected ? TacetTokens.primary() : const Color(0x0DFFFFFF))
        .border(
          .color(selected ? TacetTokens.primary() : TacetTokens.border())
              .width(1),
        )
        .onHovered(
          .color(selected ? const Color(0xEBFFFFFF) : TacetTokens.secondary()),
        )
        .onPressed(.scale(0.96))
        .animate(.easeOut(const Duration(milliseconds: 140)));

    final text = TextStyler()
        .fontSize(12.5)
        .fontWeight(selected ? .w600 : .w500)
        .color(
          selected
              ? TacetTokens.primaryForeground()
              : TacetTokens.secondaryForeground(),
        );

    return PressableBox(
      style: container,
      onPress: onTap,
      child: Row(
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
      ),
    );
  }
}
