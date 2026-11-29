import 'package:flutter/widgets.dart';

import '../../core/theme/tacet_theme.dart';

export 'skeletons/detail_skeletons.dart';
export 'skeletons/library_skeletons.dart';

/// Provides a single compositor-driven pulsing shimmer for all descendant
/// [TacetSkeletonBox] widgets via [FadeTransition], avoiding per-box
/// [AnimationController] tickers and per-frame widget rebuilds.
class TacetShimmerScope extends StatefulWidget {
  const TacetShimmerScope({super.key, required this.child});

  final Widget child;

  @override
  State<TacetShimmerScope> createState() => _TacetShimmerScopeState();
}

class _TacetShimmerScopeState extends State<TacetShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.47,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: FadeTransition(opacity: _opacity, child: widget.child),
    );
  }
}

/// Subtle dark-mode pulsing shimmer placeholder matching Tacet's surface
/// tokens (`white/[0.04]` → `white/[0.085]`). Pulses via ancestor
/// [TacetShimmerScope]'s compositor [FadeTransition], or renders a quiet
/// static dark surface when used standalone.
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
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0x16FFFFFF),
        shape: shape,
        borderRadius: shape == BoxShape.circle
            ? null
            : BorderRadius.circular(borderRadius),
      ),
    );
  }
}
