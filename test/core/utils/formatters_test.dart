import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/utils/formatters.dart';

void main() {
  group('formatDuration', () {
    test('formats sub-hour and multi-hour durations', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(5), '0:05');
      expect(formatDuration(65), '1:05');
      expect(formatDuration(3605), '1:00:05');
      expect(formatDuration(7322.9), '2:02:02');
    });

    test('clamps invalid or negative inputs to 0:00', () {
      expect(formatDuration(-10), '0:00');
      expect(formatDuration(double.nan), '0:00');
      expect(formatDuration(double.infinity), '0:00');
    });
  });

  group('formatCount', () {
    test('inserts thousands separators', () {
      expect(formatCount(0), '0');
      expect(formatCount(999), '999');
      expect(formatCount(1000), '1,000');
      expect(formatCount(1234567), '1,234,567');
    });
  });

  group('formatAudioQualityBadge', () {
    test('formats lossless hi-res and fractional sample rates', () {
      expect(
        formatAudioQualityBadge(
          format: 'flac',
          bitDepth: 24,
          sampleRate: 96000,
        ),
        'FLAC · 24-bit / 96 kHz',
      );
      expect(
        formatAudioQualityBadge(
          format: 'flac',
          bitDepth: 16,
          sampleRate: 44100,
        ),
        'FLAC · 16-bit / 44.1 kHz',
      );
    });

    test('handles format-only and empty inputs', () {
      expect(formatAudioQualityBadge(format: 'dsd'), 'DSD');
      expect(formatAudioQualityBadge(), isNull);
      expect(formatAudioQualityBadge(format: '', bitDepth: 0), isNull);
    });
  });

  group('stripHtml', () {
    test('strips tags, normalizes breaks and entities', () {
      expect(
        stripHtml(
          '<p>Miles &amp; Coltrane<br/>recorded &quot;Kind of Blue&quot;.</p>'
          '<p>It&#39;s&nbsp;timeless.</p>',
        ),
        'Miles & Coltrane\nrecorded "Kind of Blue".\n\nIt\'s timeless.',
      );
    });

    test('returns null for null, blank, or tag-only strings', () {
      expect(stripHtml(null), isNull);
      expect(stripHtml('   '), isNull);
      expect(stripHtml('<p><br></p>'), isNull);
    });
  });
}
