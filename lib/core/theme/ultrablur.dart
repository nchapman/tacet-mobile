import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../cache/image_cache_manager.dart';

/// Plexamp-style 4-color UltraBlur palette mirroring `web/src/lib/ultrablur.ts`.
@immutable
class UltraBlurPalette {
  const UltraBlurPalette({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.deep,
  });

  /// Primary vibrant hero color (top-left / cover glow).
  final Color primary;

  /// Secondary contrasting color (top-right horizon wash).
  final Color secondary;

  /// Mid-tone accent color (mid-left bridge).
  final Color accent;

  /// Deep anchor color (lower-right atmospheric depth).
  final Color deep;

  static const UltraBlurPalette defaultPalette = UltraBlurPalette(
    primary: Color.fromARGB(255, 42, 98, 128),
    secondary: Color.fromARGB(255, 36, 112, 92),
    accent: Color.fromARGB(255, 52, 68, 116),
    deep: Color.fromARGB(255, 26, 36, 56),
  );

  static UltraBlurPalette lerp(
    UltraBlurPalette a,
    UltraBlurPalette b,
    double t,
  ) {
    return UltraBlurPalette(
      primary: Color.lerp(a.primary, b.primary, t) ?? b.primary,
      secondary: Color.lerp(a.secondary, b.secondary, t) ?? b.secondary,
      accent: Color.lerp(a.accent, b.accent, t) ?? b.accent,
      deep: Color.lerp(a.deep, b.deep, t) ?? b.deep,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UltraBlurPalette &&
          primary == other.primary &&
          secondary == other.secondary &&
          accent == other.accent &&
          deep == other.deep;

  @override
  int get hashCode => Object.hash(primary, secondary, accent, deep);
}

class _Rgb {
  const _Rgb(this.r, this.g, this.b);
  final int r;
  final int g;
  final int b;

  Color toColor() => Color.fromARGB(255, r, g, b);
}

class _Hsl {
  const _Hsl(this.h, this.s, this.l);
  final double h; // 0..360
  final double s; // 0..1
  final double l; // 0..1
}

class _Bucket {
  double rSum = 0;
  double gSum = 0;
  double bSum = 0;
  double weight = 0;
  int count = 0;
}

const int _sampleSize = 48;
const int _maxCacheEntries = 120;

final LinkedHashMap<String, UltraBlurPalette?> _paletteCache =
    LinkedHashMap<String, UltraBlurPalette?>();
final Map<String, Future<UltraBlurPalette?>> _inflightCache =
    <String, Future<UltraBlurPalette?>>{};

double _clamp(double v, double min, double max) =>
    v < min ? min : (v > max ? max : v);

_Hsl _rgbToHsl(int r, int g, int b) {
  final rn = r / 255.0;
  final gn = g / 255.0;
  final bn = b / 255.0;
  final maxVal = math.max(rn, math.max(gn, bn));
  final minVal = math.min(rn, math.min(gn, bn));
  final l = (maxVal + minVal) / 2.0;
  final d = maxVal - minVal;

  if (d == 0) return _Hsl(0, 0, l);

  final s = l > 0.5 ? d / (2.0 - maxVal - minVal) : d / (maxVal + minVal);
  double h;
  if (maxVal == rn) {
    h = (gn - bn) / d + (gn < bn ? 6.0 : 0.0);
  } else if (maxVal == gn) {
    h = (bn - rn) / d + 2.0;
  } else {
    h = (rn - gn) / d + 4.0;
  }
  return _Hsl(h * 60.0, s, l);
}

_Rgb _hslToRgb(double h, double s, double l) {
  final hn = (((h % 360.0) + 360.0) % 360.0) / 360.0;
  if (s == 0) {
    final v = (_clamp(l, 0, 1) * 255.0).round();
    return _Rgb(v, v, v);
  }
  final q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
  final p = 2.0 * l - q;
  double hue2rgb(double t) {
    var tn = t;
    if (tn < 0) tn += 1.0;
    if (tn > 1) tn -= 1.0;
    if (tn < 1 / 6) return p + (q - p) * 6.0 * tn;
    if (tn < 1 / 2) return q;
    if (tn < 2 / 3) return p + (q - p) * (2 / 3 - tn) * 6.0;
    return p;
  }

  return _Rgb(
    (_clamp(hue2rgb(hn + 1 / 3), 0, 1) * 255.0).round(),
    (_clamp(hue2rgb(hn), 0, 1) * 255.0).round(),
    (_clamp(hue2rgb(hn - 1 / 3), 0, 1) * 255.0).round(),
  );
}

double _colorDistance(_Rgb a, _Rgb b) {
  final dr = (a.r - b.r).toDouble();
  final dg = (a.g - b.g).toDouble();
  final db = (a.b - b.b).toDouble();
  return math.sqrt(dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11);
}

_Rgb _normalizeSwatch(
  _Rgb rgb, {
  required double minL,
  required double maxL,
  required double targetBoostS,
  double hueShift = 0,
}) {
  final hsl = _rgbToHsl(rgb.r, rgb.g, rgb.b);
  final isMonochrome = hsl.s < 0.08;
  final h = isMonochrome ? 222.0 : (hsl.h + hueShift + 360.0) % 360.0;
  final s = isMonochrome ? 0.09 : _clamp(hsl.s * targetBoostS, 0.32, 0.86);
  final l = _clamp(hsl.l, minL, maxL);
  return _hslToRgb(h, s, l);
}

/// Pure 4-color UltraBlur palette extractor from raw RGBA pixel bytes.
UltraBlurPalette extractPaletteFromRgba(Uint8List rgba, int width, int height) {
  final buckets = <int, _Bucket>{};
  final fallbackBuckets = <int, _Bucket>{};
  final totalPixels = math.min(width * height, rgba.length ~/ 4);

  for (var i = 0; i < totalPixels; i++) {
    final off = i * 4;
    final a = rgba[off + 3];
    if (a < 128) continue;

    final r = rgba[off];
    final g = rgba[off + 1];
    final b = rgba[off + 2];

    final hsl = _rgbToHsl(r, g, b);
    final key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);

    final fb = fallbackBuckets.putIfAbsent(key, _Bucket.new);
    fb.rSum += r;
    fb.gSum += g;
    fb.bSum += b;
    fb.weight += 1;
    fb.count += 1;

    if (hsl.l < 0.07 || hsl.l > 0.93) continue;

    final midtoneBonus = 1.0 - (hsl.l - 0.48).abs() * 1.1;
    final vibranceWeight =
        0.25 + hsl.s * hsl.s * 3.4 * math.max(0.2, midtoneBonus);

    final bucket = buckets.putIfAbsent(key, _Bucket.new);
    bucket.rSum += r * vibranceWeight;
    bucket.gSum += g * vibranceWeight;
    bucket.bSum += b * vibranceWeight;
    bucket.weight += vibranceWeight;
    bucket.count += 1;
  }

  final activeMap = buckets.isNotEmpty ? buckets : fallbackBuckets;
  final candidates =
      activeMap.values
          .map(
            (b) => (
              rgb: _Rgb(
                (b.rSum / b.weight).round(),
                (b.gSum / b.weight).round(),
                (b.bSum / b.weight).round(),
              ),
              score: b.weight,
            ),
          )
          .toList()
        ..sort((a, b) => b.score.compareTo(a.score));

  if (candidates.isEmpty) {
    return UltraBlurPalette.defaultPalette;
  }

  final picked = <_Rgb>[candidates.first.rgb];
  const minDistances = [52.0, 40.0, 28.0];

  for (final minDist in minDistances) {
    _Rgb? best;
    for (final cand in candidates) {
      if (picked.every((p) => _colorDistance(p, cand.rgb) >= minDist)) {
        best = cand.rgb;
        break;
      }
    }
    if (best != null) {
      picked.add(best);
    }
    if (picked.length == 4) break;
  }

  final base = picked[0];
  final c1 = _normalizeSwatch(base, minL: 0.34, maxL: 0.50, targetBoostS: 1.2);
  final c2 = _normalizeSwatch(
    picked.length > 1 ? picked[1] : base,
    minL: 0.30,
    maxL: 0.46,
    targetBoostS: 1.15,
    hueShift: picked.length > 1 ? 0 : 22,
  );
  final c3 = _normalizeSwatch(
    picked.length > 2 ? picked[2] : (picked.length > 1 ? picked[1] : base),
    minL: 0.26,
    maxL: 0.42,
    targetBoostS: 1.1,
    hueShift: picked.length > 2 ? 0 : -18,
  );
  final c4 = _normalizeSwatch(
    picked.length > 3 ? picked[3] : base,
    minL: 0.16,
    maxL: 0.28,
    targetBoostS: 0.95,
    hueShift: picked.length > 3 ? 0 : -10,
  );

  return UltraBlurPalette(
    primary: c1.toColor(),
    secondary: c2.toColor(),
    accent: c3.toColor(),
    deep: c4.toColor(),
  );
}

UltraBlurPalette? getCachedUltraBlurPalette(String url) {
  if (!_paletteCache.containsKey(url)) return null;
  // Refresh LRU recency on hit.
  final value = _paletteCache.remove(url);
  _paletteCache[url] = value;
  return value;
}

void _cachePalette(String url, UltraBlurPalette? palette) {
  _paletteCache.remove(url);
  if (_paletteCache.length >= _maxCacheEntries) {
    _paletteCache.remove(_paletteCache.keys.first);
  }
  _paletteCache[url] = palette;
}

/// Downloads (using the shared image disk cache), decodes at 48x48, extracts,
/// and caches a 4-color [UltraBlurPalette] for [imageUrl].
Future<UltraBlurPalette?> extractUltraBlurPalette(String imageUrl) {
  if (imageUrl.isEmpty) return Future.value(null);
  if (_paletteCache.containsKey(imageUrl)) {
    return Future.value(getCachedUltraBlurPalette(imageUrl));
  }
  final existing = _inflightCache[imageUrl];
  if (existing != null) return existing;

  final future = _decodeAndExtract(imageUrl).whenComplete(() {
    _inflightCache.remove(imageUrl);
  });
  _inflightCache[imageUrl] = future;
  return future;
}

Future<UltraBlurPalette?> _decodeAndExtract(String imageUrl) async {
  try {
    final file = await TacetImageCacheManager.instance
        .getSingleFile(imageUrl)
        .timeout(const Duration(seconds: 10));
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: _sampleSize,
      targetHeight: _sampleSize,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) {
        return null;
      }
      final rgba = Uint8List.fromList(byteData.buffer.asUint8List());
      final w = image.width;
      final h = image.height;
      final palette = await Isolate.run(
        () => extractPaletteFromRgba(rgba, w, h),
      );
      _cachePalette(imageUrl, palette);
      return palette;
    } finally {
      image.dispose();
      codec.dispose();
    }
  } on TimeoutException {
    return null;
  } catch (_) {
    // Do not permanently cache null on transient network/decode errors.
    return null;
  }
}
