import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

ZoneSnapshot _zone(String id, String name, {String kind = 'upnp'}) =>
    ZoneSnapshot(
      zoneId: id,
      renderer: RendererInfo(
        id: 'r-$id',
        name: name,
        location: 'http://192.168.1.50/desc.xml',
        host: '192.168.1.50',
        model: 'Speaker',
        kind: kind,
        hasVolume: true,
        supportsSetNext: true,
        supportsSeek: true,
        supportsEvents: true,
      ),
      revision: 1,
      state: PlaybackState.stopped,
      positionSec: 0,
      positionUpdatedAt: '',
      durationSec: 0,
      volume: 50,
      muted: false,
      queue: const [],
      currentIndex: -1,
      currentTrack: null,
      gaplessArmed: false,
      eventsActive: true,
      repeat: PlaybackRepeatMode.off,
      shuffle: false,
    );

void main() {
  group('Safe zone selection (never defaults to network renderers)', () {
    test('activeZone is null when selectedZoneId is null even if network zones exist', () {
      final state = TacetSessionState(
        connected: true,
        selectedZoneId: null,
        zones: [
          _zone('upnp-living-room', 'Living Room DAC'),
          _zone('upnp-bedroom', 'Bedroom Speaker'),
        ],
      );

      expect(state.activeZone, isNull);
    });

    test('activeZone is null when selectedZoneId is offline instead of falling back to another zone', () {
      final state = TacetSessionState(
        connected: true,
        selectedZoneId: 'mobile-this-phone',
        zones: [
          _zone('upnp-living-room', 'Living Room DAC'),
          _zone('upnp-bedroom', 'Bedroom Speaker'),
        ],
      );

      expect(state.activeZone, isNull);
    });

    test(
      'activeZone returns the matching zone when selectedZoneId is present',
      () {
        final local = _zone(
          'mobile-this-phone',
          'This Android',
          kind: 'browser',
        );
        final state = TacetSessionState(
          connected: true,
          selectedZoneId: 'mobile-this-phone',
          zones: [_zone('upnp-living-room', 'Living Room DAC'), local],
        );

        expect(state.activeZone?.zoneId, 'mobile-this-phone');
      },
    );

    test('resolveSelectedZone never falls back to a network zone when current is null or missing', () {
      final zones = [
        _zone('upnp-living-room', 'Living Room DAC'),
        _zone('upnp-bedroom', 'Bedroom Speaker'),
      ];

      expect(TacetSessionNotifier.resolveSelectedZone(zones, null), isNull);
      expect(
        TacetSessionNotifier.resolveSelectedZone(zones, 'mobile-reconnecting'),
        'mobile-reconnecting',
      );
      expect(
        TacetSessionNotifier.resolveSelectedZone(zones, 'upnp-bedroom'),
        'upnp-bedroom',
      );
    });

    test('saved output blocks play, add and radio before snapshot', () async {
      SharedPreferences.setMockInitialValues({kSelectedZonePrefKey: 'saved'});
      final prefs = await SharedPreferences.getInstance();
      final commands = <String>[];
      final client = TacetClient(
        baseUrl: 'http://localhost',
        httpClient: MockClient((req) async {
          if (req.method != 'GET') commands.add(req.url.path);
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetClientProvider.overrideWithValue(client),
          localPlayerProvider.overrideWith(_StubLocalPlayerNotifier.new),
        ],
      );
      addTearDown(container.dispose);
      final session = container.read(tacetSessionProvider.notifier);
      const source = AlbumQueueSource('album');
      expect(await session.playSource(source), isFalse);
      expect(
        container.read(tacetSessionProvider).lastError,
        contains('saved output'),
      );
      expect(await session.addSource(source), isFalse);
      await expectLater(
        session.startRadio(kind: RadioSeedKind.album, id: 'album'),
        throwsA(isA<NoZoneSelectedException>()),
      );
      expect(commands, isEmpty);
      expect(prefs.getString(kSelectedZonePrefKey), 'saved');
    });

    test(
      'playSource preserves a newer selection made during local connection',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final commands = <String>[];
        final client = TacetClient(
          baseUrl: 'http://localhost',
          httpClient: MockClient((req) async {
            if (req.method != 'GET') commands.add(req.url.path);
            return http.Response('{}', 200);
          }),
        );
        addTearDown(client.close);
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(client),
            localPlayerProvider.overrideWith(_StubLocalPlayerNotifier.new),
          ],
        );
        addTearDown(container.dispose);
        final session = container.read(tacetSessionProvider.notifier);
        final playing = session.playSource(const AlbumQueueSource('album'));
        await session.selectZone('new');
        expect(await playing, isFalse);
        expect(commands, isEmpty);
        expect(container.read(tacetSessionProvider).selectedZoneId, 'new');
        expect(prefs.getString(kSelectedZonePrefKey), 'new');
      },
    );

    test(
      'first play accepts a phone selection still being persisted',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final requests = <String>[];
        final client = TacetClient(
          baseUrl: 'http://localhost',
          httpClient: MockClient((req) async {
            if (req.method == 'PUT') requests.add(req.url.path);
            return http.Response(jsonEncode(_zoneJson()), 200);
          }),
        );
        addTearDown(client.close);
        final c = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetClientProvider.overrideWithValue(client),
            localPlayerProvider.overrideWith(_StubLocalPlayerNotifier.new),
          ],
        );
        addTearDown(c.dispose);
        final session = c.read(tacetSessionProvider.notifier);
        final play = session.playSource(const AlbumQueueSource('album'));
        // The local player's connected frame resolves its waiters, then starts
        // selecting the phone before the waiting play continuation runs.
        final selection = session.selectZone('player-this-phone');
        expect(await play, isTrue);
        await selection;
        expect(requests, ['/api/v1/zones/player-this-phone/queue']);
      },
    );

    test('playSource auto-selects this phone local player when no zone is active (never a network speaker)', () async {
      SharedPreferences.setMockInitialValues({
        kServerUrlPrefKey: 'http://192.168.1.10:4320',
      });
      final prefs = await SharedPreferences.getInstance();
      String? playedPath;

      final mockHttp = MockClient((req) async {
        if (req.method == 'PUT' && req.url.path.endsWith('/queue')) {
          playedPath = req.url.path;
          return http.Response(
            jsonEncode({
              'zoneId': 'player-this-phone',
              'renderer': {
                'id': 'player-this-phone',
                'name': 'This Android',
                'location': '',
                'host': 'local',
                'kind': 'player',
                'hasVolume': true,
                'supportsSetNext': true,
                'supportsSeek': true,
                'supportsEvents': true,
              },
              'revision': 2,
              'state': 'playing',
              'positionSec': 0,
              'positionUpdatedAt': '2026-01-01T00:00:00Z',
              'durationSec': 180,
              'volume': 100,
              'muted': false,
              'queue': <Object>[],
              'currentIndex': 0,
              'gaplessArmed': false,
              'eventsActive': true,
              'repeat': 'off',
              'shuffle': false,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final client = TacetClient(
        baseUrl: 'http://192.168.1.10:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetClientProvider.overrideWithValue(client),
          localPlayerProvider.overrideWith(_StubLocalPlayerNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(tacetSessionProvider.notifier)
          .playSource(const AlbumQueueSource('qobuz:123'));

      expect(playedPath, '/api/v1/zones/player-this-phone/queue');
      expect(
        container.read(tacetSessionProvider).selectedZoneId,
        'player-this-phone',
      );
      expect(container.read(tacetSessionProvider).lastError, isNull);
    });

    test('startRadio forwards shelf candidates and tracks the suffixed loading key', () async {
      SharedPreferences.setMockInitialValues({
        kServerUrlPrefKey: 'http://192.168.1.10:4320',
      });
      final prefs = await SharedPreferences.getInstance();
      Map<String, dynamic>? radioBody;
      String? startingKeyDuringRequest;

      final mockHttp = MockClient((req) async {
        if (req.method == 'POST' && req.url.path.endsWith('/radio')) {
          radioBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'zone': _zoneJson(),
              'station': {
                'seedKind': 'album',
                'seedLabel': 'Kind of Blue',
                'trackCount': 25,
                'sourceCounts': {'shelf': 25},
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final client = TacetClient(
        baseUrl: 'http://192.168.1.10:4320',
        httpClient: mockHttp,
      );
      addTearDown(client.close);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetClientProvider.overrideWithValue(client),
          localPlayerProvider.overrideWith(_StubLocalPlayerNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final session = container.read(tacetSessionProvider.notifier);
      // Observe the loading key while the request is in flight.
      container.listen(tacetSessionProvider, (_, next) {
        if (next.startingRadioKey != null) {
          startingKeyDuringRequest = next.startingRadioKey;
        }
      });

      final station = await session.startRadio(
        kind: RadioSeedKind.album,
        id: 'local:abc',
        candidateAlbumIds: const ['local:a1', 'local:a2'],
        keySuffix: 'suggested',
      );

      expect(station?.seedLabel, 'Kind of Blue');
      expect(radioBody?['candidateAlbumIds'], ['local:a1', 'local:a2']);
      expect(radioBody?.containsKey('candidateArtistIds'), isFalse);
      expect(startingKeyDuringRequest, 'album:local:abc:suggested');
      expect(container.read(tacetSessionProvider).startingRadioKey, isNull);
      expect(
        container.read(tacetSessionProvider).selectedZoneId,
        'player-this-phone',
      );
    });
  });
}

/// Minimal playing-zone payload used to satisfy StartRadioResponse parsing.
Map<String, dynamic> _zoneJson() => {
  'zoneId': 'player-this-phone',
  'renderer': {
    'id': 'player-this-phone',
    'name': 'This Android',
    'location': '',
    'host': 'local',
    'kind': 'player',
    'hasVolume': true,
    'supportsSetNext': true,
    'supportsSeek': true,
    'supportsEvents': true,
  },
  'revision': 3,
  'state': 'playing',
  'positionSec': 0,
  'positionUpdatedAt': '2026-01-01T00:00:00Z',
  'durationSec': 180,
  'volume': 100,
  'muted': false,
  'queue': <Object>[],
  'currentIndex': 0,
  'gaplessArmed': false,
  'eventsActive': true,
  'repeat': 'off',
  'shuffle': false,
};

class _StubLocalPlayerNotifier extends LocalPlayerNotifier {
  @override
  LocalPlayerState build() => const LocalPlayerState(
    enabled: true,
    status: LocalPlayerStatus.connected,
    name: 'This Android',
    zoneId: 'player-this-phone',
  );

  @override
  Future<String?> ensureConnected({
    Duration timeout = const Duration(seconds: 4),
  }) async => 'player-this-phone';
}
