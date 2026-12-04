import 'dart:async';

import 'package:flutter/widgets.dart';

import 'tacet_primitives.dart';

/// Pull-to-refresh for an existing vertical scroll view.
class TacetRefresh extends StatefulWidget {
  const TacetRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<TacetRefresh> createState() => _TacetRefreshState();
}

class _TacetRefreshState extends State<TacetRefresh> {
  static const _threshold = 72.0;
  final _pointers = <int>{};
  double? _startY;
  double _pull = 0;
  bool _refreshing = false;

  void _resetPull() {
    _startY = null;
    if (_pull != 0) setState(() => _pull = 0);
  }

  bool _onScroll(ScrollNotification notification) {
    if (_refreshing ||
        _pointers.length != 1 ||
        notification.depth != 0 ||
        notification.metrics.axisDirection != AxisDirection.down) {
      return false;
    }
    final atTop = notification.metrics.extentBefore == 0;
    if (notification is ScrollStartNotification) {
      _resetPull();
      if (atTop) _startY = notification.dragDetails?.globalPosition.dy;
    } else if (_startY != null) {
      // Clamping rejects the delta (overscroll); bouncing applies it (update).
      final details = switch (notification) {
        ScrollUpdateNotification() => notification.dragDetails,
        OverscrollNotification() => notification.dragDetails,
        _ => null,
      };
      if (!atTop || notification is ScrollEndNotification) {
        _resetPull();
      } else if (details != null) {
        final pull = (details.globalPosition.dy - _startY!).clamp(
          0.0,
          _threshold,
        );
        if (pull != _pull) setState(() => _pull = pull);
      }
    }
    return false;
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return Listener(
      // ScrollEnd can be delayed until a bounce settles and does not reliably
      // distinguish a canceled drag. Observe release without competing for it.
      onPointerDown: (event) {
        _pointers.add(event.pointer);
        if (_pointers.length > 1) _resetPull();
      },
      onPointerCancel: (event) {
        _pointers.remove(event.pointer);
        _resetPull();
      },
      onPointerUp: (event) {
        final armed = _pointers.remove(event.pointer) && _pull >= _threshold;
        _resetPull();
        if (armed && !_refreshing) unawaited(_refresh());
      },
      child: Stack(
        fit: StackFit.passthrough,
        alignment: Alignment.topCenter,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ScrollConfiguration(
              behavior: behavior.copyWith(
                physics: AlwaysScrollableScrollPhysics(
                  parent: behavior.getScrollPhysics(context),
                ),
              ),
              child: widget.child,
            ),
          ),
          if (_pull > 0 || _refreshing)
            Positioned(
              top: 12,
              child: IgnorePointer(
                child: Opacity(
                  opacity: _refreshing ? 1 : _pull / _threshold,
                  child: Semantics(
                    excludeSemantics: true,
                    label: _refreshing
                        ? 'Refreshing'
                        : _pull >= _threshold
                        ? 'Release to refresh'
                        : 'Pull to refresh',
                    child: const TacetSpinner(color: Color(0xFFFFFFFF)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
