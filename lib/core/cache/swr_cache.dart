import 'dart:async';
import 'dart:collection';

/// Default staleness windows for Tacet REST endpoints (mirroring web's
/// TanStack Query staleTime tiers in `web/src/lib/query.ts`).
abstract final class SwrTtl {
  static const Duration library = Duration(minutes: 2);
  static const Duration discover = Duration(minutes: 10);
  static const Duration qobuz = Duration(minutes: 15);
}

class _SwrEntry {
  _SwrEntry({
    required this.value,
    required this.fetchedAt,
    required this.staleAfter,
  });

  final Object? value;
  final DateTime fetchedAt;
  final Duration staleAfter;
  bool forcedStale = false;

  bool isFresh(DateTime now) =>
      !forcedStale && now.difference(fetchedAt) < staleAfter;
}

/// In-memory Stale-While-Revalidate (SWR) cache with LRU eviction, in-flight
/// request deduplication, and prefix-based invalidation for SSE ETag updates.
class SwrCache {
  SwrCache({this.maxEntries = 150, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final int maxEntries;
  final DateTime Function() _clock;

  final LinkedHashMap<String, _SwrEntry> _entries =
      LinkedHashMap<String, _SwrEntry>();
  final Map<String, Future<Object?>> _inFlight = <String, Future<Object?>>{};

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

  /// Marks all cached entries starting with [prefix] as stale so the next read
  /// still serves cached data immediately while revalidating in the background.
  void markStaleByPrefix(String prefix) {
    for (final entry in _entries.entries) {
      if (entry.key.startsWith(prefix)) {
        entry.value.forcedStale = true;
      }
    }
  }

  /// Evicts all cached entries starting with [prefix] (e.g. on Qobuz logout).
  void invalidateByPrefix(String prefix) {
    _entries.removeWhere((k, _) => k.startsWith(prefix));
  }

  /// Evicts all cached entries.
  void clear() {
    _entries.clear();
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
    _entries.remove(key);
    _entries[key] = _SwrEntry(
      value: value,
      fetchedAt: _clock(),
      staleAfter: staleAfter,
    );
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }
}
