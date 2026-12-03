import 'dart:async';
import 'dart:collection';

import 'swr_disk_store.dart';

/// Default staleness windows for Tacet REST endpoints.
///
/// Library endpoints stay fresh for 15 minutes because SSE `library.updated` /
/// `etag` events and local mutations mark `/api/v1/library` stale immediately
/// on real changes — avoiding unnecessary double-fetches on prefetched data.
abstract final class SwrTtl {
  static const Duration library = Duration(minutes: 15);
  static const Duration discover = Duration(minutes: 30);
  static const Duration qobuz = Duration(minutes: 60);
}

class _SwrEntry {
  _SwrEntry({
    required this.value,
    required this.fetchedAt,
    required this.staleAfter,
    this.forcedStale = false,
  });

  final Object? value;
  final DateTime fetchedAt;
  final Duration staleAfter;
  bool forcedStale;

  bool isFresh(DateTime now) =>
      !forcedStale && now.difference(fetchedAt) < staleAfter;
}

/// In-memory + optional disk-backed Stale-While-Revalidate (SWR) cache with
/// LRU eviction, in-flight request deduplication, and prefix-based invalidation
/// for SSE ETag updates.
class SwrCache {
  SwrCache({this.maxEntries = 150, DateTime Function()? clock, this._diskStore})
    : _clock = clock ?? DateTime.now;

  final int maxEntries;
  final DateTime Function() _clock;
  final SwrDiskStore? _diskStore;

  final LinkedHashMap<String, _SwrEntry> _entries =
      LinkedHashMap<String, _SwrEntry>();
  final Map<String, Future<Object?>> _inFlight = <String, Future<Object?>>{};
  final Set<String> _notFoundKeys = <String>{};
  int _epoch = 0;

  /// Builds a deterministic cache key from an API path and query parameters.
  static String keyFor(String path, [Map<String, Object?>? query]) {
    if (query == null || query.isEmpty) return path;
    final keys = query.keys.where((k) => query[k] != null).toList()..sort();
    if (keys.isEmpty) return path;
    final params = keys
        .map((k) => '$k=${Uri.encodeQueryComponent('${query[k]}')}')
        .join('&');
    return '$path?$params';
  }

  /// Synchronously returns cached data if present (fresh or stale).
  T? peek<T>(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    _entries[key] = entry; // refresh LRU position
    return entry.value as T;
  }

  /// Whether [key] is present in the cache and not yet stale.
  bool isFresh(String key) {
    final entry = _entries[key];
    if (entry == null) return false;
    return entry.isFresh(_clock());
  }

  /// Returns cached data immediately on a hit; if stale, kicks off a
  /// deduplicated background revalidation and invokes [onRevalidated] when
  /// fresh data arrives. On a cold miss (or [forceRefresh]), awaits the network
  /// fetch directly.
  Future<T> fetch<T>(
    String key,
    Future<T> Function() fetcher, {
    Duration staleAfter = SwrTtl.library,
    bool forceRefresh = false,
    void Function(T fresh)? onRevalidated,
  }) async {
    final entry = _entries[key];
    if (!forceRefresh && entry != null) {
      // Touch LRU position
      _entries.remove(key);
      _entries[key] = entry;

      final cached = entry.value as T;
      if (!entry.isFresh(_clock())) {
        // Revalidate silently in the background; preserve stale data on error.
        unawaited(
          _runDeduplicated<T>(key, fetcher, staleAfter)
              .then((fresh) {
                onRevalidated?.call(fresh);
              })
              .catchError((Object _) {}),
        );
      }
      return cached;
    }

    return _runDeduplicated<T>(key, fetcher, staleAfter);
  }

  /// SWR stream suitable for Riverpod [StreamProvider]: yields cached data
  /// immediately if present, then yields fresh data if a revalidation was
  /// needed (or if it was a cold miss).
  Stream<T> watch<T>(
    String key,
    Future<T> Function() fetcher, {
    Duration staleAfter = SwrTtl.library,
    bool forceRefresh = false,
  }) async* {
    final entry = _entries[key];
    if (!forceRefresh && entry != null) {
      _entries.remove(key);
      _entries[key] = entry;
      yield entry.value as T;

      if (entry.isFresh(_clock())) {
        return;
      }
      try {
        final fresh = await _runDeduplicated<T>(key, fetcher, staleAfter);
        yield fresh;
      } catch (_) {
        // Keep serving the stale cached value when background revalidation fails.
      }
      return;
    }

    final fresh = await _runDeduplicated<T>(key, fetcher, staleAfter);
    yield fresh;
  }

  /// Disk-backed SWR fetch for JSON endpoints.
  ///
  /// Lookup order when [!forceRefresh]:
  /// 1. L1 RAM hit → returns immediately; if stale (past [staleAfter] or
  ///    marked stale), revalidates in the background and calls [onRevalidated].
  /// 2. L2 disk hit → decodes and promotes to L1, returns immediately; if
  ///    stale, revalidates in the background and calls [onRevalidated].
  /// 3. Cold miss → fetches from network, caches in L1 + L2, returns fresh.
  Future<T> fetchJson<T>(
    String key,
    Future<Map<String, dynamic>> Function() fetchJson,
    T Function(Map<String, dynamic> json) fromJson, {
    Duration staleAfter = SwrTtl.library,
    bool forceRefresh = false,
    void Function(T fresh)? onRevalidated,
  }) async {
    if (!forceRefresh) {
      final entry = _entries[key];
      if (entry != null) {
        _entries.remove(key);
        _entries[key] = entry;
        final cached = entry.value as T;
        if (!entry.isFresh(_clock())) {
          unawaited(
            _runJsonDeduplicated<T>(key, fetchJson, fromJson, staleAfter)
                .then((fresh) {
                  onRevalidated?.call(fresh);
                })
                .catchError((Object _) {}),
          );
        }
        return cached;
      }

      final diskHydrated = await _hydrateFromDisk<T>(key, fromJson);
      if (diskHydrated != null) {
        final cached = diskHydrated.value as T;
        if (!diskHydrated.isFresh(_clock())) {
          unawaited(
            _runJsonDeduplicated<T>(key, fetchJson, fromJson, staleAfter)
                .then((fresh) {
                  onRevalidated?.call(fresh);
                })
                .catchError((Object _) {}),
          );
        }
        return cached;
      }
    }

    return _runJsonDeduplicated<T>(key, fetchJson, fromJson, staleAfter);
  }

  /// Disk-backed SWR stream for JSON endpoints (ideal for Riverpod
  /// `StreamProvider`). Yields cached L1 or L2 data immediately, then yields
  /// fresh data live if the cached entry was stale (e.g. past 2-min TTL or
  /// marked stale by SSE), or yields the network result on a cold miss.
  Stream<T> watchJson<T>(
    String key,
    Future<Map<String, dynamic>> Function() fetchJson,
    T Function(Map<String, dynamic> json) fromJson, {
    Duration staleAfter = SwrTtl.library,
    bool forceRefresh = false,
  }) async* {
    if (!forceRefresh) {
      var entry = _entries[key];
      if (entry != null) {
        _entries.remove(key);
        _entries[key] = entry;
      } else {
        entry = await _hydrateFromDisk<T>(key, fromJson);
      }

      if (entry != null) {
        yield entry.value as T;
        if (entry.isFresh(_clock())) {
          return;
        }
        try {
          final fresh = await _runJsonDeduplicated<T>(
            key,
            fetchJson,
            fromJson,
            staleAfter,
          );
          yield fresh;
        } catch (_) {
          // Keep serving the cached value when background revalidation fails.
        }
        return;
      }
    }

    final fresh = await _runJsonDeduplicated<T>(
      key,
      fetchJson,
      fromJson,
      staleAfter,
    );
    yield fresh;
  }

  /// Negative-cache marker for 404 lookups (e.g. non-library `qobuz:` albums
  /// checked against `/api/v1/library/albums/...`). Cleared on prefix
  /// invalidation, staleness, clear, or when the key is later populated.
  void markNotFound(String key) {
    _notFoundKeys.add(key);
  }

  bool isMarkedNotFound(String key) => _notFoundKeys.contains(key);

  /// Marks all cached entries starting with [prefix] as stale so the next read
  /// still serves cached data immediately while revalidating in the background.
  void markStaleByPrefix(String prefix) {
    _notFoundKeys.removeWhere((k) => k.startsWith(prefix));
    for (final entry in _entries.entries) {
      if (entry.key.startsWith(prefix)) {
        entry.value.forcedStale = true;
      }
    }
    final disk = _diskStore;
    if (disk != null) {
      unawaited(disk.markStaleByPrefix(prefix));
    }
  }

  /// Evicts all cached entries starting with [prefix] (e.g. on Qobuz logout).
  void invalidateByPrefix(String prefix) {
    _epoch++;
    _notFoundKeys.removeWhere((k) => k.startsWith(prefix));
    _entries.removeWhere((k, _) => k.startsWith(prefix));
    final disk = _diskStore;
    if (disk != null) {
      unawaited(disk.invalidateByPrefix(prefix));
    }
  }

  /// Writes a server-confirmed value into the in-memory cache as a fresh
  /// entry so readers of [key] observe it immediately (web's `setQueryData`).
  /// Used after mutations whose response carries the updated resource. The
  /// next regular fetch persists it to disk.
  void put<T>(String key, T value, {Duration? staleAfter}) {
    _notFoundKeys.remove(key);
    _putEntry(
      key,
      _SwrEntry(
        value: value,
        fetchedAt: _clock(),
        staleAfter: staleAfter ?? SwrTtl.library,
      ),
    );
  }

  /// Evicts all cached entries.
  void clear() {
    _epoch++;
    _notFoundKeys.clear();
    _entries.clear();
    final disk = _diskStore;
    if (disk != null) {
      unawaited(disk.clear());
    }
  }

  void dispose() {
    _diskStore?.dispose();
  }

  Future<_SwrEntry?> _hydrateFromDisk<T>(
    String key,
    T Function(Map<String, dynamic> json) fromJson,
  ) async {
    final disk = _diskStore;
    if (disk == null) return null;
    final startEpoch = _epoch;
    final diskEntry = await disk.read(key);
    if (diskEntry == null) return null;
    // Do not resurrect invalidated keys or overwrite a fresher L1 entry that
    // arrived while awaiting disk I/O.
    if (_epoch != startEpoch || _entries.containsKey(key)) {
      return _entries[key];
    }
    try {
      final decoded = fromJson(diskEntry.payload);
      final entry = _SwrEntry(
        value: decoded,
        fetchedAt: diskEntry.fetchedAt,
        staleAfter: diskEntry.staleAfter,
        forcedStale: diskEntry.forcedStale,
      );
      _putEntry(key, entry);
      return entry;
    } catch (_) {
      // Schema mismatch or corrupt cached payload — drop only this key.
      unawaited(disk.delete(key));
      return null;
    }
  }

  Future<T> _runJsonDeduplicated<T>(
    String key,
    Future<Map<String, dynamic>> Function() fetchJson,
    T Function(Map<String, dynamic> json) fromJson,
    Duration staleAfter,
  ) {
    final existing = _inFlight[key];
    if (existing != null) {
      return existing.then((v) => v as T);
    }

    final future = fetchJson()
        .then<Object?>((json) {
          final value = fromJson(json);
          final now = _clock();
          _putEntry(
            key,
            _SwrEntry(value: value, fetchedAt: now, staleAfter: staleAfter),
          );
          final disk = _diskStore;
          if (disk != null) {
            unawaited(
              disk.write(
                key,
                SwrDiskEntry(
                  payload: json,
                  fetchedAt: now,
                  staleAfter: staleAfter,
                ),
              ),
            );
          }
          return value;
        })
        .whenComplete(() {
          _inFlight.remove(key);
        });

    _inFlight[key] = future;
    return future.then((v) => v as T);
  }

  Future<T> _runDeduplicated<T>(
    String key,
    Future<T> Function() fetcher,
    Duration staleAfter,
  ) {
    final existing = _inFlight[key];
    if (existing != null) {
      return existing.then((v) => v as T);
    }

    final future = fetcher()
        .then<Object?>((value) {
          _put(key, value, staleAfter);
          return value;
        })
        .whenComplete(() {
          _inFlight.remove(key);
        });

    _inFlight[key] = future;
    return future.then((v) => v as T);
  }

  void _put(String key, Object? value, Duration staleAfter) {
    _putEntry(
      key,
      _SwrEntry(value: value, fetchedAt: _clock(), staleAfter: staleAfter),
    );
  }

  void _putEntry(String key, _SwrEntry entry) {
    _notFoundKeys.remove(key);
    _entries.remove(key);
    _entries[key] = entry;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }
}

/// Wraps a callback-based SWR fetch (which returns cached data immediately and
/// invokes `onRevalidated` when background revalidation finishes) into a
/// [Stream] for Riverpod `StreamProvider`s so screens live-swap in place.
Stream<T> swrLiveStream<T>(
  Future<T> Function(void Function(T fresh) onRevalidated) load,
) {
  late final StreamController<T> controller;
  controller = StreamController<T>(
    onCancel: () {
      if (!controller.isClosed) {
        unawaited(controller.close());
      }
    },
  );
  var initialDelivered = false;
  T? bufferedFresh;

  void emitFresh(T fresh) {
    if (controller.isClosed) return;
    if (!initialDelivered) {
      bufferedFresh = fresh;
      return;
    }
    controller.add(fresh);
  }

  load(emitFresh).then(
    (initial) {
      if (controller.isClosed) return;
      initialDelivered = true;
      controller.add(initial);
      final pending = bufferedFresh;
      bufferedFresh = null;
      if (pending != null) {
        controller.add(pending);
      }
    },
    onError: (Object error, StackTrace stackTrace) {
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    },
  );

  return controller.stream;
}
