import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

class TacetSpinner extends StatelessWidget {
  const TacetSpinner({
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
    this.semanticsLabel = 'Loading',
  }) : assert(size > 0),
       assert(strokeWidth > 0);

  final double size;
  final Color? color;
  final double strokeWidth;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => RemixSpinner(
    semanticsLabel: semanticsLabel,
    style: SpinnerStyler()
        .size(size)
        .indicatorColor(color ?? TacetTokens.mutedForeground())
        .strokeWidth(strokeWidth)
        .strokeCap(StrokeCap.round),
  );
}

class TacetPressable extends StatelessWidget {
  const TacetPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.semanticsLabel,
  });

  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius borderRadius;
  final String? semanticsLabel;

  static final _style = BoxStyler()
      .onHovered(.color(TacetTokens.muted()))
      .onFocused(.color(TacetTokens.accent()))
      .onPressed(.color(TacetTokens.secondary()));

  @override
  Widget build(BuildContext context) => PressableBox(
    enabled: onTap != null,
    onPress: onTap,
    semanticsLabel: semanticsLabel,
    style: _style.borderRadius(BorderRadiusMix.value(borderRadius)),
    child: child,
  );
}

/// Page surface that consumes keyboard insets once, even for nested tab pages.
class TacetPage extends StatelessWidget {
  const TacetPage({
    super.key,
    required this.body,
    this.backgroundColor,
    this.bottomNavigationBar,
  });

  final Widget body;
  final Color? backgroundColor;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    final parent = context.dependOnInheritedWidgetOfExactType<_PageInsets>();
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final keyboardVisible = keyboard > 0 || (parent?.keyboardVisible ?? false);
    final showBar = !keyboardVisible && bottomNavigationBar != null;
    final layout = _PageInsets(
      keyboardVisible: keyboardVisible,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: MediaQuery(
                // A visible bar owns the bottom safe area, not the page body.
                data: media
                    .removeViewInsets(removeBottom: true)
                    .removePadding(removeBottom: showBar),
                child: body,
              ),
            ),
            if (showBar) bottomNavigationBar!,
          ],
        ),
      ),
    );
    return ColoredBox(
      color: backgroundColor ?? TacetTokens.background.resolve(context),
      child: parent == null
          ? DefaultTextStyle(
              style: TacetTokens.body.resolve(context),
              child: layout,
            )
          : layout,
    );
  }
}

// Descendants no longer see the consumed inset, but their bars should still hide.
class _PageInsets extends InheritedWidget {
  const _PageInsets({required this.keyboardVisible, required super.child});

  final bool keyboardVisible;

  @override
  bool updateShouldNotify(_PageInsets oldWidget) =>
      keyboardVisible != oldWidget.keyboardVisible;
}
