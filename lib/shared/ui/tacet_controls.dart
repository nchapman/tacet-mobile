// dart format off
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Tacet toggle switch built on [RemixSwitch], matching
/// `web/src/components/ui/switch.tsx` (`white` active track + dark thumb).
class TacetSwitch extends StatelessWidget {
  const TacetSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;
  final String? semanticLabel;

  static final _style = SwitchStyler(
        thumb: BoxStyler()
            .size(16, 16)
            .borderRadius(.all(TacetTokens.radiusPill()))
            .color(const Color(0xE6FFFFFF)),
      )
      .size(40, 22)
      .padding(.all(2))
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(const Color(0x1AFFFFFF)).width(1))
      .trackColor(const Color(0x26FFFFFF)) // white/15
      .onSelected(
        SwitchStyler(
          thumb: BoxStyler()
              .size(16, 16)
              .borderRadius(.all(TacetTokens.radiusPill()))
              .color(const Color(0xFF09090B)),
        ).trackColor(TacetTokens.primary()),
      )
      .animate(.easeOut(const Duration(milliseconds: 160)));

  @override
  Widget build(BuildContext context) {
    final isEnabled = enabled && onChanged != null;
    final sw = RemixSwitch(
      selected: value,
      enabled: isEnabled,
      minimumTapTargetSize: const Size(48, 44),
      semanticLabel: semanticLabel ?? 'Toggle',
      onChanged: onChanged,
      style: _style,
    );
    return isEnabled ? sw : Opacity(opacity: 0.45, child: sw);
  }
}

/// Tacet scrubber / volume slider built on [RemixSlider], matching
/// `web/src/components/ui/slider.tsx` (`h-1 bg-white/14`, range `white/85`).
class TacetSlider extends StatelessWidget {
  const TacetSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.enabled = true,
    this.compact = false,
    this.semanticLabel,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final bool enabled;
  final bool compact;
  final String? semanticLabel;

  static final _regularStyle =
      SliderStyler(
            track: BoxStyler().borderRadius(
              BorderRadiusGeometryMix.circular(999),
            ),
            range: BoxStyler().borderRadius(
              BorderRadiusGeometryMix.circular(999),
            ),
            thumb: BoxStyler()
                .size(14, 14)
                .color(TacetTokens.primary())
                .borderRadius(BorderRadiusGeometryMix.circular(999))
                .shadow(
                  BoxShadowMix(
                    color: const Color(0x66000000),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ),
          )
          .trackThickness(4)
          .rangeThickness(4)
          .trackColor(const Color(0x24FFFFFF)) // white/[0.14]
          .rangeColor(const Color(0xD9FFFFFF)); // white/85

  static final _compactStyle =
      SliderStyler(
            track: BoxStyler().borderRadius(
              BorderRadiusGeometryMix.circular(999),
            ),
            range: BoxStyler().borderRadius(
              BorderRadiusGeometryMix.circular(999),
            ),
            thumb: BoxStyler()
                .size(12, 12)
                .color(TacetTokens.primary())
                .borderRadius(BorderRadiusGeometryMix.circular(999))
                .shadow(
                  BoxShadowMix(
                    color: const Color(0x55000000),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ),
          )
          .trackThickness(3)
          .rangeThickness(3)
          .trackColor(const Color(0x24FFFFFF))
          .rangeColor(const Color(0xD9FFFFFF));

  @override
  Widget build(BuildContext context) {
    final safeMax = max > min ? max : min + 1;
    final clamped = value.clamp(min, safeMax);
    final isEnabled = enabled && onChanged != null;

    final slider = ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 28 : 40),
      child: RemixSlider(
        value: clamped,
        min: min,
        max: safeMax,
        enabled: isEnabled,
        semanticLabel: semanticLabel,
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
        style: compact ? _compactStyle : _regularStyle,
      ),
    );
    return isEnabled ? slider : Opacity(opacity: 0.45, child: slider);
  }
}

/// Tacet linear progress bar built on [RemixProgress].
class TacetProgress extends StatelessWidget {
  const TacetProgress({
    super.key,
    required this.value,
    this.height = 2,
    this.indicatorColor,
  });

  final double value;
  final double height;
  final Color? indicatorColor;

  static final _defaultStyle = ProgressStyler()
      .height(2)
      .trackColor(const Color(0x00000000))
      .indicatorColor(TacetTokens.emerald());

  @override
  Widget build(BuildContext context) {
    final style = (height == 2 && indicatorColor == null)
        ? _defaultStyle
        : ProgressStyler()
              .height(height)
              .trackColor(const Color(0x00000000))
              .indicatorColor(indicatorColor ?? TacetTokens.emerald());
    return RemixProgress(
      value: value.clamp(0.0, 1.0),
      style: style,
    );
  }
}

/// Subtle hairline divider built on [RemixDivider].
class TacetDivider extends StatelessWidget {
  const TacetDivider({super.key, this.verticalMargin = 0});

  final double verticalMargin;

  static final _baseStyle = DividerStyler()
      .thickness(1)
      .color(TacetTokens.border());

  @override
  Widget build(BuildContext context) {
    final style = verticalMargin > 0
        ? _baseStyle.margin(.symmetric(vertical: verticalMargin))
        : _baseStyle;
    return RemixDivider(style: style);
  }
}

/// Tacet text input field built on [RemixTextField], matching
/// `web/src/components/ui/input.tsx`.
class TacetTextField extends StatelessWidget {
  const TacetTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.leading,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final Widget? leading;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;

  static final _style = TextFieldStyler()
      .color(const Color(0x0DFFFFFF)) // white/[0.05]
      .borderRadius(.all(TacetTokens.radiusMd()))
      .border(.color(const Color(0x17FFFFFF)).width(1)) // white/[0.09]
      .padding(.symmetric(horizontal: 12, vertical: 10))
      .spacing(8)
      .textColor(TacetTokens.foreground())
      .hintColor(const Color(0x70FFFFFF))
      .onFocused(
        TextFieldStyler()
            .color(const Color(0x14FFFFFF)) // white/[0.08]
            .border(.color(TacetTokens.ring()).width(1)),
      )
      .animate(.easeOut(const Duration(milliseconds: 140)));

  @override
  Widget build(BuildContext context) {
    final field = RemixTextField(
      controller: controller,
      focusNode: focusNode,
      hintText: hintText,
      leading: leading,
      trailing: trailing,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: obscureText,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      style: _style,
    );
    return enabled ? field : Opacity(opacity: 0.55, child: field);
  }
}
