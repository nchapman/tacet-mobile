import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/player/local_player_controller.dart';
import '../../core/state/playback_clock.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/server_failover.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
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
  late final AppLifecycleListener _lifecycleListener;
  DateTime? _backgroundedAt;
  Timer? _warmupTimer;
  String? _lastPrefetchedTrackId;
  ServerFailoverController? _failover;
  bool _hasEverConnected = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onHide: _handleHidden,
      onPause: _handlePaused,
      onResume: _handleResumed,
    );
    final session = ref.read(tacetSessionProvider);
    if (session.connected) {
      _hasEverConnected = true;
      _scheduleTabWarmup();
    }
    _syncFailoverController();
  }

  @override
  void dispose() {
    _failover?.stop();
    _failover = null;
    _warmupTimer?.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _syncFailoverController() {
    final conn = ref.read(serverConnectionProvider);
    final primary = conn.primaryServerUrl;
    final tailscale = conn.tailscaleUrl;
    final active = conn.serverUrl;

    if (primary == null ||
        tailscale == null ||
        active == null ||
        primary == tailscale) {
      _failover?.stop();
      _failover = null;
      return;
    }

    if (_failover != null &&
        _failover!.primaryUrl == primary &&
        _failover!.tailscaleUrl == tailscale) {
      _failover!.setActiveUrl(active);
      return;
    }

    _failover?.stop();
    final controller = ServerFailoverController(
      primaryUrl: primary,
      tailscaleUrl: tailscale,
      initialActiveUrl: active,
      initialServerId: conn.serverInfo?.serverId,
      onSwitchUrl: (nextUrl) {
        if (!mounted) return;
        ref.read(serverConnectionProvider.notifier).switchActiveUrl(nextUrl);
      },
      onTailscaleUrlChanged: (nextTs) {
        if (!mounted) return;
        unawaited(
          ref
              .read(serverConnectionProvider.notifier)
              .updateTailscaleUrl(nextTs),
        );
      },
    );
    final session = ref.read(tacetSessionProvider);
    controller.setPlaybackActive(
      session.activeZone?.state == PlaybackState.playing,
    );
    controller.setConnection(
      session.connected
          ? FailoverConnectionStatus.live
          : (_hasEverConnected
                ? FailoverConnectionStatus.reconnecting
                : FailoverConnectionStatus.connecting),
    );
    _failover = controller;
  }

  void _scheduleTabWarmup() {
    _warmupTimer?.cancel();
    _warmupTimer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final groupVersions = ref.read(groupVersionsProvider);
      ref
          .read(prefetcherProvider)
          ?.warmPrimaryTabs(groupVersions: groupVersions);
    });
  }

  void _handleHidden() {
    _backgroundedAt ??= DateTime.now();
    _failover?.setHidden(true);
    ref.read(playbackPositionProvider.notifier).pauseTicking();
    ref.read(localPlayerProvider.notifier).setAppHidden(true);
  }

  void _handlePaused() {
    _backgroundedAt ??= DateTime.now();
    _failover?.setHidden(true);
    ref.read(playbackPositionProvider.notifier).pauseTicking();
    ref.read(localPlayerProvider.notifier).setAppHidden(true);
  }

  void _handleResumed() {
    final bgAt = _backgroundedAt;
    _backgroundedAt = null;
    ref.read(playbackPositionProvider.notifier).resumeTicking();
    _failover?.setHidden(false);
    ref.read(localPlayerProvider.notifier).setAppHidden(false);

    final session = ref.read(tacetSessionProvider);
    final awayLong =
        bgAt != null &&
        DateTime.now().difference(bgAt) >= const Duration(seconds: 5);
    if (!session.connected || awayLong) {
      ref.read(tacetSessionProvider.notifier).resync();
      ref.read(localPlayerProvider.notifier).resync();
    }
  }

  static const _branchOrder = <AppSection>[
    AppSection.home,
    AppSection.search,
    AppSection.albums,
    AppSection.artists,
    AppSection.songs,
    AppSection.playlists,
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
    // Keep the on-device player registered while the app shell is active
    // without rebuilding the shell on local player status updates.
    ref.listen(localPlayerProvider, (_, _) {});
    // Keep LAN <-> Tailscale failover controller synchronized with active
    // server URLs, SSE connection health, and playback activity.
    ref.listen<(String?, String?, String?)>(
      serverConnectionProvider.select(
        (s) => (s.primaryServerUrl, s.tailscaleUrl, s.serverUrl),
      ),
      (_, _) => _syncFailoverController(),
    );
    // Warm primary tabs once the session connects, and prefetch the active
    // track's album/artist so jumping from Now Playing is instant.
    ref.listen<bool>(tacetSessionProvider.select((s) => s.connected), (
      prev,
      next,
    ) {
      if (next) {
        _hasEverConnected = true;
        _failover?.setConnection(FailoverConnectionStatus.live);
        if (prev != true) {
          _scheduleTabWarmup();
        }
      } else {
        _failover?.setConnection(
          _hasEverConnected
              ? FailoverConnectionStatus.reconnecting
              : FailoverConnectionStatus.connecting,
        );
      }
    });
    ref.listen<bool>(
      tacetSessionProvider.select(
        (s) => s.activeZone?.state == PlaybackState.playing,
      ),
      (_, playing) => _failover?.setPlaybackActive(playing),
    );
    ref.listen<String?>(
      tacetSessionProvider.select((s) => s.activeZone?.currentTrack?.id),
      (prev, next) {
        if (next != null && next != _lastPrefetchedTrackId) {
          _lastPrefetchedTrackId = next;
          final track = ref.read(tacetSessionProvider).activeZone?.currentTrack;
          if (track != null) {
            ref.read(prefetcherProvider)?.prefetchNowPlaying(track);
          }
        }
      },
    );
    final shellState = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          artworkUrl: s.activeZone?.currentTrack?.artworkUrl,
          hasTrack: s.activeZone?.currentTrack != null,
          lastError: s.lastError,
        ),
      ),
    );
    final albumAmbientArt = ref.watch(ambientArtworkOverrideProvider);
    final ambientArt = albumAmbientArt ?? shellState.artworkUrl;
    final ambientIntensity = albumAmbientArt != null
        ? AmbientIntensity.hero
        : AmbientIntensity.subtle;

    if (!isTablet) {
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
            if (shellState.hasTrack)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ChromeTextScaling(child: MobileMiniPlayer()),
              ),
            TacetToaster(
              bottomOffset: shellState.hasTrack ? 76 : 12,
              error: shellState.lastError,
              onDismissError: () =>
                  ref.read(tacetSessionProvider.notifier).clearError(),
            ),
          ],
        ),
        bottomNavigationBar: ChromeTextScaling(
          child: MobileBottomNav(
            activeSection: _activeSection,
            onSelectSection: _selectSection,
          ),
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
              ChromeTextScaling(
                child: DesktopPlayerBar(
                  queueOpen: _queueOpen,
                  onToggleQueue: () => setState(() => _queueOpen = !_queueOpen),
                ),
              ),
            ],
          ),
          TacetToaster(
            bottomOffset: 94,
            error: shellState.lastError,
            onDismissError: () =>
                ref.read(tacetSessionProvider.notifier).clearError(),
          ),
        ],
      ),
    );
  }
}
