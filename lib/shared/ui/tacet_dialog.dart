import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';

Future<T?> showTacetDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showRemixDialog<T>(
  context: context,
  barrierLabel: 'Dismiss dialog',
  transitionDuration: const Duration(milliseconds: 180),
  builder: (ctx) => SafeArea(child: Builder(builder: builder)),
);

/// Tacet modal dialog surface built with Mix [RemixDialog], matching the dark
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

  static final _surface = DialogStyler()
      .padding(.all(22))
      .borderRadius(.all(TacetTokens.radiusXl()))
      .color(TacetTokens.popover())
      .border(.color(TacetTokens.border()).width(1));

  @override
  Widget build(BuildContext context) {
    return AnimatedPadding(
      duration: const Duration(milliseconds: 100),
      padding: MediaQuery.viewInsetsOf(context) + const EdgeInsets.all(24),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeLeft: true,
        removeTop: true,
        removeRight: true,
        removeBottom: true,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: RemixDialog(
              semanticLabel: title,
              style: _surface,
              child: DefaultTextStyle(
                style: const TextStyle(
                  fontFamily: TacetTheme.fontFamily,
                  fontSize: 14,
                  color: TacetColors.foreground,
                ),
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
                    Flexible(child: SingleChildScrollView(child: content)),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: actions,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
