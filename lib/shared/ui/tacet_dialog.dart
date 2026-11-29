// dart format off
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Dialog;
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Tacet modal dialog surface built with Mix [BoxStyler], matching the dark
/// popover palette and crisp 1px border of `web/src/components/ui/dialog.tsx`.
class TacetDialog extends StatelessWidget {
  const TacetDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.maxWidth = 420,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;

  static final _surface = BoxStyler()
      .padding(.all(22))
      .borderRadius(.all(TacetTokens.radiusXl()))
      .color(TacetTokens.popover())
      .border(.color(TacetTokens.border()).width(1));

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: _surface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: Color(0xFFF4F4F5),
                ),
              ),
              const SizedBox(height: 12),
              content,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions[i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
