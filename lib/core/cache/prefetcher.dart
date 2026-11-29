import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets/ambient_backdrop.dart';
import '../api/models.dart';
import '../api/tacet_client.dart';
import '../state/server_connection.dart';
import '../state/tacet_session.dart';
import 'image_cache_manager.dart';
import 'swr_cache.dart';

class _PrefetchTask {
  _PrefetchTask(this.key, this.run);

  final String key;
  final Future<void> Function() run;
}

/// Low-overhead, concurrency-bounded prefetch queue backed by [TacetClient]'s
/// disk+RAM [SwrCache].
///
/// - Skips any key already fresh in L1 RAM (zero work).
/// - Deduplicates queued and in-flight keys.
/// - Caps concurrency to [maxConcurrent] (default 2) so prefetches never
///   contend with user-initiated fetches or audio streaming.
/// - Supports high-priority intent prefetches (e.g. `onTapDown`) jumping ahead
///   of low-priority background tab warmups.
class Prefetcher {
  Prefetcher(
    this._client, {
    this.maxConcurrent = 2,
    this.maxQueued = 24,
    bool Function()? isQobuzAuthenticated,
    Future<void> Function(String url)? artworkWarmer,
  }) : _isQobuzAuthenticated = isQobuzAuthenticated ?? (() => false),
       _artworkWarmer = artworkWarmer ?? _defaultArtworkWarmer;

  final TacetClient _client;
  final int maxConcurrent;
  final int maxQueued;
  final bool Function() _isQobuzAuthenticated;
  final Future<void> Function(String url) _artworkWarmer;

  final Queue<_PrefetchTask> _queue = Queue<_PrefetchTask>();
  final Set<String> _pendingOrActive = <String>{};
  final Set<String> _warmedArtUrls = <String>{};
  int _activeCount = 0;
  bool _disposed = false;

  static Future<void> _defaultArtworkWarmer(String url) async {
    final cached = await TacetImageCacheManager.instance.getFileFromCache(url);
    if (cached != null) return;
    await TacetImageCacheManager.instance.downloadFile(url);
  }

  /// Returns true when [album] belongs to the user's library (local files or
  /// saved remote albums) and is therefore cheap to viewport-prefetch against
  /// the LAN Tacet server.
  static bool isInLibraryAlbum(Album album) =>
      album.inLibrary == true || !album.id.startsWith('qobuz:');

  /// Enqueues a prefetch task for [key] if it is not already fresh in RAM,
  /// queued, or in-flight. Errors are swallowed silently.
  void schedule(
    String key,
    Future<void> Function() run, {
    bool highPriority = false,
  }) {
    if (_disposed) return;
    if (_client.cache.isFresh(key)) return;
    if (_pendingOrActive.contains(key)) return;

    final task = _PrefetchTask(key, run);
    _pendingOrActive.add(key);

    if (highPriority) {
      _queue.addFirst(task);
      // Drop oldest low-priority tail if over budget.
      while (_queue.length > maxQueued) {
        final dropped = _queue.removeLast();
        _pendingOrActive.remove(dropped.key);
      }
    } else {
      if (_queue.length >= maxQueued) {
        _pendingOrActive.remove(key);
        return;
      }
      _queue.addLast(task);
    }

    _drain();
  }

  /// Warms page 0 of the primary library tabs (Albums, Artists, Songs, Genres)
  /// using the exact default query parameters of each screen.
  void warmPrimaryTabs({required bool groupVersions}) {
    final albumsQuery = <String, Object?>{
      'sort': 'artist',
      if (groupVersions) 'groupVersions': 'true',
      'limit': 60,
      'offset': 0,
    };
    schedule(
      SwrCache.keyFor('/api/v1/library/albums', albumsQuery),
      () => _client.listLibraryAlbums(
        sort: 'artist',
        groupVersions: groupVersions,
        limit: 60,
        offset: 0,
      ),
    );

    const artistsQuery = <String, Object?>{'limit': 100, 'offset': 0};
    schedule(
      SwrCache.keyFor('/api/v1/library/artists', artistsQuery),
      () => _client.listLibraryArtists(limit: 100, offset: 0),
    );

    const tracksQuery = <String, Object?>{
      'sort': 'artist',
      'dir': 'asc',
      'limit': 80,
      'offset': 0,
    };
    schedule(
      SwrCache.keyFor('/api/v1/library/tracks', tracksQuery),
      () => _client.listLibraryTracks(
        sort: 'artist',
        dir: 'asc',
        limit: 80,
        offset: 0,
      ),
    );

    schedule(
      SwrCache.keyFor('/api/v1/library/genres'),
      _client.listLibraryGenres,
    );
  }

  /// Disk-warms an artwork URL into [TacetImageCacheManager] (`?w=400` by
  /// default, or `?w=1000` when [large] is true).
  void prefetchArtwork(
    String? artworkUrl, {
    bool large = false,
    bool highPriority = false,
  }) {
    if (_disposed || artworkUrl == null || artworkUrl.isEmpty) return;
    final resolved = resolveArtworkUrl(
      artworkUrl,
      _client.resolveUrl,
      large: large,
    );
    if (resolved.isEmpty || _warmedArtUrls.contains(resolved)) return;
    final key = 'art:$resolved';
    schedule(key, () async {
      await _artworkWarmer(resolved);
      if (_disposed) return;
      if (_warmedArtUrls.length >= 500) {
        _warmedArtUrls.clear();
      }
      _warmedArtUrls.add(resolved);
    }, highPriority: highPriority);
  }

  /// Low-priority viewport prefetch for visible in-library albums (e.g. Home
  /// local rows or settled Albums grid). Skips remote-only Qobuz items to
  /// avoid unnecessary upstream API traffic.
  void prefetchVisibleInLibraryAlbums(
    Iterable<Album> albums, {
    int maxItems = 8,
  }) {
    if (_disposed) return;
    var count = 0;
    for (final album in albums) {
      if (count >= maxItems) break;
      if (!isInLibraryAlbum(album)) continue;
      prefetchAlbum(album, highPriority: false);
      count++;
    }
  }

  /// Prefetches album detail on tap-down / hover / top-result intent.
  /// When [highPriority] is true (user intent), also warms the `?w=1000` hero
  /// cover so AlbumDetailScreen upgrades to full resolution immediately.
  void prefetchAlbum(Album album, {bool highPriority = true}) {
    if (highPriority) {
      prefetchArtwork(album.artworkUrl, large: true, highPriority: true);
    }
    if (album.inLibrary == true) {
      final path = '/api/v1/library/albums/${Uri.encodeComponent(album.id)}';
      schedule(
        SwrCache.keyFor(path),
        () => _client.getLibraryAlbum(album.id),
        highPriority: highPriority,
      );
      return;
    }
    if (album.id.startsWith('qobuz:')) {
      final extId = album.id.substring('qobuz:'.length);
      final path = '/api/v1/qobuz/albums/${Uri.encodeComponent(extId)}';
      schedule(
        SwrCache.keyFor(path),
        () => _client.qobuzAlbum(extId),
        highPriority: highPriority,
      );
      return;
    }
    prefetchAlbumById(album.id, highPriority: highPriority);
  }

  /// Prefetches an album detail by [albumId] (handling both local and `qobuz:`).
  void prefetchAlbumById(String albumId, {bool highPriority = true}) {
    if (albumId.isEmpty) return;
    if (albumId.startsWith('qobuz:')) {
      final extId = albumId.substring('qobuz:'.length);
      final path = '/api/v1/qobuz/albums/${Uri.encodeComponent(extId)}';
      schedule(
        SwrCache.keyFor(path),
        () => _client.qobuzAlbum(extId),
        highPriority: highPriority,
      );
      return;
    }
    final path = '/api/v1/library/albums/${Uri.encodeComponent(albumId)}';
    schedule(
      SwrCache.keyFor(path),
      () => _client.getLibraryAlbum(albumId),
      highPriority: highPriority,
    );
  }

  /// Prefetches an artist's library albums and optionally their Qobuz profile.
  /// Pass [includeQobuz] = false for background viewport prefetches so
  /// scrolling Artists never triggers speculative Qobuz API traffic.
  void prefetchArtist(
    String name, {
    int? qobuzId,
    bool highPriority = true,
    bool includeQobuz = true,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final libQuery = <String, Object?>{
      'artist': trimmed,
      'groupVersions': 'true',
      'limit': 80,
    };
    schedule(
      SwrCache.keyFor('/api/v1/library/albums', libQuery),
      () => _client.listLibraryAlbums(
        artist: trimmed,
        groupVersions: true,
        limit: 80,
      ),
      highPriority: highPriority,
    );

    if (includeQobuz && _isQobuzAuthenticated()) {
      final qobuzParams = <String, Object?>{
        'id': qobuzId,
        'name': qobuzId == null ? trimmed : null,
        'limit': 40,
      };
      schedule(
        SwrCache.keyFor('/api/v1/qobuz/artist', qobuzParams),
        () => _client.qobuzArtist(
          id: qobuzId,
          name: qobuzId == null ? trimmed : null,
        ),
        highPriority: highPriority,
      );
    }
  }

  /// Prefetches the active track's album, artist, and full-res hero artwork
  /// so jumping to Now Playing or Album Detail is instant.
  void prefetchNowPlaying(Track track) {
    prefetchArtwork(track.artworkUrl, large: true, highPriority: false);
    final albumId = track.albumId;
    if (albumId != null && albumId.isNotEmpty) {
      prefetchAlbumById(albumId, highPriority: false);
    }
    if (track.artist.isNotEmpty) {
      prefetchArtist(track.artist, highPriority: false);
    }
  }

  /// Prefetches similar tracks for the Queue panel's "Related" tab.
  void prefetchQueueRelated(String trackId) {
    if (trackId.isEmpty) return;
    final path = '/api/v1/tracks/${Uri.encodeComponent(trackId)}/similar';
    schedule(
      SwrCache.keyFor(path, const {'limit': 20}),
      () => _client.getUnifiedSimilarTracks(trackId, limit: 20),
      highPriority: false,
    );
  }

  void dispose() {
    _disposed = true;
    _queue.clear();
    _pendingOrActive.clear();
    _warmedArtUrls.clear();
  }

  void _drain() {
    while (!_disposed && _activeCount < maxConcurrent && _queue.isNotEmpty) {
      final task = _queue.removeFirst();
      if (_client.cache.isFresh(task.key)) {
        _pendingOrActive.remove(task.key);
        continue;
      }
      _activeCount++;
      unawaited(
        task.run().catchError((Object _) {}).whenComplete(() {
          _activeCount--;
          _pendingOrActive.remove(task.key);
          _drain();
        }),
      );
    }
  }
}

final prefetcherProvider = Provider<Prefetcher?>((ref) {
  final client = ref.watch(tacetClientProvider);
  if (client == null) return null;
  final prefetcher = Prefetcher(
    client,
    isQobuzAuthenticated: () =>
        ref.read(tacetSessionProvider).qobuzStatus?.authenticated ?? false,
  );
  ref.onDispose(prefetcher.dispose);
  return prefetcher;
});
