import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/router/app_router.dart';

void main() {
  group('decodeAlbumKey', () {
    test('decodes percent-encoded canonical album IDs', () {
      expect(
        decodeAlbumKey('local%3A2b3793f99ccc8e05'),
        'local:2b3793f99ccc8e05',
      );
      expect(decodeAlbumKey('qobuz%3A0060254728859'), 'qobuz:0060254728859');
    });

    test('handles malformed percent-encoding without throwing', () {
      expect(decodeAlbumKey('local-100%ZZ'), 'local:100%ZZ');
      expect(decodeAlbumKey('%E0%A4%A'), '%E0%A4%A');
    });

    test('decodes canonical web dash-form album keys', () {
      expect(
        decodeAlbumKey('local-2b3793f99ccc8e05'),
        'local:2b3793f99ccc8e05',
      );
      expect(decodeAlbumKey('qobuz-0060254728859'), 'qobuz:0060254728859');
      expect(
        decodeAlbumKey('local-with-extra-dashes'),
        'local:with-extra-dashes',
      );
    });

    test('leaves unknown prefixes and bare IDs untouched', () {
      expect(decodeAlbumKey('custom-album-id'), 'custom-album-id');
      expect(decodeAlbumKey('local-'), 'local-');
      expect(decodeAlbumKey('local:already:colon'), 'local:already:colon');
    });
  });

  group('route path builders', () {
    test('albumDetailPath encodes album ID and optional from param', () {
      expect(albumDetailPath('local:abc'), '/albums/local%3Aabc');
      expect(
        albumDetailPath('local:abc', from: 'Home'),
        '/albums/local%3Aabc?from=Home',
      );
    });

    test('artistDetailPath encodes artist name, qobuzId, and from param', () {
      expect(artistDetailPath('Miles Davis'), '/artists/Miles%20Davis');
      expect(
        artistDetailPath('2Pac', qobuzId: 42, from: 'Search'),
        '/artists/2Pac?qobuzId=42&from=Search',
      );
    });
  });
}
