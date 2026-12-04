import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import '../../shared/ui/ui.dart';
import 'tacet_sidebar.dart';

class MobileBottomNav extends StatelessWidget {
  const MobileBottomNav({
    super.key,
    required this.activeSection,
    required this.onSelectSection,
  });

  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;

  static const _items = <(AppSection, String, IconData)>[
    (AppSection.home, 'Home', LucideIcons.house),
    (AppSection.search, 'Search', LucideIcons.search),
    (AppSection.albums, 'Albums', LucideIcons.disc3),
    // Web's mobile nav has six items with Playlists in this slot.
    (AppSection.playlists, 'Playlists', LucideIcons.listMusic),
    (AppSection.artists, 'Artists', LucideIcons.users),
    (AppSection.settings, 'Settings', LucideIcons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xD909090B),
        border: Border(top: BorderSide(color: TacetColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (final (section, label, icon) in _items)
                Expanded(
                  child: _BottomNavButton(
                    icon: icon,
                    label: label,
                    active:
                        activeSection == section ||
                        (section == AppSection.albums &&
                            activeSection == AppSection.songs),
                    onTap: () => onSelectSection(section),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavButton extends StatelessWidget {
  const _BottomNavButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  static final _style = BoxStyler()
      .alignment(.center)
      .borderRadius(.all(TacetTokens.radiusMd()))
      .onPressed(.scale(0.94))
      .animate(.easeOut(const Duration(milliseconds: 110)));

  @override
  Widget build(BuildContext context) {
    final color = active ? TacetColors.foreground : TacetColors.mutedForeground;

    return PressableBox(
      style: _style,
      onPress: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: active ? TacetColors.primary : color),
          const SizedBox(height: 3),
          // One line that shrinks rather than wraps: a wrapped label would
          // overflow the fixed-height bar at large text sizes.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
