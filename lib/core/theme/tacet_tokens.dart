import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import 'tacet_theme.dart';

/// Typed Flutter Mix design tokens for Tacet, mirroring
/// `~/Code/tacet/web/src/styles/global.css`.
///
/// Reference these inside Mix/Remix stylers with `$token()` (for colors,
/// radii, spaces) or `$token.mix()` (for text styles), resolved via
/// [TacetMixScope].
abstract final class TacetTokens {
  // Colors — Surfaces
  static const background = ColorToken('tacet.background');
  static const card = ColorToken('tacet.card');
  static const glass = ColorToken('tacet.glass');
  static const popover = ColorToken('tacet.popover');
  static const sidebarBg = ColorToken('tacet.sidebarBg');

  // Colors — Foregrounds
  static const foreground = ColorToken('tacet.foreground');
  static const mutedForeground = ColorToken('tacet.mutedForeground');
  static const subtleForeground = ColorToken('tacet.subtleForeground');

  // Colors — Brand & Interactive
  static const primary = ColorToken('tacet.primary');
  static const primaryForeground = ColorToken('tacet.primaryForeground');
  static const secondary = ColorToken('tacet.secondary');
  static const secondaryForeground = ColorToken('tacet.secondaryForeground');
  static const muted = ColorToken('tacet.muted');
  static const accent = ColorToken('tacet.accent');
  static const navActive = ColorToken('tacet.navActive');

  // Colors — Borders & Inputs
  static const border = ColorToken('tacet.border');
  static const borderSubtle = ColorToken('tacet.borderSubtle');
  static const borderStrong = ColorToken('tacet.borderStrong');
  static const input = ColorToken('tacet.input');
  static const ring = ColorToken('tacet.ring');

  // Colors — Semantic Accents
  static const destructive = ColorToken('tacet.destructive');
  static const destructiveForeground = ColorToken(
    'tacet.destructiveForeground',
  );
  static const emerald = ColorToken('tacet.emerald');
  static const sky = ColorToken('tacet.sky');
  static const amber = ColorToken('tacet.amber');
  static const violet = ColorToken('tacet.violet');

  // Radii
  static const radiusSm = RadiusToken('tacet.radius.sm');
  static const radiusMd = RadiusToken('tacet.radius.md');
  static const radiusLg = RadiusToken('tacet.radius.lg');
  static const radiusXl = RadiusToken('tacet.radius.xl');
  static const radiusPill = RadiusToken('tacet.radius.pill');

  // Spacing
  static const spaceXs = SpaceToken('tacet.space.xs');
  static const spaceSm = SpaceToken('tacet.space.sm');
  static const spaceMd = SpaceToken('tacet.space.md');
  static const spaceLg = SpaceToken('tacet.space.lg');
  static const spaceXl = SpaceToken('tacet.space.xl');

  // Typography
  static const pageTitle = TextStyleToken('tacet.text.pageTitle');
  static const sectionTitle = TextStyleToken('tacet.text.sectionTitle');
  static const cardTitle = TextStyleToken('tacet.text.cardTitle');
  static const body = TextStyleToken('tacet.text.body');
  static const bodyMuted = TextStyleToken('tacet.text.bodyMuted');
  static const label = TextStyleToken('tacet.text.label');
  static const caption = TextStyleToken('tacet.text.caption');
  static const mono = TextStyleToken('tacet.text.mono');
}

/// Supplies all [TacetTokens] to the widget subtree via [MixScope].
class TacetMixScope extends StatelessWidget {
  const TacetMixScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MixScope(
      colors: {
        TacetTokens.background: TacetColors.background,
        TacetTokens.card: TacetColors.card,
        TacetTokens.glass: const Color(0x88141418),
        TacetTokens.popover: TacetColors.popover,
        TacetTokens.sidebarBg: TacetColors.sidebarBg,
        TacetTokens.foreground: TacetColors.foreground,
        TacetTokens.mutedForeground: TacetColors.mutedForeground,
        TacetTokens.subtleForeground: TacetColors.subtleForeground,
        TacetTokens.primary: TacetColors.primary,
        TacetTokens.primaryForeground: TacetColors.primaryForeground,
        TacetTokens.secondary: TacetColors.secondary,
        TacetTokens.secondaryForeground: TacetColors.secondaryForeground,
        TacetTokens.muted: TacetColors.muted,
        TacetTokens.accent: TacetColors.accent,
        TacetTokens.navActive: TacetColors.navActive,
        TacetTokens.border: TacetColors.border,
        TacetTokens.borderSubtle: TacetColors.borderSubtle,
        TacetTokens.borderStrong: TacetColors.borderStrong,
        TacetTokens.input: TacetColors.input,
        TacetTokens.ring: TacetColors.ring,
        TacetTokens.destructive: TacetColors.destructive,
        TacetTokens.destructiveForeground: TacetColors.destructiveForeground,
        TacetTokens.emerald: TacetColors.emerald,
        TacetTokens.sky: TacetColors.sky,
        TacetTokens.amber: TacetColors.amber,
        TacetTokens.violet: TacetColors.violet,
      },
      radii: {
        TacetTokens.radiusSm: const Radius.circular(TacetRadius.sm),
        TacetTokens.radiusMd: const Radius.circular(TacetRadius.md),
        TacetTokens.radiusLg: const Radius.circular(TacetRadius.lg),
        TacetTokens.radiusXl: const Radius.circular(TacetRadius.xl),
        TacetTokens.radiusPill: const Radius.circular(999),
      },
      spaces: {
        TacetTokens.spaceXs: 4,
        TacetTokens.spaceSm: 8,
        TacetTokens.spaceMd: 12,
        TacetTokens.spaceLg: 16,
        TacetTokens.spaceXl: 24,
      },
      textStyles: {
        TacetTokens.pageTitle: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: TacetColors.foreground,
        ),
        TacetTokens.sectionTitle: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.25,
          color: TacetColors.foreground,
        ),
        TacetTokens.cardTitle: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: TacetColors.foreground,
        ),
        TacetTokens.body: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: TacetColors.foreground,
        ),
        TacetTokens.bodyMuted: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: TacetColors.mutedForeground,
        ),
        TacetTokens.label: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: TacetColors.foreground,
        ),
        TacetTokens.caption: const TextStyle(
          fontFamily: TacetTheme.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: TacetColors.mutedForeground,
        ),
        TacetTokens.mono: const TextStyle(
          fontFamily: TacetTheme.monoFontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: TacetColors.mutedForeground,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      },
      child: child,
    );
  }
}
