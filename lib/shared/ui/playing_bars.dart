import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/theme/tacet_theme.dart';

/// Port of `web/src/components/ui/PlayingBars.tsx`: 4 animated emerald
/// equalizer bars indicating the currently playing track or active zone.
class PlayingBars extends StatefulWidget {
  const PlayingBars({
    super.key,
    this.height = 14,
    this.color = TacetColors.emerald,
  });

  final double height;
  final Color color;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Semantics(
        label: 'Playing',
        child: CustomPaint(
          size: Size(14, widget.height),
          painter: _PlayingBarsPainter(
            animation: _controller,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _PlayingBarsPainter extends CustomPainter {
  _PlayingBarsPainter({required this.animation, required this.color})
    : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  static const _phases = <double>[0.0, 1.4, 2.7, 4.1];
  static const _speeds = <double>[2.1, 1.65, 2.35, 1.85];

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value * 2 * math.pi;
    final paint = Paint()..color = color;
    const barWidth = 2.0;
    const gap = 2.0;
    const radius = Radius.circular(999);

    for (var i = 0; i < 4; i++) {
      final h =
          size.height *
          (0.28 + 0.72 * (0.5 + 0.5 * math.sin(t * _speeds[i] + _phases[i])));
      final x = i * (barWidth + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, barWidth, h),
          radius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PlayingBarsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.animation != animation;
}
