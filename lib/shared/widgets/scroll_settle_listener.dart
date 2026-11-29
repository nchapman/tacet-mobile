import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Invokes [onSettled] after a scrollable child finishes scrolling and remains
/// idle for [dwellDuration] (default 250ms).
///
/// Any new [ScrollStartNotification] immediately cancels the pending timer so
/// fast flings trigger zero prefetch work.
class ScrollSettleListener extends StatefulWidget {
  const ScrollSettleListener({
    super.key,
    required this.onSettled,
    required this.child,
    this.dwellDuration = const Duration(milliseconds: 250),
  });

  final void Function(ScrollMetrics metrics) onSettled;
  final Widget child;
  final Duration dwellDuration;

  @override
  State<ScrollSettleListener> createState() => _ScrollSettleListenerState();
}

class _ScrollSettleListenerState extends State<ScrollSettleListener> {
  Timer? _dwellTimer;

  @override
  void dispose() {
    _dwellTimer?.cancel();
    super.dispose();
  }

  bool _handleNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _dwellTimer?.cancel();
      _dwellTimer = null;
    } else if (notification is ScrollEndNotification) {
      _dwellTimer?.cancel();
      final metrics = notification.metrics;
      _dwellTimer = Timer(widget.dwellDuration, () {
        if (!mounted) return;
        widget.onSettled(metrics);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _handleNotification,
      child: widget.child,
    );
  }
}
