import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/features/search/search_screen.dart';

Album _album(String id, String artist, String title, {bool? inLibrary}) {
  return Album(
    id: id,
    source: id.startsWith('qobuz:') ? 'remote' : 'local',
    title: title,
    artist: artist,
    trackCount: 10,
    inLibrary: inLibrary,
  );
}

Track _track(String id, String artist, String title) {
  return Track(
    id: id,
    source: id.startsWith('qobuz:') ? 'remote' : 'local',
    title: title,
    artist: artist,
    album: 'Album',
    mime: 'audio/flac',
    ext: 'flac',
    durationSec: 200,
  );
}

void main() {
  group('normalizeSearchKey', () {
    test('lowercases and collapses punctuation and whitespace', () {
      expect(normalizeSearchKey('The Beatles!'), 'the beatles');
      expect(normalizeSearchKey('  Abbey-Road (2019)  '), 'abbey road 2019');
      expect(normalizeSearchKey('AC/DC'), 'ac dc');
      expect(normalizeSearchKey('坂本龍一'), '坂本龍一');
    });

    test('does not falsely deduplicate distinct non-Latin or punctuation-only names', () {
      final lib = [
        const ArtistSummary(name: '坂本龍一', albumCount: 2, trackCount: 20),
        const ArtistSummary(name: '!!!', albumCount: 1, trackCount: 10),
      ];
      final qobuz = [
        const QobuzArtist(id: 1, name: '久石譲'),
        const QobuzArtist(id: 2, name: '???'),
        const QobuzArtist(id: 3, name: '坂本龍一'),
      ];

      final result = deduplicateQobuzArtists(qobuz, lib);
      expect(result.map((a) => a.name).toList(), ['久石譲', '???']);
    });
  });

  group('deduplicateQobuzArtists', () {
    test('removes punctuation and case duplicates of library artists', () {
      final lib = [
        const ArtistSummary(name: 'AC/DC', albumCount: 3, trackCount: 30),
        const ArtistSummary(name: '2Pac', albumCount: 1, trackCount: 25),
      ];
      final qobuz = [
        const QobuzArtist(id: 1, name: 'ac-dc'),
        const QobuzArtist(id: 2, name: '2pac'),
        const QobuzArtist(id: 3, name: 'Miles Davis'),
      ];

      final result = deduplicateQobuzArtists(qobuz, lib);
      expect(result.map((a) => a.name).toList(), ['Miles Davis']);
    });
  });

  group('deduplicateQobuzAlbums', () {
    test(
      'removes inLibrary, matching ID, and normalized artist::title duplicates',
      () {
        final lib = [
          _album('local:1', 'The Beatles', 'Abbey Road'),
          _album('qobuz:2', 'Miles Davis', 'Kind of Blue'),
        ];
        final qobuz = [
          _album('qobuz:100', 'the-beatles', 'Abbey Road!'),
          _album('qobuz:2', 'Miles Davis', 'Kind of Blue'),
          _album('qobuz:3', 'Bill Evans', 'Waltz for Debby', inLibrary: true),
          _album('qobuz:4', 'Bill Evans', 'Sunday at the Village Vanguard'),
        ];

        final result = deduplicateQobuzAlbums(qobuz, lib);
        expect(result.map((a) => a.id).toList(), ['qobuz:4']);
      },
    );
  });

  group('deduplicateQobuzTracks', () {
    test('removes matching ID and normalized artist::title duplicates', () {
      final lib = [
        _track('local:t1', 'Radiohead', 'Everything In Its Right Place'),
      ];
      final qobuz = [
        _track('qobuz:t1', 'radiohead', 'Everything in its Right Place!'),
        _track('local:t1', 'Radiohead', 'Other'),
        _track('qobuz:t2', 'Radiohead', 'Kid A'),
      ];

      final result = deduplicateQobuzTracks(qobuz, lib);
      expect(result.map((t) => t.id).toList(), ['qobuz:t2']);
    });
  });
}
