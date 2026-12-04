import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import 'tacet_button.dart';

/// The shared three-dot action menu. Remix owns placement, keyboard traversal,
/// outside-tap dismissal, and reduced-motion handling.
class TacetMenu<T> extends StatefulWidget {
  const TacetMenu({
    super.key,
    required this.semanticLabel,
    required this.items,
    required this.onSelected,
  });

  final String semanticLabel;
  final List<RemixMenuItem<T>> items;
  final ValueChanged<T> onSelected;

  @override
  State<TacetMenu<T>> createState() => _TacetMenuState<T>();
}

final _menuStyle = MenuStyler()
    .overlay(
      FlexBoxStyler()
          .padding(.all(4))
          .minWidth(160)
          .crossAxisAlignment(.stretch)
          .borderRadius(.all(TacetTokens.radiusLg()))
          .color(TacetTokens.popover())
          .border(.color(TacetTokens.borderStrong()).width(1)),
    )
    .item(
      MenuItemStyler()
          .minHeight(44)
          .padding(.symmetric(horizontal: 12, vertical: 6))
          .borderRadius(.all(TacetTokens.radiusMd()))
          .label(TextStyler().fontSize(14).color(TacetTokens.foreground()))
          .onHovered(MenuItemStyler().color(TacetTokens.accent()))
          .onFocused(MenuItemStyler().color(TacetTokens.accent()))
          .onPressed(MenuItemStyler().color(TacetTokens.accent())),
    )
    .panelTransition(
      RemixPanelTransition(
        duration: const Duration(milliseconds: 120),
        reverseDuration: const Duration(milliseconds: 80),
        builder: (context, info, panel) =>
            FadeTransition(opacity: info.animation, child: panel),
      ),
    );

class _TacetMenuState<T> extends State<TacetMenu<T>> {
  final _controller = MenuController();
  LocalHistoryEntry? _history;

  // Unlike a popup route, an anchored overlay doesn't automatically consume
  // Android Back. Only the open menu adds an entry to the containing route.
  void _opened() {
    final route = ModalRoute.of(context);
    if (route == null || _history != null) return;
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        if (_history == null) return;
        _history = null;
        _controller.close();
      },
    );
    _history = entry;
    route.addLocalHistoryEntry(entry);
  }

  void _closed() {
    final entry = _history;
    _history = null;
    entry?.remove();
  }

  @override
  void dispose() {
    _closed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RemixMenu<T>(
    controller: _controller,
    trigger: RemixMenuTrigger.control(
      builder: (context, menu) => TacetIconButton.ghost(
        icon: LucideIcons.ellipsisVertical,
        semanticLabel: widget.semanticLabel,
        size: 44,
        iconSize: 16,
        iconColor: TacetColors.mutedForeground,
        focusNode: menu.focusNode,
        onPressed: menu.toggle,
      ),
    ),
    positioning: const OverlayPositionConfig(alignment: .end, sideOffset: 4),
    items: widget.items,
    onSelected: widget.onSelected,
    onOpen: _opened,
    onClose: _closed,
    style: _menuStyle,
  );
}
