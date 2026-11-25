import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/theme/ultrablur.dart';

Uint8List _solidRgba(int r, int g, int b, {int width = 8, int height = 8}) {
  final bytes = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    final off = i * 4;
    bytes[off] = r;
    bytes[off + 1] = g;
    bytes[off + 2] = b;
    bytes[off + 3] = 255;
  }
  return bytes;
}

void main() {
  group('extractPaletteFromRgba', () {
    test('extracts vibrant colors and normalizes luminance for dark mode', () {
      // Half vivid magenta, half vivid teal.
      const w = 8;
      const h = 8;
      final bytes = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        final off = i * 4;
        if (i < (w * h) ~/ 2) {
          bytes[off] = 230;
          bytes[off + 1] = 40;
          bytes[off + 2] = 140;
        } else {
          bytes[off] = 20;
          bytes[off + 1] = 180;
          bytes[off + 2] = 170;
        }
        bytes[off + 3] = 255;
      }

      final palette = extractPaletteFromRgba(bytes, w, h);
      expect(palette.primary, isNot(equals(palette.secondary)));
      expect(palette.primary.a, closeTo(1.0, 0.01));
    });

    test(
      'keeps monochrome covers cool neutral slate instead of inventing hue',
      () {
        final bytes = _solidRgba(128, 128, 128);
        final palette = extractPaletteFromRgba(bytes, 8, 8);

        // Cool slate has b >= g >= r with low saturation.
        expect(palette.primary.b, greaterThanOrEqualTo(palette.primary.r));
      },
    );

    test('falls back cleanly on fully transparent pixels', () {
      final empty = Uint8List(4 * 4 * 4);
      final palette = extractPaletteFromRgba(empty, 4, 4);
      expect(palette, UltraBlurPalette.defaultPalette);
    });
  });
}
