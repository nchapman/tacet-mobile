import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/cache/swr_cache.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

http.StreamedResponse _jsonResponse(Object body) => http.StreamedResponse(
  Stream.value(utf8.encode(jsonEncode(body))),
  200,
  headers: {'content-type': 'application/json'},
);

String _frame(String event, Map<String, Object> payload) =>
    'event: $event\ndata: ${jsonEncode(payload)}\n\n';

void main() {
  test('playlists.updated SSE bumps playlistsRevision and invalidates the playlist cache', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    // Frames the session's SSE connection will receive, in order. The body
    // ends after the frames so nothing keeps the test's event loop alive.
    final sseFrames = StreamController<List<int>>();
    addTearDown(sseFrames.close);
    var listFetches = 0;
    var sseSubscriptions = 0;
    final client = TacetClient(
      baseUrl: 'http://127.0.0.1:4320',
      httpClient: MockClient.streaming((request, _) async {
        if (request.url.path == '/api/v1/events') {
          sseSubscriptions++;
          return http.StreamedResponse(
            sseFrames.stream,
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.url.path == '/api/v1/playlists' &&
            request.method == 'GET') {
          listFetches++;
          return _jsonResponse({'playlists': <Object>[], 'total': 0});
        }
        return _jsonResponse(<String, Object>{});
      }),
    );
    addTearDown(client.close);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tacetClientProvider.overrideWithValue(client),
      ],
    );
    // Listening (not just reading) keeps the notifier mounted so its SSE
    // subscription stays alive for the duration of the test.
    final sub = container.listen(tacetSessionProvider, (_, _) {});
    addTearDown(sub.close);
    // The mock's send() path settles on a real timer tick.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(sseSubscriptions, 1);

    Future<PlaylistsResponse> fetchList() {
      return client.cache.fetchJson<PlaylistsResponse>(
        SwrCache.keyFor('/api/v1/playlists'),
        () => client.requestJson('/api/v1/playlists'),
        PlaylistsResponse.fromJson,
      );
    }

    // Warm the cache: first call hits the network, second is served fresh.
    await fetchList();
    await fetchList();
    expect(listFetches, 1);
    expect(container.read(tacetSessionProvider).playlistsRevision, 0);

    sseFrames.add(
      utf8.encode(_frame('playlists.updated', {'playlistId': 'pl-1'})),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(tacetSessionProvider).playlistsRevision, 1);

    // The cached list was invalidated, so the next read refetches.
    await fetchList();
    expect(listFetches, 2);

    sseFrames.add(
      utf8.encode(
        _frame('playlists.updated', {'playlistId': 'pl-2', 'deleted': true}),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(tacetSessionProvider).playlistsRevision, 2);

    // Dispose first so the SSE connection (and its inactivity timer /
    // reconnect backoff) is torn down before the test's event loop drains.
    container.dispose();
  });
}
