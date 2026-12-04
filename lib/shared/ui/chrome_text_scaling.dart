import 'package:flutter/widgets.dart';

/// Keeps shell chrome (nav bar, player bars, sheets) usable at large system
/// text sizes: their text scales up to [maxScaleFactor] and no further, so
/// fixed-height bars do not overflow or push content off screen. Page content
/// keeps scaling with the user's setting.
class ChromeTextScaling extends StatelessWidget {
  const ChromeTextScaling({super.key, required this.child});

  /// The largest text size chrome renders at, relative to the default.
  static const double maxScaleFactor = 1.3;

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: maxScaleFactor,
    child: child,
  );
}
