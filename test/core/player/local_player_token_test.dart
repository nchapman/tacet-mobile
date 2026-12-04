import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/player/local_audio_engine.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/storage/secure_store.dart';

import '../../support/fake_audio_backend.dart';

class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

void main() {
  test(
    'the player token moves from plain preferences to secure storage',
    () async {
      SharedPreferences.setMockInitialValues({
        kMobilePlayerTokenPrefKey: 'tok-legacy',
        kMobilePlayerIdPrefKey: 'aa2cede4df0c',
      });
      final prefs = await SharedPreferences.getInstance();
      final secure = InMemorySecureStore();
      final commandStreams = <StreamController<List<int>>>[];
      String? sentExistingToken;
      final api = _FakeApi(
        onRegister: (body, authorization) {
          sentExistingToken = authorization;
          return jsonEncode({
            'zoneId': 'player:aa2cede4df0c',
            'token': 'tok-fresh',
            'renderer': {'id': 'player:aa2cede4df0c', 'name': 'This phone'},
          });
        },
        onCommands: commandStreams.add,
      );
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: api,
      );
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageProvider.overrideWithValue(secure),
          tacetClientProvider.overrideWithValue(client),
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

      await container.read(localPlayerProvider.notifier).enable();
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      // The legacy token re-registered the player (bearer header), then was
      // replaced by the fresh one in secure storage and removed from prefs.
      expect(sentExistingToken, 'Bearer tok-legacy');
      expect(prefs.getString(kMobilePlayerTokenPrefKey), isNull);
      expect(await secure.read(kMobilePlayerTokenKey), 'tok-fresh');

      await container.read(localPlayerProvider.notifier).disable();

      // Leaving the player removes the token from secure storage too.
      expect(await secure.read(kMobilePlayerTokenKey), isNull);
      expect(prefs.getString(kMobilePlayerTokenPrefKey), isNull);
      for (final c in commandStreams) {
        await c.close();
      }
      container.dispose();
    },
  );
}

/// Answers the player registration POST and keeps command streams open.
class _FakeApi extends http.BaseClient {
  _FakeApi({required this.onRegister, required this.onCommands});

  final String Function(String body, String? authorization) onRegister;
  final void Function(StreamController<List<int>> controller) onCommands;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'POST' && request.url.path == '/api/v1/players') {
      final body = await (request as http.Request).finalize().bytesToString();
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(onRegister(body, request.headers['authorization'])),
        ),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (request.url.path.endsWith('/commands')) {
      // The test closes these once the registration flow has been asserted.
      // ignore: close_sinks
      final controller = StreamController<List<int>>();
      onCommands(controller);
      return http.StreamedResponse(controller.stream, 200);
    }
    return http.StreamedResponse(Stream.value(utf8.encode('{}')), 500);
  }
}
