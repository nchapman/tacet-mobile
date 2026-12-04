import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

http.StreamedResponse _json(Object body, {int status = 200}) =>
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      headers: {'content-type': 'application/json'},
    );

String _frame(String event, Map<String, Object> payload) =>
    'event: $event\ndata: ${jsonEncode(payload)}\n\n';

Map<String, Object> _zoneJson({
  String zoneId = 'zone-1',
  int revision = 1,
  String state = 'paused',
  double positionSec = 0,
  double durationSec = 228,
  int currentIndex = 0,
  Map<String, Object>? track,
}) => {
  'zoneId': zoneId,
  'revision': revision,
  'state': state,
  'positionSec': positionSec,
  'positionUpdatedAt': '2026-01-01T00:00:00Z',
  'durationSec': durationSec,
  'volume': 42,
  'muted': false,
  'queue': <Object>[],
  'currentIndex': currentIndex,
  'gaplessArmed': false,
  'eventsActive': true,
  'renderer': {'id': 'r1', 'name': 'Kitchen', 'host': '192.168.1.20'},
  'currentTrack': ?track,
};

const _track = {
  'id': 't1',
  'source': 'local',
  'title': 'Daydreaming',
  'artist': 'Radiohead',
  'album': 'A Moon Shaped Pool',
  'durationSec': 384,
};

/// A Tacet server with just enough behaviour to drive the session: an SSE
/// stream the test writes frames to, and zone commands that answer with a
/// chosen zone snapshot or an error.
class _FakeServer {
  final sse = StreamController<List<int>>();
  final requests = <String>[];
  Map<String, Object> nextZone = _zoneJson();
  Object? nextError;

  late final TacetClient client = TacetClient(
    baseUrl: 'http://127.0.0.1:4320',
    httpClient: MockClient.streaming((request, _) async {
      final path = request.url.path;
      requests.add('${request.method} $path');
      if (path == '/api/v1/events') {
        return http.StreamedResponse(
          sse.stream,
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      if (nextError != null) {
        return _json({'error': nextError}, status: 500);
      }
      if (path.contains('/zones/')) return _json(nextZone);
      return _json(<String, Object>{});
    }),
  );

  void close() {
    client.close();
    sse.close();
  }
}

Future<ProviderContainer> _session(_FakeServer server) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tacetClientProvider.overrideWithValue(server.client),
    ],
  );
  // Reading the provider opens the SSE connection.
  container.read(tacetSessionProvider);
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  return container;
}

/// Pushes a frame and lets the session consume it.
Future<void> _deliver(_FakeServer server, String frame) async {
  server.sse.add(utf8.encode(frame));
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('a snapshot frame connects the session and loads its zones', () async {
    final server = _FakeServer();
    addTearDown(server.close);
    final container = await _session(server);
    addTearDown(container.dispose);

    expect(container.read(tacetSessionProvider).hasSnapshot, isFalse);
    await _deliver(
      server,
      _frame('snapshot', {
        'zones': [_zoneJson(), _zoneJson(zoneId: 'zone-2')],
        'settings': <String, Object>{'libraryScanIntervalMin': 30},
        'library': {'etag': 'e1'},
      }),
    );

    final state = container.read(tacetSessionProvider);
    expect(state.connected, isTrue);
    expect(state.hasSnapshot, isTrue);
    expect(state.zones.map((z) => z.zoneId), ['zone-1', 'zone-2']);
    expect(state.settings?.libraryScanIntervalMin, 30);
    // Zones are never auto-selected from the list; the user (or the local
    // player) picks one.
    expect(state.selectedZoneId, isNull);
  });

  test(
    'zone.playback frames update the zone and drop stale revisions',
    () async {
      final server = _FakeServer();
      addTearDown(server.close);
      final container = await _session(server);
      addTearDown(container.dispose);
      await _deliver(
        server,
        _frame('snapshot', {
          'zones': [_zoneJson(revision: 3)],
        }),
      );
      await container.read(tacetSessionProvider.notifier).selectZone('zone-1');

      await _deliver(
        server,
        _frame('zone.playback', {
          'zoneId': 'zone-1',
          'revision': 4,
          'state': 'playing',
          'positionSec': 42,
          'positionUpdatedAt': '2026-01-01T00:00:42Z',
          'durationSec': 384,
          'currentIndex': 1,
          'currentTrack': _track,
        }),
      );
      var zone = container.read(tacetSessionProvider).activeZone!;
      expect(zone.state, PlaybackState.playing);
      expect(zone.positionSec, 42);
      expect(zone.currentTrack?.title, 'Daydreaming');

      // A frame older than what we have is ignored, not applied.
      await _deliver(
        server,
        _frame('zone.playback', {
          'zoneId': 'zone-1',
          'revision': 2,
          'state': 'paused',
          'positionSec': 1,
          'positionUpdatedAt': '',
          'durationSec': 384,
          'currentIndex': 0,
        }),
      );
      zone = container.read(tacetSessionProvider).activeZone!;
      expect(zone.revision, 4);
      expect(zone.state, PlaybackState.playing);
    },
  );

  test(
    'transport commands target the active zone and merge the response',
    () async {
      final server = _FakeServer();
      addTearDown(server.close);
      final container = await _session(server);
      addTearDown(container.dispose);
      await _deliver(
        server,
        _frame('snapshot', {
          'zones': [_zoneJson()],
        }),
      );
      await container.read(tacetSessionProvider.notifier).selectZone('zone-1');
      server.nextZone = _zoneJson(
        revision: 5,
        state: 'playing',
        currentIndex: 1,
        track: _track,
      );

      await container
          .read(tacetSessionProvider.notifier)
          .transport(TransportAction.next);

      expect(
        server.requests,
        contains('POST /api/v1/zones/zone-1/transport/next'),
      );
      final zone = container.read(tacetSessionProvider).activeZone!;
      expect(zone.revision, 5);
      expect(zone.currentIndex, 1);
      expect(zone.currentTrack?.title, 'Daydreaming');
    },
  );

  test('a failed command surfaces as lastError instead of throwing', () async {
    final server = _FakeServer();
    addTearDown(server.close);
    final container = await _session(server);
    addTearDown(container.dispose);
    await _deliver(
      server,
      _frame('snapshot', {
        'zones': [_zoneJson()],
      }),
    );
    await container.read(tacetSessionProvider.notifier).selectZone('zone-1');
    server.nextError = {'code': 'zone_offline', 'message': 'Zone is offline'};

    // Fire-and-forget from a button: must complete normally.
    await container
        .read(tacetSessionProvider.notifier)
        .transport(TransportAction.play);

    final state = container.read(tacetSessionProvider);
    expect(state.lastError, 'Zone is offline');
    expect(state.activeZone!.revision, 1, reason: 'state is left untouched');

    container.read(tacetSessionProvider.notifier).clearError();
    expect(container.read(tacetSessionProvider).lastError, isNull);
  });

  test('a mistyped command response surfaces as lastError', () async {
    final server = _FakeServer();
    addTearDown(server.close);
    final container = await _session(server);
    addTearDown(container.dispose);
    await _deliver(
      server,
      _frame('snapshot', {
        'zones': [_zoneJson()],
      }),
    );
    await container.read(tacetSessionProvider.notifier).selectZone('zone-1');
    // A server bug, not a client one: the payload no longer parses.
    server.nextZone = {..._zoneJson(), 'revision': '3'};

    final confirmed = await container
        .read(tacetSessionProvider.notifier)
        .transport(TransportAction.play);

    expect(confirmed, isFalse);
    final state = container.read(tacetSessionProvider);
    expect(state.lastError, isNotEmpty);
    expect(state.activeZone!.revision, 1, reason: 'state is left untouched');
  });

  test(
    'a failure before the command is reported rather than escaping',
    () async {
      final server = _FakeServer();
      addTearDown(server.close);
      final container = await _session(server);
      addTearDown(container.dispose);
      await _deliver(
        server,
        _frame('snapshot', {
          'zones': [_zoneJson()],
        }),
      );
      // No zone is selected, so resolving one (here: the local player on a
      // fake server) fails before any HTTP command is sent.
      server.requests.clear();

      final confirmed = await container
          .read(tacetSessionProvider.notifier)
          .playSource(const AlbumQueueSource('album-1'));

      expect(confirmed, isFalse);
      expect(container.read(tacetSessionProvider).lastError, isNotEmpty);
      expect(server.requests.where((r) => r.contains('/play')), isEmpty);
    },
  );

  test('commands without an active zone send nothing', () async {
    final server = _FakeServer();
    addTearDown(server.close);
    final container = await _session(server);
    addTearDown(container.dispose);
    await _deliver(
      server,
      _frame('snapshot', {
        'zones': [_zoneJson()],
      }),
    );
    server.requests.clear();

    await container
        .read(tacetSessionProvider.notifier)
        .transport(TransportAction.play);
    await container.read(tacetSessionProvider.notifier).setVolume(10);

    expect(server.requests, isEmpty);
    expect(container.read(tacetSessionProvider).lastError, isNull);
  });

  test('describeSessionError keeps server messages and strips type noise', () {
    expect(
      describeSessionError(
        const TacetApiException(
          status: 409,
          code: 'conflict',
          message: 'Already queued',
        ),
      ),
      'Already queued',
    );
    expect(describeSessionError(Exception('boom')), 'boom');
    expect(describeSessionError(StateError('bad state')), 'bad state');
  });
}
