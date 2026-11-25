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

  static const _phases = <double>[0.0, 1.4, 2.7, 4.1];
  static const _speeds = <double>[2.1, 1.65, 2.35, 1.85];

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
        child: SizedBox(
          height: widget.height,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, _) {
              final t = _controller.value * 2 * math.pi;
              return Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Container(
                      width: 2,
                      height:
                          widget.height *
                          (0.28 +
                              0.72 *
                                  (0.5 +
                                      0.5 *
                                          math.sin(
                                            t * _speeds[i] + _phases[i],
                                          ))),
                      decoration: BoxDecoration(
                        color: widget.color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
