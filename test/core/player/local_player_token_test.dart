import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/player/local_audio_engine.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/player/player_credentials.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/storage/secure_store.dart';

import '../../support/fake_audio_backend.dart';

class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

class _Servers extends ServerConnectionNotifier {
  _Servers(this.primary);
  final String primary;
  @override
  ServerConnectionState build() =>
      ServerConnectionState(serverUrl: primary, primaryServerUrl: primary);
  void use(String url, {String? primary}) => state = ServerConnectionState(
    serverUrl: url,
    primaryServerUrl: primary ?? url,
  );
}

/// Both REST and SSE go to this fixture (the command stream has its own client).
class _PlayerServer {
  _PlayerServer(this.http) {
    http.listen(_answer);
  }
  final HttpServer http;
  final registrations = <(String, String?)>[];
  final streams = <HttpResponse>[];
  final unregistered = Completer<void>();
  String get url => 'http://127.0.0.1:${http.port}';
  static Future<_PlayerServer> start() async {
    final s = _PlayerServer(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => s.http.close(force: true));
    return s;
  }

  Future<void> _answer(HttpRequest req) async {
    final route = req.uri.pathSegments.first;
    if (req.method == 'POST' && req.uri.path.endsWith('/players')) {
      final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
      registrations.add((
        route,
        req.headers.value(HttpHeaders.authorizationHeader),
      ));
      req.response.write(
        jsonEncode({
          'zoneId': 'player:${body['playerId']}',
          'token': 'token-${route == 'alias' ? 'a' : route}',
          'renderer': {'id': 'phone', 'name': 'Phone'},
        }),
      );
    } else if (req.uri.path.endsWith('/commands')) {
      streams.add(req.response);
      req.response.bufferOutput = false;
      req.response.headers.contentType = ContentType('text', 'event-stream');
      req.response.write('event: connected\ndata: {}\n\n');
      await req.response.flush();
      return;
    } else if (req.method == 'DELETE') {
      if (!unregistered.isCompleted) unregistered.complete();
      req.response.write('{}');
    } else {
      req.response.statusCode = 404;
    }
    await req.response.close();
  }
}

Future<ProviderContainer> _container(
  _PlayerServer server,
  SecureStore store, {
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final shared = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(shared),
      secureStorageProvider.overrideWithValue(store),
      serverConnectionProvider.overrideWith(() => _Servers('${server.url}/a')),
      tacetSessionProvider.overrideWith(_IdleSession.new),
      localAudioEngineFactoryProvider.overrideWithValue(
        ({
          required resolveUrl,
          required onReportState,
          backend,
          audioHandler,
        }) => LocalAudioEngine(
          resolveUrl: resolveUrl,
          onReportState: onReportState,
          backend: FakeAudioBackend(),
          audioHandler: audioHandler,
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _waitStatus(ProviderContainer c, LocalPlayerStatus status) async {
  final ready = Completer<void>();
  final sub = c.listen(localPlayerProvider, (_, next) {
    if (next.status == status && !ready.isCompleted) ready.complete();
  }, fireImmediately: true);
  try {
    await ready.future.timeout(
      const Duration(seconds: 3),
      onTimeout: () => throw StateError(
        'Expected $status, got ${c.read(localPlayerProvider).status}: ${c.read(localPlayerProvider).error}',
      ),
    );
  } finally {
    sub.close();
  }
}

class _SlowStore extends InMemorySecureStore {
  final writing = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> write(String key, String value) async {
    if (!writing.isCompleted) writing.complete();
    await release.future;
    await super.write(key, value);
  }
}

void main() {
  test(
    'an upgrade scrubs unscoped tokens even with the player disabled',
    () async {
      final s = await _PlayerServer.start();
      final store = InMemorySecureStore({kMobilePlayerTokenKey: 'old-secure'});
      final c = await _container(
        s,
        store,
        prefs: {
          kMobilePlayerTokenPrefKey: 'old-plain',
          kMobilePlayerEnabledPrefKey: false,
        },
      );
      expect(c.read(localPlayerProvider).enabled, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(
        c.read(sharedPreferencesProvider).getString(kMobilePlayerTokenPrefKey),
        isNull,
      );
      expect(await store.read(kMobilePlayerTokenKey), isNull);
      expect(s.registrations, isEmpty);
    },
  );
  test(
    'registration reuses credentials only on the same logical server',
    () async {
      final s = await _PlayerServer.start();
      final c = await _container(
        s,
        InMemorySecureStore({kMobilePlayerTokenKey: 'old-unattributed'}),
        prefs: {kMobilePlayerTokenPrefKey: 'old-plaintext'},
      );
      await _waitStatus(c, LocalPlayerStatus.connected);
      final servers = c.read(serverConnectionProvider.notifier) as _Servers;
      for (final (route, primary) in [('alias', 'a'), ('b', 'b'), ('a', 'a')]) {
        servers.use('${s.url}/$route', primary: '${s.url}/$primary');
        await _waitStatus(c, LocalPlayerStatus.connected);
      }
      expect(s.registrations, [
        ('a', null),
        ('alias', 'Bearer token-a'),
        ('b', null),
        ('a', 'Bearer token-a'),
      ]);
      expect(
        c.read(sharedPreferencesProvider).getString(kMobilePlayerTokenPrefKey),
        isNull,
      );
      expect(
        await c.read(secureStorageProvider).read(kMobilePlayerTokenKey),
        isNull,
      );
      await c.read(localPlayerProvider.notifier).disable();
      await c.read(localPlayerProvider.notifier).enable();
      await _waitStatus(c, LocalPlayerStatus.connected);
      expect(s.registrations.last, ('a', null));
    },
  );

  test(
    'an idle command stream lost while hidden recovers on a short resume',
    () async {
      final s = await _PlayerServer.start();
      final c = await _container(s, InMemorySecureStore());
      await _waitStatus(c, LocalPlayerStatus.connected);
      final player = c.read(localPlayerProvider.notifier);
      player.setAppHidden(true);
      await s.streams.single.close();
      await _waitStatus(c, LocalPlayerStatus.reconnecting);
      player.setAppHidden(false);
      await _waitStatus(c, LocalPlayerStatus.connected);
      expect(s.streams, hasLength(2));
    },
  );

  test(
    'disable during token save unregisters without opening a command stream',
    () async {
      final s = await _PlayerServer.start();
      final store = _SlowStore();
      final c = await _container(s, store);
      final player = c.read(localPlayerProvider.notifier);
      await store.writing.future.timeout(const Duration(seconds: 3));
      final disabling = player.disable();
      try {
        await s.unregistered.future.timeout(const Duration(seconds: 3));
      } finally {
        store.release.complete();
      }
      await disabling;
      expect(s.unregistered.isCompleted, isTrue);
      expect(c.read(localPlayerProvider).status, LocalPlayerStatus.disabled);
      expect(s.streams, isEmpty);
      await player.enable();
      await _waitStatus(c, LocalPlayerStatus.connected);
      expect(s.registrations.last, ('a', null));
    },
  );
}
