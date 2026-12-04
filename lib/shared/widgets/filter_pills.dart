import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';
import '../ui/tacet_segmented_control.dart';

/// Segmented source filter pill (`All` / `Local` / `Qobuz`) shared across
/// library views.
class SourceSegmentedPill extends StatelessWidget {
  const SourceSegmentedPill({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = <(String, String)>[
    ('all', 'All'),
    ('local', 'Local'),
    ('remote', 'Qobuz'),
  ];

  @override
  Widget build(BuildContext context) {
    return TacetSegmentedControl<String>(
      options: _options,
      value: value,
      onChanged: onChanged,
      semanticLabel: 'Source',
    );
  }
}

/// Generic dark pill dropdown used for sort and genre filters across library
/// screens.
class FilterDropdownPill<T> extends StatefulWidget {
  const FilterDropdownPill({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onSelected,
  });

  final String label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onSelected;

  @override
  State<FilterDropdownPill<T>> createState() => _FilterDropdownPillState<T>();
}

final _pillLabel = TextStyler()
    .fontSize(12.5)
    .fontWeight(FontWeight.w500)
    .color(TacetTokens.foreground());
final _filterStyle = SelectStyler()
    .trigger(
      SelectTriggerStyler()
          .padding(.symmetric(horizontal: 14, vertical: 7.5))
          .spacing(8)
          .borderRadius(.all(TacetTokens.radiusPill()))
          .border(.color(TacetTokens.border()).width(1))
          .color(const Color(0x0AFFFFFF))
          .onFocused(.color(TacetTokens.accent()))
          .label(_pillLabel)
          .placeholder(_pillLabel)
          .indicator(
            IconStyler().size(14).color(TacetTokens.mutedForeground()),
          ),
    )
    .menuContainer(
      FlexBoxStyler()
          .minWidth(160)
          .padding(.all(4))
          .crossAxisAlignment(.stretch)
          .borderRadius(.all(TacetTokens.radiusLg()))
          .color(TacetTokens.popover())
          .border(.color(TacetTokens.borderStrong()).width(1)),
    )
    .item(
      SelectMenuItemStyler()
          .minHeight(44)
          .padding(.symmetric(horizontal: 12, vertical: 6))
          .spacing(8)
          .borderRadius(.all(TacetTokens.radiusMd()))
          .label(TextStyler().fontSize(14).color(TacetTokens.foreground()))
          .icon(IconStyler().size(14).color(TacetTokens.emerald()))
          .onHovered(.color(TacetTokens.accent()))
          .onFocused(.color(TacetTokens.accent())),
    )
    .panelTransition(
      RemixPanelTransition(
        duration: const Duration(milliseconds: 120),
        reverseDuration: const Duration(milliseconds: 80),
        builder: (context, info, panel) =>
            FadeTransition(opacity: info.animation, child: panel),
      ),
    );

class _FilterDropdownPillState<T> extends State<FilterDropdownPill<T>> {
  final _focusNode = FocusNode();
  LocalHistoryEntry? _history;
  bool _open = false;

  void _opened() {
    setState(() => _open = true);
    final route = ModalRoute.of(context);
    if (route == null || _history != null) return;
    // RemixSelect exposes its anchor focus node, not a menu controller.
    // Back dismisses this anchored menu before navigating off the page.
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        if (_history == null) return;
        _history = null;
        final anchor = _focusNode.context;
        if (anchor != null) MenuController.maybeOf(anchor)?.close();
      },
    );
    _history = entry;
    route.addLocalHistoryEntry(entry);
  }

  void _removeHistory() {
    final entry = _history;
    _history = null;
    entry?.remove();
  }

  @override
  void dispose() {
    _removeHistory();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    // Remix reserves null for no selection; a null genre is a real option.
    final selected = items.indexWhere((entry) => entry.$1 == widget.value);
    return RemixSelect<int>(
      focusNode: _focusNode,
      trigger: RemixSelectTrigger(
        placeholder: widget.label,
        collapsedIcon: LucideIcons.chevronDown,
        expandedIcon: LucideIcons.chevronUp,
      ),
      semanticLabel: widget.label,
      selectedValue: selected < 0 ? null : selected,
      items: [
        for (var i = 0; i < items.length; i++)
          RemixSelectItem(
            value: i,
            // Option labels may include a track count omitted by the closed pill.
            label: !_open && i == selected ? widget.label : items[i].$2,
          ),
      ],
      enabled: items.isNotEmpty,
      onChanged: (index) {
        if (index != null) widget.onSelected(items[index].$1);
      },
      onOpen: _opened,
      onClose: () {
        _removeHistory();
        setState(() => _open = false);
      },
      positioning: const OverlayPositionConfig(
        alignment: .start,
        sideOffset: 4,
      ),
      style: _filterStyle,
    );
  }
}
