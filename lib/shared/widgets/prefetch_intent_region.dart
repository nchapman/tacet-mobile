import 'dart:async';

import 'package:flutter/widgets.dart';

/// Fires [onIntent] when the user shows tap or hover intent on [child] without
/// firing on scroll drags.
///
/// On touch pointer-down, waits [tapDelay] (default 65ms) and cancels if the
/// pointer moves more than 8 logical pixels (a scroll drag) or cancels.
/// On mouse hover, waits [hoverDelay] (default 120ms) and cancels on exit.
class PrefetchIntentRegion extends StatefulWidget {
  const PrefetchIntentRegion({
    super.key,
    required this.onIntent,
    required this.child,
    this.tapDelay = const Duration(milliseconds: 65),
    this.hoverDelay = const Duration(milliseconds: 120),
  });

  final VoidCallback onIntent;
  final Widget child;
  final Duration tapDelay;
  final Duration hoverDelay;

  @override
  State<PrefetchIntentRegion> createState() => _PrefetchIntentRegionState();
}

class _PrefetchIntentRegionState extends State<PrefetchIntentRegion> {
  static const double _dragSlopSq = 8.0 * 8.0;

  Timer? _timer;
  Offset? _downPosition;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _downPosition = null;
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      if (mounted) widget.onIntent();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _schedule(widget.hoverDelay),
      onExit: (_) => _cancel(),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (ev) {
          _downPosition = ev.position;
          _schedule(widget.tapDelay);
        },
        onPointerMove: (ev) {
          final start = _downPosition;
          if (start != null &&
              (ev.position - start).distanceSquared > _dragSlopSq) {
            _cancel();
          }
        },
        onPointerCancel: (_) => _cancel(),
        onPointerUp: (_) {
          // If the user completed a quick tap (< tapDelay) without dragging,
          // fire intent immediately so the route transition still gets a head start.
          if (_timer != null && _downPosition != null) {
            _cancel();
            widget.onIntent();
          } else {
            _downPosition = null;
          }
        },
        child: widget.child,
      ),
    );
  }
}
