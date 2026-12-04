// dart format off
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

enum _TacetButtonVariant {
  primary,
  secondary,
  outline,
  subtle,
  ghost,
  destructive,
}

/// Reusable Tacet button built on [RemixButton], porting the exact variants
/// and press motion from `web/src/components/ui/button.tsx`.
class TacetButton extends StatelessWidget {
  const TacetButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.primary;

  const TacetButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.secondary;

  const TacetButton.outline({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.outline;

  const TacetButton.subtle({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.subtle;

  const TacetButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.ghost;

  const TacetButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.enabled = true,
    this.compact = false,
    this.pill = false,
    this.style,
  }) : _variant = _TacetButtonVariant.destructive;

  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool loading;
  final bool enabled;
  final bool compact;
  final bool pill;
  final ButtonStyler? style;
  final _TacetButtonVariant _variant;

  static final _base = ButtonStyler()
      .spacing(8)
      .borderRadius(.all(TacetTokens.radiusMd()))
      .label(TextStyler().maxLines(1).overflow(.ellipsis))
      .labelFontSize(13.5)
      .labelFontWeight(.w500)
      .iconSize(15)
      .onPressed(.scale(0.98))
      .animate(.easeOut(const Duration(milliseconds: 140)));

  static final _primary = _base
      .color(TacetTokens.primary())
      .labelColor(TacetTokens.primaryForeground())
      .labelFontWeight(.w600)
      .iconColor(TacetTokens.primaryForeground())
      .spinner(
        SpinnerStyler(
          size: 16,
          strokeWidth: 2,
          indicatorColor: const Color(0xFF09090B),
        ),
      )
      .onHovered(.color(const Color(0xE6FFFFFF)));

  static final _secondary = _base
      .color(const Color(0x12FFFFFF)) // white/[0.07]
      .border(.color(TacetTokens.border()).width(1))
      .labelColor(TacetTokens.foreground())
      .iconColor(TacetTokens.foreground())
      .spinner(
        SpinnerStyler(
          size: 16,
          strokeWidth: 2,
          indicatorColor: const Color(0xFFF4F4F5),
        ),
      )
      .onHovered(.color(const Color(0x1FFFFFFF))); // white/[0.12]

  static final _outline = _base
      .color(const Color(0x00000000))
      .border(.color(const Color(0x1FFFFFFF)).width(1)) // white/[0.12]
      .labelColor(TacetTokens.foreground())
      .iconColor(TacetTokens.foreground())
      .spinner(
        SpinnerStyler(
          size: 16,
          strokeWidth: 2,
          indicatorColor: const Color(0xFFF4F4F5),
        ),
      )
      .onHovered(.color(const Color(0x12FFFFFF)));

  static final _subtle = _base
      .color(const Color(0x0AFFFFFF)) // white/[0.04]
      .border(.color(TacetTokens.borderSubtle()).width(1))
      .labelColor(TacetTokens.secondaryForeground())
      .iconColor(TacetTokens.secondaryForeground())
      .spinner(
        SpinnerStyler(
          size: 15,
          strokeWidth: 2,
          indicatorColor: const Color(0xFFE4E4E7),
        ),
      )
      .labelFontSize(13)
      .iconSize(14)
      .onHovered(.color(const Color(0x17FFFFFF))); // white/[0.09]

  static final _ghost = _base
      .color(const Color(0x00000000))
      .labelColor(TacetTokens.mutedForeground())
      .iconColor(TacetTokens.mutedForeground())
      .spinner(
        SpinnerStyler(
          size: 15,
          strokeWidth: 2,
          indicatorColor: const Color(0xFFA1A1AA),
        ),
      )
      .onHovered(
        ButtonStyler()
            .color(const Color(0x12FFFFFF))
            .labelColor(TacetTokens.foreground())
            .iconColor(TacetTokens.foreground()),
      );

  static final _destructive = _base
      .color(const Color(0x26EF4444)) // destructive/15
      .border(.color(const Color(0x40EF4444)).width(1)) // red-500/25
      .labelColor(const Color(0xFFF87171)) // red-400
      .iconColor(const Color(0xFFF87171))
      .spinner(
        SpinnerStyler(
          size: 16,
          strokeWidth: 2,
          indicatorColor: const Color(0xFFF87171),
        ),
      )
      .onHovered(.color(const Color(0x40EF4444)));

  static final Map<(_TacetButtonVariant, bool, bool), ButtonStyler>
      _resolvedCache = <(_TacetButtonVariant, bool, bool), ButtonStyler>{};

  static ButtonStyler _cachedStyle(
    _TacetButtonVariant variant, {
    required bool compact,
    required bool pill,
  }) {
    return _resolvedCache.putIfAbsent((variant, compact, pill), () {
      var resolved = switch (variant) {
        _TacetButtonVariant.primary => _primary,
        _TacetButtonVariant.secondary => _secondary,
        _TacetButtonVariant.outline => _outline,
        _TacetButtonVariant.subtle => _subtle,
        _TacetButtonVariant.ghost => _ghost,
        _TacetButtonVariant.destructive => _destructive,
      };
      resolved = resolved.padding(
        compact
            ? .symmetric(horizontal: 12, vertical: 7)
            : pill
            ? .symmetric(horizontal: 22, vertical: 11)
            : .symmetric(horizontal: 16, vertical: 9),
      );
      if (pill) {
        resolved = resolved.borderRadius(.all(TacetTokens.radiusPill()));
      }
      return resolved;
    });
  }

  @override
  Widget build(BuildContext context) {
    var resolved = _cachedStyle(_variant, compact: compact, pill: pill);
    if (style != null) {
      resolved = resolved.merge(style!);
    }

    final isEnabled = enabled && onPressed != null;
    final button = RemixButton(
      label: label,
      leadingIcon: leadingIcon,
      trailingIcon: trailingIcon,
      loading: loading,
      enabled: isEnabled,
      onPressed: onPressed,
      style: resolved,
    );

    return (isEnabled || loading) ? button : Opacity(opacity: 0.4, child: button);
  }
}

enum _TacetIconButtonVariant { ghost, subtle, primary }

/// Reusable circular icon button built on [RemixIconButton].
class TacetIconButton extends StatelessWidget {
  const TacetIconButton.ghost({
    super.key,
    this.focusNode,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 36,
    this.iconSize = 18,
    this.iconColor,
    this.enabled = true,
    this.loading = false,
    this.style,
  }) : _variant = _TacetIconButtonVariant.ghost;

  const TacetIconButton.subtle({
    super.key,
    this.focusNode,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 36,
    this.iconSize = 16,
    this.iconColor,
    this.enabled = true,
    this.loading = false,
    this.style,
  }) : _variant = _TacetIconButtonVariant.subtle;

  const TacetIconButton.primary({
    super.key,
    this.focusNode,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 44,
    this.iconSize = 20,
    this.iconColor,
    this.enabled = true,
    this.loading = false,
    this.style,
  }) : _variant = _TacetIconButtonVariant.primary;

  final IconData icon;
  final FocusNode? focusNode;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final bool enabled;
  /// Swaps the icon for a spinner and ignores presses while busy.
  final bool loading;
  final IconButtonStyler? style;
  final _TacetIconButtonVariant _variant;

  static final _baseGhost = IconButtonStyler()
      .size(36, 36)
      .iconSize(18)
      .borderRadius(.all(TacetTokens.radiusPill()))
      .color(const Color(0x00000000))
      .iconColor(TacetTokens.foreground())
      .onHovered(.color(const Color(0x12FFFFFF)))
      .onPressed(.scale(0.94))
      .animate(.easeOut(const Duration(milliseconds: 120)));

  static final _baseSubtle = IconButtonStyler()
      .size(36, 36)
      .iconSize(16)
      .borderRadius(.all(TacetTokens.radiusPill()))
      .color(const Color(0x12FFFFFF))
      .border(.color(TacetTokens.border()).width(1))
      .iconColor(TacetTokens.foreground())
      .onHovered(.color(const Color(0x1FFFFFFF)))
      .onPressed(.scale(0.94))
      .animate(.easeOut(const Duration(milliseconds: 120)));

  static final _basePrimary = IconButtonStyler()
      .size(44, 44)
      .iconSize(20)
      .borderRadius(.all(TacetTokens.radiusPill()))
      .color(TacetTokens.primary())
      .iconColor(TacetTokens.primaryForeground())
      .onHovered(.color(const Color(0xE6FFFFFF)))
      .onPressed(.scale(0.94))
      .animate(.easeOut(const Duration(milliseconds: 120)));

  @override
  Widget build(BuildContext context) {
    final (base, defaultSize, defaultIconSize) = switch (_variant) {
      _TacetIconButtonVariant.ghost => (_baseGhost, 36.0, 18.0),
      _TacetIconButtonVariant.subtle => (_baseSubtle, 36.0, 16.0),
      _TacetIconButtonVariant.primary => (_basePrimary, 44.0, 20.0),
    };

    var resolved = base;
    if (size != defaultSize) resolved = resolved.size(size, size);
    if (iconSize != defaultIconSize) resolved = resolved.iconSize(iconSize);
    if (iconColor != null) resolved = resolved.iconColor(iconColor!);

    if (style != null) {
      resolved = resolved.merge(style!);
    }

    final isEnabled = enabled && onPressed != null;
    final button = RemixIconButton(
      focusNode: focusNode,
      icon: icon,
      semanticLabel: semanticLabel,
      enabled: isEnabled,
      loading: loading,
      onPressed: onPressed,
      style: resolved,
    );

    // A busy button shows its spinner at full strength, like TacetButton.
    final Widget visual = (isEnabled || loading)
        ? button
        : Opacity(opacity: 0.4, child: button);

    // 36dp circles stay 36dp on screen but meet the 44dp touch-target
    // guidance: taps in the ring around them count as hits.
    const target = 44.0;
    return size >= target
        ? visual
        : _MinTapTarget(padding: (target - size) / 2, child: visual);
  }
}

/// Keeps its child's layout size but also hit-tests a [padding]-wide ring
/// around it, forwarding a position inside the child so its own tap handling
/// runs unchanged. Hit testing starts at the parent, so the ring is effective
/// wherever the parent leaves room (bars do; a 36dp-tall row clips it).
class _MinTapTarget extends SingleChildRenderObjectWidget {
  const _MinTapTarget({required this.padding, required super.child});

  final double padding;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMinTapTarget(padding);
}

class _RenderMinTapTarget extends RenderProxyBox {
  _RenderMinTapTarget(this.padding);

  final double padding;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final inRing =
        position.dx >= -padding &&
        position.dx <= size.width + padding &&
        position.dy >= -padding &&
        position.dy <= size.height + padding;
    if (!inRing) return false;
    // Size.contains is half-open, so clamp just inside the far edges or the
    // right/bottom ring would be forwarded to a point the child rejects.
    final inside = Offset(
      position.dx.clamp(0.0, size.width - precisionErrorTolerance),
      position.dy.clamp(0.0, size.height - precisionErrorTolerance),
    );
    return result.addWithPaintOffset(
      offset: Offset.zero,
      position: inside,
      hitTest: (result, transformed) =>
          child!.hitTest(result, position: transformed),
    );
  }
}
