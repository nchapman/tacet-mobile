import 'dart:math' as math;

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
  if (RegExp(r'[?&]w=').hasMatch(resolved)) return resolved;
  final sep = resolved.contains('?') ? '&' : '?';
  return '$resolved${sep}w=${large ? 1000 : 400}';
}

/// Plexamp-style UltraBlur ambient backdrop.
///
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

  bool get _isRouteTransitioning =>
      _routeAnimation != null &&
      _routeAnimation!.status != AnimationStatus.completed;

  void _handleRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _deferredUrl != null) {
      final url = _deferredUrl!;
      _deferredUrl = null;
      _applyArtwork(url);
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

  void _applyArtwork(String resolvedUrl) {
    _hasInitialPalette = true;
    if (resolvedUrl.isEmpty) {
      _transitionTo(UltraBlurPalette.defaultPalette);
      return;
    }

    final cached = getCachedUltraBlurPalette(resolvedUrl);
    if (cached != null) {
      _transitionTo(cached);
      return;
    }

    _startExtraction(resolvedUrl);
  }

  void _syncArtwork(String resolvedUrl) {
    if (resolvedUrl == _lastResolvedUrl) return;
    _lastResolvedUrl = resolvedUrl;
    _deferredUrl = null;

    if (_isRouteTransitioning) {
      // Wait until the route transition finishes before extracting or fading
      // the UltraBlur background so the slide animation stays at full frame
      // rate and the ambient color blooms in smoothly once the screen lands.
      _deferredUrl = resolvedUrl;
      return;
    }

    if (resolvedUrl.isEmpty) {
      if (!_hasInitialPalette) {
        _hasInitialPalette = true;
        _fromPalette = UltraBlurPalette.defaultPalette;
        _toPalette = UltraBlurPalette.defaultPalette;
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _lastResolvedUrl != resolvedUrl) return;
        _transitionTo(UltraBlurPalette.defaultPalette);
      });
      return;
    }

    final cached = getCachedUltraBlurPalette(resolvedUrl);
    if (cached != null) {
      if (!_hasInitialPalette) {
        _hasInitialPalette = true;
        _fromPalette = cached;
        _toPalette = cached;
        _controller.value = 1.0;
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _lastResolvedUrl != resolvedUrl) return;
        _transitionTo(cached);
      });
      return;
    }

    _hasInitialPalette = true;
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
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: TacetColors.background),
            AnimatedBuilder(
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
            // Smooth vertical obsidian scrim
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
            // Subtle radial vignette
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
    for (final (center, radius, color) in stops) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.74],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(_UltraBlurMeshPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.opacity != opacity;
}
