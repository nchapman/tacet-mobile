import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';

void main() {
  Future<ProviderContainer> makeContainer([
    Map<String, Object> initialPrefs = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('starts unconfigured when no URL is saved', () async {
    final container = await makeContainer();
    final state = container.read(serverConnectionProvider);

    expect(state.isConfigured, isFalse);
    expect(state.serverUrl, isNull);
    expect(container.read(tacetClientProvider), isNull);
  });

  test('normalizes saved server URL on startup', () async {
    final container = await makeContainer({
      kServerUrlPrefKey: 'http://192.168.1.10:4320/',
    });
    final state = container.read(serverConnectionProvider);

    expect(state.isConfigured, isTrue);
    expect(state.serverUrl, 'http://192.168.1.10:4320');
    expect(container.read(tacetClientProvider)?.baseUrl, state.serverUrl);
  });

  test('clears malformed saved URL on startup', () async {
    final container = await makeContainer({
      kServerUrlPrefKey: 'ftp://bad.host/path',
    });
    final state = container.read(serverConnectionProvider);
    final prefs = container.read(sharedPreferencesProvider);
    await Future<void>.delayed(Duration.zero);

    expect(state.isConfigured, isFalse);
    expect(prefs.getString(kServerUrlPrefKey), isNull);
  });

  test('connect rejects invalid URL without network call', () async {
    final container = await makeContainer();
    final ok = await container
        .read(serverConnectionProvider.notifier)
        .connect('not a valid url://');

    expect(ok, isFalse);
    final state = container.read(serverConnectionProvider);
    expect(state.connecting, isFalse);
    expect(state.errorMessage, isNotNull);
  });

  test(
    'connect succeeds against Tacet v1 server and disconnect clears prefs',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/api/v1/info') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'name': 'Tacet',
                'version': '0.11.0',
                'apiVersion': 1,
              }),
            );
        } else {
          req.response.statusCode = HttpStatus.notFound;
        }
        await req.response.close();
      });

      final container = await makeContainer({kSelectedZonePrefKey: 'z1'});
      final url = 'http://127.0.0.1:${server.port}/';
      final ok = await container
          .read(serverConnectionProvider.notifier)
          .connect(url);

      expect(ok, isTrue);
      final connected = container.read(serverConnectionProvider);
      expect(connected.serverUrl, 'http://127.0.0.1:${server.port}');
      expect(connected.serverInfo?.version, '0.11.0');
      expect(container.read(tacetClientProvider), isNotNull);

      await container.read(serverConnectionProvider.notifier).disconnect();
      final disconnected = container.read(serverConnectionProvider);
      final prefs = container.read(sharedPreferencesProvider);
      expect(disconnected.isConfigured, isFalse);
      expect(prefs.getString(kServerUrlPrefKey), isNull);
      expect(prefs.getString(kSelectedZonePrefKey), isNull);
    },
  );

  test('connect rejects incompatible non-Tacet server', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'name': 'OtherServer',
            'version': '1.0.0',
            'apiVersion': 2,
          }),
        );
      await req.response.close();
    });

    final container = await makeContainer();
    final ok = await container
        .read(serverConnectionProvider.notifier)
        .connect('http://127.0.0.1:${server.port}');

    expect(ok, isFalse);
    expect(
      container.read(serverConnectionProvider).errorMessage,
      contains('not a compatible Tacet v1 server'),
    );
  });
}
