import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/cache/swr_cache.dart';

void main() {
  test('fresh hit returns cached value without invoking fetcher', () async {
    var now = DateTime(2026, 1, 1, 12, 0, 0);
    final cache = SwrCache(clock: () => now);
    var calls = 0;

    final first = await cache.fetch<String>('/api/v1/library/albums', () async {
      calls++;
      return 'v1';
    }, staleAfter: const Duration(minutes: 2));

    now = now.add(const Duration(seconds: 30));
    final second = await cache.fetch<String>(
      '/api/v1/library/albums',
      () async {
        calls++;
        return 'v2';
      },
      staleAfter: const Duration(minutes: 2),
    );

    expect(first, 'v1');
    expect(second, 'v1');
    expect(calls, 1);
  });

  test('stale hit returns cached value immediately and revalidates', () async {
    var now = DateTime(2026, 1, 1, 12, 0, 0);
    final cache = SwrCache(clock: () => now);

    await cache.fetch<String>(
      '/api/v1/library/albums',
      () async => 'v1',
      staleAfter: const Duration(minutes: 2),
    );

    now = now.add(const Duration(minutes: 5));
    final revalidated = Completer<String>();

    final immediate = await cache.fetch<String>(
      '/api/v1/library/albums',
      () async => 'v2',
      staleAfter: const Duration(minutes: 2),
      onRevalidated: revalidated.complete,
    );

    expect(immediate, 'v1');
    expect(await revalidated.future, 'v2');
    expect(cache.peek<String>('/api/v1/library/albums'), 'v2');
  });

  test('deduplicates concurrent in-flight requests for the same key', () async {
    final cache = SwrCache();
    final completer = Completer<String>();
    var calls = 0;

    Future<String> fetcher() {
      calls++;
      return completer.future;
    }

    final f1 = cache.fetch<String>('/api/v1/discover', fetcher);
    final f2 = cache.fetch<String>('/api/v1/discover', fetcher);
    completer.complete('shared');

    expect(await Future.wait([f1, f2]), ['shared', 'shared']);
    expect(calls, 1);
  });

  test('watch stream yields stale data then fresh revalidated data', () async {
    var now = DateTime(2026, 1, 1, 12, 0, 0);
    final cache = SwrCache(clock: () => now);

    await cache.fetch<String>(
      '/api/v1/library/artists',
      () async => 'old',
      staleAfter: const Duration(minutes: 1),
    );

    now = now.add(const Duration(minutes: 2));
    final emitted = await cache
        .watch<String>(
          '/api/v1/library/artists',
          () async => 'fresh',
          staleAfter: const Duration(minutes: 1),
        )
        .toList();

    expect(emitted, ['old', 'fresh']);
  });

  test(
    'markStaleByPrefix triggers background revalidation on next read',
    () async {
      final cache = SwrCache();
      await cache.fetch<String>('/api/v1/library/albums', () async => 'v1');
      await cache.fetch<String>('/api/v1/discover', () async => 'd1');

      cache.markStaleByPrefix('/api/v1/library');

      expect(cache.isFresh('/api/v1/library/albums'), isFalse);
      expect(cache.isFresh('/api/v1/discover'), isTrue);
      expect(cache.peek<String>('/api/v1/library/albums'), 'v1');
    },
  );

  test('LRU eviction bounds cache size to maxEntries', () async {
    final cache = SwrCache(maxEntries: 2);
    await cache.fetch<String>('k1', () async => '1');
    await cache.fetch<String>('k2', () async => '2');
    cache.peek<String>('k1'); // touch k1 so k2 becomes least-recently used
    await cache.fetch<String>('k3', () async => '3');

    expect(cache.peek<String>('k1'), '1');
    expect(cache.peek<String>('k2'), isNull);
    expect(cache.peek<String>('k3'), '3');
  });
}
