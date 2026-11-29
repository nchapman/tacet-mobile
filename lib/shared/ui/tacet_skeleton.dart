import 'package:flutter/widgets.dart';

import '../../core/theme/tacet_theme.dart';

export 'skeletons/detail_skeletons.dart';
export 'skeletons/library_skeletons.dart';

/// Provides a single shared pulsing shimmer [Animation] for all descendant
/// [TacetSkeletonBox] widgets, avoiding per-box [AnimationController] tickers
/// and redundant per-box [RepaintBoundary] GPU layers.
class TacetShimmerScope extends StatefulWidget {
  const TacetShimmerScope({super.key, required this.child});

  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_TacetShimmerInherited>()
        ?.notifier;
  }

  @override
  State<TacetShimmerScope> createState() => _TacetShimmerScopeState();
}

class _TacetShimmerScopeState extends State<TacetShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _TacetShimmerInherited(notifier: _controller, child: widget.child),
    );
  }
}

class _TacetShimmerInherited extends InheritedNotifier<Animation<double>> {
  const _TacetShimmerInherited({required super.notifier, required super.child});
}

/// Subtle dark-mode pulsing shimmer placeholder matching Tacet's surface
/// tokens (`white/[0.04]` → `white/[0.085]`). Shares the ancestor
/// [TacetShimmerScope] ticker when present, or renders a quiet static dark
/// surface when used standalone (e.g., inside scrolling cover placeholders).
class TacetSkeletonBox extends StatelessWidget {
  const TacetSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = TacetRadius.md,
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double? height;
  final double borderRadius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final animation = TacetShimmerScope.maybeOf(context);
    final alpha = animation == null
        ? 0.055
        : 0.04 + 0.045 * Curves.easeInOut.transform(animation.value);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Color.fromRGBO(255, 255, 255, alpha),
        shape: shape,
        borderRadius: shape == BoxShape.circle
            ? null
            : BorderRadius.circular(borderRadius),
      ),
    );
  }
}
