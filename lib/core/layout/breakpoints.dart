import 'package:flutter/widgets.dart';

/// Responsive breakpoints aligned with the Tacet React app (`sm`, `md`, `lg`, `xl`).
abstract final class TacetBreakpoints {
  /// Tablet / expanded sidebar threshold (768dp covers iPad/Air/Pro in both
  /// portrait and landscape as well as Android tablets).
  static const double tablet = 768;

  /// Wide tablet / desktop threshold where the right queue drawer fits comfortably.
  static const double wide = 1180;

  /// Tailwind `sm` (640px): below this the layout is treated as a phone and
  /// secondary metadata is dropped to avoid orphaned leading-dot wraps
  /// (web `11ad22a`).
  static const double sm = 640;

  static bool isSmUp(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= sm;

  /// Max readable content width (`max-w-7xl` = 1280px).
  static const double maxContentWidth = 1280;

  /// Sidebar width (`w-60` = 240px).
  static const double sidebarWidth = 240;

  /// Right queue drawer width (`w-80` = 320px).
  static const double queueDrawerWidth = 320;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wide;

  /// Responsive album grid column count mirroring `grid-cols-2 sm:3 md:4 xl:6`.
  static int albumGridColumns(double width) {
    if (width >= 1200) return 6;
    if (width >= 900) return 5;
    if (width >= 680) return 4;
    if (width >= 480) return 3;
    return 2;
  }

  /// Responsive horizontal page padding (`px-4 sm:px-8`).
  static double pageHorizontalPadding(double width) => width >= 640 ? 28 : 16;
}
