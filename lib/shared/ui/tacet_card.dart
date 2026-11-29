// dart format off
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Reusable Tacet card surface built on [RemixCard] and [TacetTokens].
class TacetCard extends StatelessWidget {
  const TacetCard({
    super.key,
    required this.child,
    this.style,
  }) : _glass = false;

  /// Translucent frosted-style card matching `web/src/pages/SettingsPage.tsx`
  /// (`bg-white/[0.03] border-white/[0.07] rounded-2xl`).
  const TacetCard.glass({
    super.key,
    required this.child,
    this.style,
  }) : _glass = true;

  final Widget child;
  final CardStyler? style;
  final bool _glass;

  static final _surfaceStyle = CardStyler()
      .color(TacetTokens.card())
      .borderRadius(.all(TacetTokens.radiusLg()))
      .border(.color(TacetTokens.border()).width(1))
      .padding(.all(TacetTokens.spaceLg()));

  static final _glassStyle = CardStyler()
      .color(const Color(0x08FFFFFF))
      .borderRadius(.all(TacetTokens.radiusXl()))
      .border(.color(TacetTokens.borderSubtle()).width(1))
      .padding(.all(18));

  @override
  Widget build(BuildContext context) {
    final base = _glass ? _glassStyle : _surfaceStyle;
    return RemixCard(
      style: style != null ? base.merge(style!) : base,
      child: child,
    );
  }
}

/// Tinted rounded icon container used in Settings and section cards.
class TacetIconBadge extends StatelessWidget {
  const TacetIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 36,
    this.iconSize = 18,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Icon(icon, size: iconSize, color: color),
    );
  }
}
