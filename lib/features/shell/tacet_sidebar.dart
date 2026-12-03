import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';

enum AppSection { home, search, albums, artists, songs, playlists, settings }

class TacetSidebar extends StatelessWidget {
  const TacetSidebar({
    super.key,
    required this.activeSection,
    required this.onSelectSection,
    this.libraryStatus,
  });

  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final LibraryStatus? libraryStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: TacetBreakpoints.sidebarWidth,
      decoration: const BoxDecoration(
        color: TacetColors.sidebarBg,
        border: Border(right: BorderSide(color: TacetColors.borderSubtle)),
      ),
      child: SafeArea(
        right: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Brand header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelectSection(AppSection.home),
                      borderRadius: BorderRadius.circular(TacetRadius.md),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0x26FFFFFF),
                                    Color(0x0AFFFFFF),
                                  ],
                                ),
                                border: Border.all(
                                  color: const Color(0x1AFFFFFF),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                LucideIcons.disc3,
                                size: 14,
                                color: TacetColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'tacet',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                                color: TacetColors.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _SettingsIconButton(
                    active: activeSection == AppSection.settings,
                    onTap: () => onSelectSection(AppSection.settings),
                  ),
                ],
              ),
            ),

            // Navigation items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                children: [
                  _SidebarNavItem(
                    icon: LucideIcons.house,
                    label: 'Home',
                    active: activeSection == AppSection.home,
                    onTap: () => onSelectSection(AppSection.home),
                  ),
                  const SizedBox(height: 2),
                  _SidebarNavItem(
                    icon: LucideIcons.search,
                    label: 'Search',
                    active: activeSection == AppSection.search,
                    onTap: () => onSelectSection(AppSection.search),
                  ),
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: Text(
                      'LIBRARY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: TacetColors.subtleForeground,
                      ),
                    ),
                  ),
                  _SidebarNavItem(
                    icon: LucideIcons.disc3,
                    label: 'Albums',
                    active: activeSection == AppSection.albums,
                    onTap: () => onSelectSection(AppSection.albums),
                  ),
                  const SizedBox(height: 2),
                  _SidebarNavItem(
                    icon: LucideIcons.users,
                    label: 'Artists',
                    active: activeSection == AppSection.artists,
                    onTap: () => onSelectSection(AppSection.artists),
                  ),
                  const SizedBox(height: 2),
                  _SidebarNavItem(
                    icon: LucideIcons.music,
                    label: 'Songs',
                    active: activeSection == AppSection.songs,
                    onTap: () => onSelectSection(AppSection.songs),
                  ),
                  const SizedBox(height: 2),
                  _SidebarNavItem(
                    icon: LucideIcons.listMusic,
                    label: 'Playlists',
                    active: activeSection == AppSection.playlists,
                    onTap: () => onSelectSection(AppSection.playlists),
                  ),
                ],
              ),
            ),

            // Quiet library count footer (leaf subscription avoids rebuilding TacetShell)
            _SidebarLibraryFooter(overrideStatus: libraryStatus),
          ],
        ),
      ),
    );
  }
}

class _SettingsIconButton extends StatelessWidget {
  const _SettingsIconButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.md),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: active ? const Color(0x1FFFFFFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(TacetRadius.md),
        ),
        alignment: Alignment.center,
        child: Icon(
          LucideIcons.settings,
          size: 16,
          color: active ? TacetColors.foreground : TacetColors.mutedForeground,
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? TacetColors.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(TacetRadius.md),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: active
                  ? TacetColors.foreground
                  : TacetColors.mutedForeground,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: active
                      ? TacetColors.foreground
                      : TacetColors.mutedForeground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarLibraryFooter extends ConsumerWidget {
  const _SidebarLibraryFooter({this.overrideStatus});

  final LibraryStatus? overrideStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = overrideStatus != null
        ? (
            albums: overrideStatus!.albums,
            tracks: overrideStatus!.tracks,
            scanning: overrideStatus!.scanning,
          )
        : ref.watch(
            tacetSessionProvider.select((s) {
              final st = s.libraryStatus;
              if (st == null) return null;
              return (
                albums: st.albums,
                tracks: st.tracks,
                scanning: st.scanning,
              );
            }),
          );
    if (snap == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${formatCount(snap.albums)} albums · '
              '${formatCount(snap.tracks)} tracks',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: TacetColors.subtleForeground,
              ),
            ),
          ),
          if (snap.scanning)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: TacetColors.emerald,
              ),
            ),
        ],
      ),
    );
  }
}
