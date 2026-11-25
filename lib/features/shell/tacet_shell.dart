import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/player/local_player_controller.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import 'mobile_bottom_nav.dart';
import 'player_bar.dart';
import 'queue_panel.dart';
import 'tacet_sidebar.dart';

class TacetShell extends ConsumerStatefulWidget {
  const TacetShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<TacetShell> createState() => _TacetShellState();
}

class _TacetShellState extends ConsumerState<TacetShell> {
  bool _queueOpen = false;

  static const _branchOrder = <AppSection>[
    AppSection.home,
    AppSection.search,
    AppSection.albums,
    AppSection.artists,
    AppSection.songs,
    AppSection.settings,
  ];

  AppSection get _activeSection =>
      _branchOrder[widget.navigationShell.currentIndex.clamp(
        0,
        _branchOrder.length - 1,
      )];

  void _selectSection(AppSection section) {
    final index = _branchOrder.indexOf(section);
    if (index == -1) return;
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = TacetBreakpoints.isTablet(context);
    final session = ref.watch(tacetSessionProvider);
    // Keep the on-device player registered while the app shell is active.
    ref.watch(localPlayerProvider);
    final albumAmbientArt = ref.watch(ambientArtworkOverrideProvider);
    final ambientArt =
        albumAmbientArt ?? session.activeZone?.currentTrack?.artworkUrl;
    final ambientIntensity = albumAmbientArt != null
        ? AmbientIntensity.hero
        : AmbientIntensity.subtle;

    if (!isTablet) {
      final hasTrack = session.activeZone?.currentTrack != null;
      return Scaffold(
        backgroundColor: TacetColors.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            AmbientBackdrop(
              artworkUrl: ambientArt,
              intensity: ambientIntensity,
            ),
            widget.navigationShell,
            if (hasTrack)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MobileMiniPlayer(),
              ),
          ],
        ),
        bottomNavigationBar: MobileBottomNav(
          activeSection: _activeSection,
          onSelectSection: _selectSection,
        ),
      );
    }

    return Scaffold(
      backgroundColor: TacetColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AmbientBackdrop(artworkUrl: ambientArt, intensity: ambientIntensity),
          Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    TacetSidebar(
                      activeSection: _activeSection,
                      onSelectSection: _selectSection,
                      libraryStatus: session.libraryStatus,
                    ),
                    Expanded(child: widget.navigationShell),
                    if (_queueOpen)
                      Container(
                        width: TacetBreakpoints.queueDrawerWidth,
                        decoration: const BoxDecoration(
                          color: Color(0xCC111114),
                          border: Border(
                            left: BorderSide(color: TacetColors.border),
                          ),
                        ),
                        child: SafeArea(
                          left: false,
                          bottom: false,
                          child: QueuePanel(
                            onClose: () => setState(() => _queueOpen = false),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              DesktopPlayerBar(
                queueOpen: _queueOpen,
                onToggleQueue: () => setState(() => _queueOpen = !_queueOpen),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
