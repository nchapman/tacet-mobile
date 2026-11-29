import '../../core/api/models.dart';

/// Normalizes a search string for cross-source deduplication (lowercase,
/// collapses non-alphanumeric punctuation to single spaces), matching
/// `web/src/components/SearchView.tsx`.
String normalizeSearchKey(String raw) => raw
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

/// Deduplicates Qobuz artists against library artists using normalized names.
List<QobuzArtist> deduplicateQobuzArtists(
  List<QobuzArtist> qobuzArtists,
  List<ArtistSummary> libraryArtists, {
  int limit = 6,
}) {
  final seen = libraryArtists
      .map((a) => normalizeSearchKey(a.name))
      .where((k) => k.isNotEmpty)
      .toSet();
  return qobuzArtists
      .where((a) {
        final key = normalizeSearchKey(a.name);
        return key.isEmpty || !seen.contains(key);
      })
      .take(limit)
      .toList(growable: false);
}

/// Deduplicates Qobuz albums against library albums by ID, `inLibrary`, and
/// normalized `artist::title` key.
List<Album> deduplicateQobuzAlbums(
  List<Album> qobuzAlbums,
  List<Album> libraryAlbums, {
  int limit = 12,
}) {
  final ids = libraryAlbums.map((a) => a.id).toSet();
  final pairs = <String>{};
  for (final a in libraryAlbums) {
    final artist = normalizeSearchKey(a.artist);
    final title = normalizeSearchKey(a.title);
    if (artist.isNotEmpty && title.isNotEmpty) {
      pairs.add('$artist::$title');
    }
  }
  return qobuzAlbums
      .where((a) {
        if (a.inLibrary == true || ids.contains(a.id)) return false;
        final artist = normalizeSearchKey(a.artist);
        final title = normalizeSearchKey(a.title);
        if (artist.isEmpty || title.isEmpty) return true;
        return !pairs.contains('$artist::$title');
      })
      .take(limit)
      .toList(growable: false);
}

/// Deduplicates Qobuz tracks against library tracks by ID and normalized
/// `artist::title` key.
List<Track> deduplicateQobuzTracks(
  List<Track> qobuzTracks,
  List<Track> libraryTracks, {
  int limit = 6,
}) {
  final ids = libraryTracks.map((t) => t.id).toSet();
  final pairs = <String>{};
  for (final t in libraryTracks) {
    final artist = normalizeSearchKey(t.artist);
    final title = normalizeSearchKey(t.title);
    if (artist.isNotEmpty && title.isNotEmpty) {
      pairs.add('$artist::$title');
    }
  }
  return qobuzTracks
      .where((t) {
        if (ids.contains(t.id)) return false;
        final artist = normalizeSearchKey(t.artist);
        final title = normalizeSearchKey(t.title);
        if (artist.isEmpty || title.isEmpty) return true;
        return !pairs.contains('$artist::$title');
      })
      .take(limit)
      .toList(growable: false);
}
