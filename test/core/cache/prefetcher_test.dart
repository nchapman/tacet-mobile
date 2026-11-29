import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/cache/prefetcher.dart';
import 'package:tacet_mobile/core/cache/swr_cache.dart';

void main() {
  group('Prefetcher', () {
    test('skips keys that are already fresh in SwrCache', () async {
      final cache = SwrCache();
      await cache.fetch<String>('/api/v1/library/albums', () async => 'cached');
      final client = TacetClient(
        baseUrl: 'http://localhost:4320',
        cache: cache,
      );
      addTearDown(client.close);

      final prefetcher = Prefetcher(client);
      addTearDown(prefetcher.dispose);

      var ran = false;
      prefetcher.schedule('/api/v1/library/albums', () async {
        ran = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(ran, isFalse);
    });

    test(
      'caps concurrent prefetches to maxConcurrent and prioritizes intent',
      () async {
        final client = TacetClient(baseUrl: 'http://localhost:4320');
        addTearDown(client.close);

        final prefetcher = Prefetcher(client, maxConcurrent: 2);
        addTearDown(prefetcher.dispose);

        var inFlight = 0;
        var peakInFlight = 0;
        final order = <String>[];
        final c1 = Completer<void>();
        final c2 = Completer<void>();

        prefetcher.schedule('low-1', () async {
          inFlight++;
          if (inFlight > peakInFlight) peakInFlight = inFlight;
          order.add('low-1');
          await c1.future;
          inFlight--;
        });
        prefetcher.schedule('low-2', () async {
          inFlight++;
          if (inFlight > peakInFlight) peakInFlight = inFlight;
          order.add('low-2');
          await c2.future;
          inFlight--;
        });
        // Queued behind low-1 and low-2
        prefetcher.schedule('low-3', () async {
          order.add('low-3');
        });
        // High-priority intent should jump ahead of low-3
        prefetcher.schedule('intent-album', () async {
          order.add('intent-album');
        }, highPriority: true);

        expect(peakInFlight, 2);
        c1.complete();
        c2.complete();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(order, ['low-1', 'low-2', 'intent-album', 'low-3']);
      },
    );

    test(
      'deduplicates duplicate scheduled keys and cancels on dispose',
      () async {
        final client = TacetClient(baseUrl: 'http://localhost:4320');
        addTearDown(client.close);

        final prefetcher = Prefetcher(client, maxConcurrent: 1);
        final gate = Completer<void>();
        var secondRan = 0;

        prefetcher.schedule('first', () => gate.future);
        prefetcher.schedule('second', () async {
          secondRan++;
        });
        prefetcher.schedule('second', () async {
          secondRan++;
        });

        prefetcher.dispose();
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(secondRan, 0);
      },
    );
  });
}
