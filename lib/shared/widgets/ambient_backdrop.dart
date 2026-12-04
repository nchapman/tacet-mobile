import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/theme/ultrablur.dart';

enum AmbientIntensity { subtle, hero, full }

/// Optional artwork URL override stack (e.g. while viewing Album/Artist Detail
/// screens) mirroring `albumAmbientArt` in `web/src/App.tsx`.
///
/// Supports nested detail routes via opaque caller tokens so popping a screen
/// restores the previous route's artwork or falls back to the active track.
class AmbientArtworkOverrideNotifier extends Notifier<String?> {
  final List<({Object token, String? url})> _stack = [];

  @override
  String? build() => null;

  /// Whether the provider is still alive (false once its [ProviderScope] is
  /// torn down), so deferred writes can be skipped.
  bool get isMounted => ref.mounted;

  void setArtwork(String? url) => state = url;
  void clear() {
    _stack.clear();
    state = null;
  }

  void setForToken(Object token, String? url) {
    final idx = _stack.indexWhere((e) => identical(e.token, token));
    if (idx == -1) {
      _stack.add((token: token, url: url));
    } else {
      _stack[idx] = (token: token, url: url);
    }
    _syncTop();
  }

  void clearForToken(Object token) {
    _stack.removeWhere((e) => identical(e.token, token));
    _syncTop();
  }

  void _syncTop() {
    String? next;
    for (var i = _stack.length - 1; i >= 0; i--) {
      final url = _stack[i].url;
      if (url != null && url.isNotEmpty) {
        next = url;
        break;
      }
    }
    if (state != next) {
      state = next;
    }
  }
}

final ambientArtworkOverrideProvider =
    NotifierProvider<AmbientArtworkOverrideNotifier, String?>(
      AmbientArtworkOverrideNotifier.new,
    );

final _artworkWidthParamRe = RegExp(r'[?&]w=');

/// Resolves cover art URLs and appends a fixed width bucket (`?w=400` or `?w=1000`)
/// for server-hosted `/media/art/` endpoints while leaving external URLs untouched.
String resolveArtworkUrl(
  String? artworkUrl,
  String Function(String?) resolveBase, {
  bool large = false,
}) {
  final resolved = resolveBase(artworkUrl);
  if (resolved.isEmpty) return '';
  if (!resolved.contains('/media/art/')) return resolved;
  if (_artworkWidthParamRe.hasMatch(resolved)) return resolved;
  final sep = resolved.contains('?') ? '&' : '?';
  return '$resolved${sep}w=${large ? 1000 : 400}';
}

/// Plexamp-style UltraBlur ambient backdrop.
///
/// Keeps the shell-wide ambient backdrop — sidebar included — in step with a
/// detail page's hero artwork, as web's album route does via `onAmbientArt`:
/// while the page is showing, [TacetShell]'s backdrop uses its palette.
///
/// The page keeps its own opaque backdrop so iOS push/pop slides don't show the
/// previous screen through it; the shell copy exists for the sidebar. Pages
/// hidden in an inactive navigation branch stay mounted, so the claim follows
/// the branch's [TickerMode] (web clears the override on leaving the album
/// route and re-sets it on returning). Riverpod rejects provider writes and
/// `ref` use during widget lifecycles, so writes are deferred to after the
/// current frame and use a notifier captured in build.
mixin AmbientArtworkClaim<W extends ConsumerStatefulWidget>
    on ConsumerState<W> {
  AmbientArtworkOverrideNotifier? _ambientNotifier;
  ValueListenable<TickerModeData>? _tickerMode;
  String? _ambientArtwork;
  bool _ambientArtworkClaimed = false;

  /// Publishes [artwork] (null falls back to the active track, as on web).
  void syncAmbientArtwork(String? artwork) {
    if (_ambientArtworkClaimed && _ambientArtwork == artwork) return;
    _ambientArtworkClaimed = true;
    _ambientArtwork = artwork;
    _ambientNotifier = ref.read(ambientArtworkOverrideProvider.notifier);
    _publish();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerMode = TickerMode.getValuesNotifier(context);
    if (identical(tickerMode, _tickerMode)) return;
    _tickerMode?.removeListener(_publish);
    _tickerMode = tickerMode..addListener(_publish);
  }

  /// Applies the claim for the current visibility: a page in a hidden branch
  /// releases its artwork so the visible section's palette shows instead.
  void _publish() {
    final notifier = _ambientNotifier;
    if (notifier == null) return;
    final visible = _tickerMode?.value.enabled ?? true;
    _afterFrame(() {
      if (!notifier.isMounted) return;
      if (visible && _ambientArtworkClaimed) {
        notifier.setForToken(this, _ambientArtwork);
      } else {
        notifier.clearForToken(this);
      }
    });
  }

  @override
  void dispose() {
    _tickerMode?.removeListener(_publish);
    final notifier = _ambientNotifier;
    if (notifier != null) {
      _afterFrame(() {
        if (notifier.isMounted) notifier.clearForToken(this);
      });
    }
    super.dispose();
  }

  static void _afterFrame(void Function() write) {
    WidgetsBinding.instance.addPostFrameCallback((_) => write());
  }
}

/// Extracts 4 perceptually normalized dominant colors from [artworkUrl] and
/// smoothly crossfades a 4-point radial mesh gradient behind the UI with an
/// obsidian scrim that keeps text contrast crisp.
class AmbientBackdrop extends ConsumerStatefulWidget {
  const AmbientBackdrop({
    super.key,
    required this.artworkUrl,
    this.intensity = AmbientIntensity.hero,
  });

  final String? artworkUrl;
  final AmbientIntensity intensity;

  @override
  ConsumerState<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends ConsumerState<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  UltraBlurPalette _fromPalette = UltraBlurPalette.defaultPalette;
  UltraBlurPalette _toPalette = UltraBlurPalette.defaultPalette;
  String _lastResolvedUrl = '';
  bool _hasInitialPalette = false;
  Animation<double>? _routeAnimation;
  String? _deferredUrl;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
      value: 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextAnim = ModalRoute.of(context)?.animation;
    if (nextAnim != _routeAnimation) {
      _routeAnimation?.removeStatusListener(_handleRouteStatus);
      _routeAnimation = nextAnim;
      _routeAnimation?.addStatusListener(_handleRouteStatus);
    }
  }

  void _handleRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _deferredUrl != null) {
      final url = _deferredUrl!;
      _deferredUrl = null;
      _startExtraction(url);
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteStatus);
    _controller.dispose();
    super.dispose();
  }

  void _transitionTo(UltraBlurPalette next) {
    if (!mounted || next == _toPalette) return;
    _fromPalette = UltraBlurPalette.lerp(
      _fromPalette,
      _toPalette,
      Curves.easeOut.transform(_controller.value),
    );
    _toPalette = next;
    _controller
      ..value = 0
      ..forward();
  }

  void _startExtraction(String resolvedUrl) {
    extractUltraBlurPalette(resolvedUrl).then((palette) {
      if (!mounted || _lastResolvedUrl != resolvedUrl) return;
      _transitionTo(palette ?? UltraBlurPalette.defaultPalette);
    });
  }

  void _syncArtwork(String resolvedUrl) {
    if (resolvedUrl == _lastResolvedUrl) return;
    _lastResolvedUrl = resolvedUrl;
    _deferredUrl = null;

    if (resolvedUrl.isEmpty) {
      if (!_hasInitialPalette) {
        // Keep _hasInitialPalette false while awaiting the first non-empty
        // artwork URL (e.g. detail screen FutureProvider loading) so a cached
        // palette still snaps on frame 0 once the data resolves.
        _fromPalette = UltraBlurPalette.defaultPalette;
        _toPalette = UltraBlurPalette.defaultPalette;
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _transitionTo(UltraBlurPalette.defaultPalette);
      });
      return;
    }

    final cached = getCachedUltraBlurPalette(resolvedUrl);
    if (cached != null) {
      if (!_hasInitialPalette) {
        // Snap immediately on frame 0 when palette is already cached, avoiding
        // a 700ms 4-gradient repaint animation during route transitions.
        _hasInitialPalette = true;
        _fromPalette = cached;
        _toPalette = cached;
        _controller.value = 1.0;
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _transitionTo(cached);
      });
      return;
    }

    _hasInitialPalette = true;
    // Defer uncached image decode + Isolate extraction until any active push
    // transition finishes so route animations stay locked at 60/120fps.
    if (_routeAnimation?.status == AnimationStatus.forward) {
      _deferredUrl = resolvedUrl;
      return;
    }
    _startExtraction(resolvedUrl);
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(tacetClientProvider);
    final resolved = client != null
        ? resolveArtworkUrl(widget.artworkUrl, client.resolveUrl, large: false)
        : (widget.artworkUrl ?? '');

    _syncArtwork(resolved);

    final meshOpacity = switch (widget.intensity) {
      AmbientIntensity.full => 0.95,
      AmbientIntensity.hero => 0.80,
      AmbientIntensity.subtle => 0.55,
    };

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: TacetColors.background),
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = Curves.easeOut.transform(_controller.value);
                final palette = UltraBlurPalette.lerp(
                  _fromPalette,
                  _toPalette,
                  t,
                );
                return CustomPaint(
                  painter: _UltraBlurMeshPainter(
                    palette: palette,
                    opacity: meshOpacity,
                  ),
                );
              },
            ),
          ),
          // Smooth vertical obsidian scrim (isolated from mesh crossfade repaints)
          RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: widget.intensity == AmbientIntensity.full
                          ? const [
                              Color(0x33000000),
                              Color(0x6B09090B),
                              Color(0xC209090B),
                            ]
                          : const [
                              Color(0x26000000),
                              Color(0x7509090B),
                              Color(0xC709090B),
                            ],
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.7),
                      radius: 1.25,
                      colors: [
                        Color(0x0009090B),
                        Color(0x5709090B),
                        Color(0x9E09090B),
                      ],
                      stops: [0.0, 0.72, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UltraBlurMeshPainter extends CustomPainter {
  const _UltraBlurMeshPainter({required this.palette, required this.opacity});

  final UltraBlurPalette palette;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final maxDim = math.max(size.width, size.height);
    final stops = <(Offset, double, Color)>[
      (
        Offset(size.width * 0.15, size.height * 0.12),
        maxDim * 0.64,
        palette.primary,
      ),
      (
        Offset(size.width * 0.86, size.height * 0.14),
        maxDim * 0.58,
        palette.secondary,
      ),
      (
        Offset(size.width * 0.20, size.height * 0.72),
        maxDim * 0.56,
        palette.accent,
      ),
      (
        Offset(size.width * 0.84, size.height * 0.78),
        maxDim * 0.60,
        palette.deep,
      ),
    ];

    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);
    final paint = Paint();
    for (final (center, radius, color) in stops) {
      // Alpha reaches 0 at 0.74 * radius; draw a bounded circle instead of a
      // full-screen rect to avoid redundant fragment shading outside the blob.
      final effectiveRadius = radius * 0.74;
      paint.shader = ui.Gradient.radial(
        center,
        effectiveRadius,
        [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
        const [0.0, 1.0],
      );
      canvas.drawCircle(center, effectiveRadius, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_UltraBlurMeshPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.opacity != opacity;
}
