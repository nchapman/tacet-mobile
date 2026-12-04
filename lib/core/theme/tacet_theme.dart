import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show
        ColorScheme,
        PageTransitionsTheme,
        PredictiveBackPageTransitionsBuilder,
        ThemeData,
        ZoomPageTransitionsBuilder;

/// Tacet design tokens mirroring `web/src/styles/global.css`.
abstract final class TacetColors {
  static const Color background = Color(0xFF09090B);
  static const Color card = Color(0xFF111114);
  static const Color popover = Color(0xFF141418);
  static const Color sidebarBg = Color(0x4D000000); // bg-black/30

  static const Color foreground = Color(0xF0FFFFFF); // rgba(255,255,255,0.94)
  static const Color mutedForeground = Color(
    0x9EFFFFFF,
  ); // rgba(255,255,255,0.62)
  // white/50: 5.3:1 on `background`, so the most de-emphasized text still
  // clears WCAG AA (white/45 sat at 4.4:1).
  static const Color subtleForeground = Color(0x80FFFFFF);

  static const Color primary = Color(0xFFFFFFFF);
  static const Color primaryForeground = Color(0xFF09090B);

  static const Color secondary = Color(0x14FFFFFF); // white/8
  static const Color secondaryForeground = Color(0xE0FFFFFF); // white/88
  static const Color muted = Color(0x0FFFFFFF); // white/6
  static const Color accent = Color(0x1AFFFFFF); // white/10
  static const Color navActive = Color(0x17FFFFFF); // white/9

  static const Color border = Color(0x14FFFFFF); // white/8
  static const Color borderSubtle = Color(0x12FFFFFF); // white/7
  static const Color borderStrong = Color(0x24FFFFFF); // white/14
  static const Color input = Color(0x1AFFFFFF); // white/10
  static const Color ring = Color(0x40FFFFFF); // white/25

  static const Color destructive = Color(0xFFEF4444);
  static const Color destructiveForeground = Color(0xFFFFFFFF);
  static const Color emerald = Color(0xFF34D399);
  static const Color sky = Color(0xFF38BDF8);
  static const Color amber = Color(0xFFFBBF24);
  static const Color violet = Color(0xFFA78BFA);
}

abstract final class TacetRadius {
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;
  static const double xxl = 20;
}

class TacetTheme {
  static const String fontFamily = 'Geist';
  static const String monoFontFamily = 'GeistMono';

  /// Builds the Tacet dark theme using the bundled Geist font family.
  static ThemeData dark() {
    final textTheme = ThemeData.dark().textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: TacetColors.foreground,
      displayColor: TacetColors.foreground,
    );

    const colorScheme = ColorScheme.dark(
      brightness: Brightness.dark,
      primary: TacetColors.primary,
      onPrimary: TacetColors.primaryForeground,
      secondary: TacetColors.secondary,
      onSecondary: TacetColors.secondaryForeground,
      surface: TacetColors.card,
      onSurface: TacetColors.foreground,
      error: TacetColors.destructive,
      onError: TacetColors.destructiveForeground,
      outline: TacetColors.border,
      outlineVariant: TacetColors.borderSubtle,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      canvasColor: TacetColors.background,
      // Transparent transition scrims so TacetShell's AmbientBackdrop remains
      // continuously visible beneath transparent tab screens instead of being
      // covered by colorScheme.surface and snapping back on the final frame.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(
            fallbackColor: Color(0x00000000),
          ),
          TargetPlatform.windows: const ZoomPageTransitionsBuilder(
            backgroundColor: Color(0x00000000),
          ),
          TargetPlatform.linux: const ZoomPageTransitionsBuilder(
            backgroundColor: Color(0x00000000),
          ),
        },
      ),
      textTheme: textTheme,
    );
  }

  static TextStyle mono({
    double fontSize = 12,
    Color color = TacetColors.mutedForeground,
    FontWeight fontWeight = FontWeight.w400,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
