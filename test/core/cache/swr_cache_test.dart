import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/cache/swr_cache.dart';
import 'package:tacet_mobile/core/cache/swr_disk_store.dart';

void main() {
  test(
    'put writes a fresh server copy that readers observe immediately',
    () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final cache = SwrCache(clock: () => now);
      var calls = 0;
      await cache.fetch<String>('/api/v1/playlists/p1', () async {
        calls++;
        return 'stale';
      }, staleAfter: const Duration(minutes: 15));

      // A mutation's response is written back (web's setQueryData)…
      cache.put('/api/v1/playlists/p1', 'fresh');
      // …and the next read sees it without a network fetch.
      now = now.add(const Duration(minutes: 1));
      final read = await cache.fetch<String>('/api/v1/playlists/p1', () async {
        calls++;
        return 'refetched';
      }, staleAfter: const Duration(minutes: 15));
      expect(read, 'fresh');
      expect(calls, 1);
      // The entry is stamped at put() time: it ages out like any other entry.
      now = now.add(const Duration(minutes: 30));
      final stale = await cache.fetch<String>('/api/v1/playlists/p1', () async {
        calls++;
        return 'refetched';
      }, staleAfter: const Duration(minutes: 15));
      expect(stale, 'fresh', reason: 'stale-while-revalidate returns the copy');
      expect(calls, 2);
    },
  );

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

  group('Disk-backed SWR (FileSwrDiskStore + fetchJson + swrLiveStream)', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tacet_swr_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'hydrates fresh entry from disk across restart with zero network calls',
      () async {
        var now = DateTime(2026, 4, 1, 12, 0, 0);
        final store1 = FileSwrDiskStore(
          directoryProvider: () async => tempDir,
          clock: () => now,
        );
        final cache1 = SwrCache(clock: () => now, diskStore: store1);

        final v1 = await cache1.fetchJson<String>(
          '/api/v1/library/albums',
          () async => {'title': 'Kind of Blue'},
          (json) => json['title'] as String,
          staleAfter: SwrTtl.library,
        );
        expect(v1, 'Kind of Blue');
        await store1.flush();

        // Simulate cold app restart 30s later (within 2-min library TTL).
        now = now.add(const Duration(seconds: 30));
        final store2 = FileSwrDiskStore(
          directoryProvider: () async => tempDir,
          clock: () => now,
        );
        final cache2 = SwrCache(clock: () => now, diskStore: store2);
        var networkCalls = 0;

        final v2 = await cache2.fetchJson<String>(
          '/api/v1/library/albums',
          () async {
            networkCalls++;
            return {'title': 'Updated'};
          },
          (json) => json['title'] as String,
          staleAfter: SwrTtl.library,
        );

        expect(v2, 'Kind of Blue');
        expect(networkCalls, 0);
      },
    );

    test('past library TTL serves disk entry immediately and live-swaps via swrLiveStream', () async {
      var now = DateTime(2026, 4, 1, 12, 0, 0);
      final store1 = FileSwrDiskStore(
        directoryProvider: () async => tempDir,
        clock: () => now,
      );
      final cache1 = SwrCache(clock: () => now, diskStore: store1);

      await cache1.fetchJson<String>(
        '/api/v1/library/albums',
        () async => {'title': 'Stale Album'},
        (json) => json['title'] as String,
        staleAfter: SwrTtl.library,
      );
      await store1.flush();

      // Simulate app restart 20 minutes later (past 15-min SwrTtl.library).
      now = now.add(const Duration(minutes: 20));
      final store2 = FileSwrDiskStore(
        directoryProvider: () async => tempDir,
        clock: () => now,
      );
      final cache2 = SwrCache(clock: () => now, diskStore: store2);

      final emitted = <String>[];
      final done = Completer<void>();
      final sub =
          swrLiveStream<String>(
            (onRevalidated) => cache2.fetchJson<String>(
              '/api/v1/library/albums',
              () async => {'title': 'Fresh Album'},
              (json) => json['title'] as String,
              staleAfter: SwrTtl.library,
              onRevalidated: onRevalidated,
            ),
          ).listen((val) {
            emitted.add(val);
            if (emitted.length == 2 && !done.isCompleted) done.complete();
          });

      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();

      expect(emitted, ['Stale Album', 'Fresh Album']);
    });

    test('invalidateByPrefix removes entries from both RAM and disk', () async {
      final store = FileSwrDiskStore(directoryProvider: () async => tempDir);
      final cache = SwrCache(diskStore: store);

      await cache.fetchJson<String>(
        '/api/v1/library/albums',
        () async => {'v': '1'},
        (j) => j['v'] as String,
      );
      await cache.fetchJson<String>(
        '/api/v1/discover',
        () async => {'v': 'd'},
        (j) => j['v'] as String,
      );
      await store.flush();

      cache.invalidateByPrefix('/api/v1/library');
      await store.flush();

      expect(await store.read('/api/v1/library/albums'), isNull);
      expect(await store.read('/api/v1/discover'), isNotNull);
    });

    test(
      'recovers cleanly from corrupt disk payload by re-fetching from network',
      () async {
        final store = FileSwrDiskStore(directoryProvider: () async => tempDir);
        final cache = SwrCache(diskStore: store);

        await cache.fetchJson<String>(
          '/api/v1/library/albums',
          () async => {'wrong_field': 123},
          (j) => j['wrong_field'].toString(),
        );
        await store.flush();

        // Fresh cache expecting a different schema — fromJson throws, so it
        // drops the bad disk entry and fetches fresh from network.
        final cache2 = SwrCache(
          diskStore: FileSwrDiskStore(directoryProvider: () async => tempDir),
        );
        final res = await cache2.fetchJson<int>(
          '/api/v1/library/albums',
          () async => {'count': 42},
          (j) => j['count'] as int,
        );
        expect(res, 42);
      },
    );

    test(
      'fnv1a64Hex always produces 16 lowercase hex chars (never negative)',
      () {
        final hexPattern = RegExp(r'^[0-9a-f]{16}$');
        for (var i = 0; i < 64; i++) {
          final h = FileSwrDiskStore.fnv1a64Hex('/api/v1/library/albums/$i');
          expect(hexPattern.hasMatch(h), isTrue, reason: 'Bad hash: $h');
        }
        expect(
          hexPattern.hasMatch(
            FileSwrDiskStore.fnv1a64Hex('http://192.168.68.100:4320'),
          ),
          isTrue,
        );
      },
    );

    test('corrupt single-key payload deletes only that key, not sibling prefix keys', () async {
      final store = FileSwrDiskStore(directoryProvider: () async => tempDir);
      final cache = SwrCache(diskStore: store);

      await cache.fetchJson<String>(
        '/api/v1/library/albums',
        () async => {'wrong': 1},
        (j) => j['wrong'].toString(),
      );
      await cache.fetchJson<String>(
        '/api/v1/library/albums/keep-me',
        () async => {'title': 'Survives'},
        (j) => j['title'] as String,
      );
      await store.flush();

      final cache2 = SwrCache(
        diskStore: FileSwrDiskStore(directoryProvider: () async => tempDir),
      );
      final recovered = await cache2.fetchJson<int>(
        '/api/v1/library/albums',
        () async => {'count': 7},
        (j) => j['count'] as int,
      );
      expect(recovered, 7);

      // Sibling key under /api/v1/library/albums prefix must still be on disk.
      var siblingNetworkCalls = 0;
      final sibling = await cache2.fetchJson<String>(
        '/api/v1/library/albums/keep-me',
        () async {
          siblingNetworkCalls++;
          return {'title': 'Refetched'};
        },
        (j) => j['title'] as String,
      );
      expect(sibling, 'Survives');
      expect(siblingNetworkCalls, 0);
    });

    test('serialized disk write followed by invalidateByPrefix never resurrects key', () async {
      final store = FileSwrDiskStore(directoryProvider: () async => tempDir);
      final w = store.write(
        '/api/v1/library/albums',
        SwrDiskEntry(
          payload: {'v': 1},
          fetchedAt: DateTime(2026, 4, 1),
          staleAfter: SwrTtl.library,
        ),
      );
      final inv = store.invalidateByPrefix('/api/v1/library');
      await Future.wait([w, inv]);
      expect(await store.read('/api/v1/library/albums'), isNull);
    });
  });
}
