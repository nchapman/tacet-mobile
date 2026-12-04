import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_theme.dart';

/// A bottom-aligned modal. The route owns the barrier, focus traversal and
/// typed result; the surface owns sizing and direct-manipulation gestures.
Future<T?> showTacetSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool enableDrag = true,
  double maxWidth = 640,
  Color? backgroundColor,
  ShapeBorder? shape,
}) => showRemixDialog<T>(
  context: context,
  useRootNavigator: useRootNavigator,
  barrierLabel: 'Dismiss sheet',
  transitionDuration: const Duration(milliseconds: 240),
  transitionBuilder: (_, _, _, child) => child,
  builder: (ctx) {
    final animation = ModalRoute.of(ctx)!.animation!;
    final decoration = ShapeDecoration(
      color: backgroundColor ?? TacetColors.popover,
      shape:
          shape ??
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(TacetRadius.xxl),
            ),
          ),
    );
    Widget sheet = DecoratedBox(
      decoration: decoration,
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: decoration.shape),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: TacetTheme.fontFamily,
            fontSize: 14,
            color: TacetColors.foreground,
          ),
          child: Builder(builder: builder),
        ),
      ),
    );
    if (enableDrag) sheet = _SheetDrag(child: sheet);
    final surface = Semantics(
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Sheet',
      child: sheet,
    );
    final page = LayoutBuilder(
      builder: (_, constraints) => Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: math.min(maxWidth, constraints.maxWidth),
            maxWidth: math.min(maxWidth, constraints.maxWidth),
            maxHeight:
                constraints.maxHeight * (isScrollControlled ? 1 : 9 / 16),
          ),
          child: SlideTransition(
            position: animation
                .drive(CurveTween(curve: Curves.easeOutCubic))
                .drive(Tween(begin: const Offset(0, 1), end: Offset.zero)),
            child: surface,
          ),
        ),
      ),
    );
    final media = MediaQuery.of(ctx);
    final unobscured = media.removeViewInsets(
      removeLeft: true,
      removeTop: true,
      removeRight: true,
      removeBottom: true,
    );
    return Padding(
      padding: media.viewInsets,
      child: MediaQuery(
        data: useSafeArea
            ? unobscured
            : unobscured.removePadding(removeTop: true),
        child: useSafeArea ? SafeArea(bottom: false, child: page) : page,
      ),
    );
  },
);

class _SheetDrag extends StatefulWidget {
  const _SheetDrag({required this.child});
  final Widget child;

  @override
  State<_SheetDrag> createState() => _SheetDragState();
}

class _SheetDragState extends State<_SheetDrag> {
  double _edgePull = 0;

  // A vertical scrollable wins the gesture arena over Dismissible. Honor a
  // deliberate pull past its leading edge, without stealing normal scrolling
  // or overriding DraggableScrollableSheet's own min-extent policy.
  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axisDirection != AxisDirection.down ||
        notification.context
                ?.findAncestorWidgetOfExactType<DraggableScrollableSheet>() !=
            null) {
      return false;
    }
    final metrics = notification.metrics;
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0) {
      _edgePull -= notification.overscroll; // Clamping physics.
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      _edgePull = (metrics.minScrollExtent - metrics.pixels).clamp(
        0.0,
        double.infinity,
      ); // Bouncing physics.
    } else if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _edgePull = 0;
    }
    if (_edgePull > 96 && ModalRoute.isCurrentOf(context) == true) {
      _edgePull = 0;
      Navigator.of(context).maybePop();
    }
    return false;
  }

  @override
  Widget build(
    BuildContext context,
  ) => NotificationListener<DraggableScrollableNotification>(
    onNotification: (notification) {
      if (notification.depth == 0 &&
          notification.shouldCloseOnMinExtent &&
          notification.extent == notification.minExtent &&
          ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).maybePop();
      }
      return false;
    },
    child: Dismissible(
      key: const ValueKey('sheet surface'),
      direction: DismissDirection.down,
      resizeDuration: null,
      confirmDismiss: (_) async {
        // The Navigator (including PopScope), not Dismissible, owns removal.
        if (ModalRoute.isCurrentOf(context) == true) {
          await Navigator.of(context).maybePop();
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      ),
    ),
  );
}
