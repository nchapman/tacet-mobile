import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

/// Compact pill track shared by source and similarity filters.
class TacetSegmentedControl<T extends Object> extends StatelessWidget {
  const TacetSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.compact = false,
  });

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String semanticLabel;
  final bool compact;

  static SegmentedControlStyler _style(bool compact) => SegmentedControlStyler()
      .padding(.all(compact ? 2 : 3))
      .color(const Color(0x0AFFFFFF))
      .border(.color(TacetTokens.border()).width(1))
      .borderRadius(.all(TacetTokens.radiusPill()))
      .item(
        SegmentedControlItemStyler()
            .padding(
              .symmetric(
                horizontal: compact ? 10 : 12,
                vertical: compact ? 4 : 5,
              ),
            )
            .borderRadius(.all(TacetTokens.radiusPill()))
            .label(
              TextStyler()
                  .fontSize(compact ? 11.5 : 12.5)
                  .fontWeight(compact ? FontWeight.w400 : FontWeight.w500)
                  .color(TacetTokens.mutedForeground()),
            )
            .onFocused(.color(TacetTokens.accent()))
            .onSelected(
              SegmentedControlItemStyler()
                  .color(const Color(0x24FFFFFF))
                  .label(
                    TextStyler()
                        .color(TacetTokens.foreground())
                        .fontWeight(
                          compact ? FontWeight.w600 : FontWeight.w500,
                        ),
                  ),
            ),
      );

  static final _regular = _style(false);
  static final _compact = _style(true);

  @override
  Widget build(BuildContext context) => RemixSegmentedControl<T>(
    items: [
      for (final (id, label) in options)
        RemixSegmentedControlItem(value: id, label: label),
    ],
    selectedValue: options.any((entry) => entry.$1 == value) ? value : null,
    onChanged: onChanged,
    semanticLabel: semanticLabel,
    style: compact ? _compact : _regular,
  );
}
