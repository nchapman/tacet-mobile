import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show RefreshIndicator;

import '../../core/theme/tacet_theme.dart';

/// Remix has no refresh gesture. Let the framework handle arming, release,
/// and dismissal; only the palette and short-list scrollability are Tacet's.
/// Hosts must provide Material localizations, as TacetApp does.
class TacetRefresh extends StatelessWidget {
  const TacetRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return RefreshIndicator.adaptive(
      color: TacetColors.primary,
      backgroundColor: TacetColors.popover,
      onRefresh: onRefresh,
      child: ScrollConfiguration(
        behavior: behavior.copyWith(
          physics: AlwaysScrollableScrollPhysics(
            parent: behavior.getScrollPhysics(context),
          ),
        ),
        child: child,
      ),
    );
  }
}
