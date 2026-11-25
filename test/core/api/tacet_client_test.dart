import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/sse_client.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';

void main() {
  group('normalizeServerUrl', () {
    test('normalizes valid http/https URLs and strips trailing slashes', () {
      expect(
        normalizeServerUrl('http://192.168.1.10:4320/'),
        'http://192.168.1.10:4320',
      );
      expect(
        normalizeServerUrl('https://tacet.home.arpa///'),
        'https://tacet.home.arpa',
      );
      expect(
        normalizeServerUrl('192.168.1.10:4320'),
        'http://192.168.1.10:4320',
      );
    });

    test('rejects empty, non-http, or URLs with userinfo/query/fragment', () {
      expect(() => normalizeServerUrl(''), throwsFormatException);
      expect(
        () => normalizeServerUrl('ftp://192.168.1.10'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://user:pass@192.168.1.10:4320'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://192.168.1.10:4320?foo=bar'),
        throwsFormatException,
      );
      expect(
        () => normalizeServerUrl('http://192.168.1.10:4320#hash'),
        throwsFormatException,
      );
    });
  });

  group('TacetClient', () {
    test('resolveUrl resolves relative paths and preserves absolute URLs', () {
      final client = TacetClient(baseUrl: 'http://192.168.1.50:4320/');
      expect(
        client.resolveUrl('/media/art/local:123'),
        'http://192.168.1.50:4320/media/art/local:123',
      );
      expect(
        client.resolveUrl('https://static.qobuz.com/images/cover.jpg'),
        'https://static.qobuz.com/images/cover.jpg',
      );
      expect(client.resolveUrl(null), '');
      client.close();
    });

    test('info parses /api/v1/info payload', () async {
      final mock = MockClient((req) async {
        expect(req.url.path, '/api/v1/info');
        return http.Response(
          jsonEncode({
            'name': 'tacet',
            'version': '0.8.0',
            'apiVersion': 1,
            'capabilities': {'localLibrary': true, 'qobuz': true, 'gena': true},
          }),
          200,
        );
      });

      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      final info = await client.info();
      expect(info.name, 'tacet');
      expect(info.apiVersion, 1);
      expect(info.capabilities.localLibrary, isTrue);
      expect(info.capabilities.qobuz, isTrue);
    });

    test('parses structured API error envelope', () async {
      final mock = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'ZONE_NOT_FOUND',
              'message': 'Zone missing',
              'retryable': false,
            },
          }),
          404,
        );
      });

      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );

      await expectLater(
        client.zone('z1').get(),
        throwsA(
          isA<TacetApiException>()
              .having((e) => e.status, 'status', 404)
              .having((e) => e.code, 'code', 'ZONE_NOT_FOUND')
              .having((e) => e.message, 'message', 'Zone missing'),
        ),
      );
    });
  });

  group('parseSseLines', () {
    test('parses named events, comments, and multiline data', () async {
      final lines = Stream<String>.fromIterable([
        ': keepalive',
        'event: zone.volume',
        'id: 42',
        'data: {"zoneId":"z1",',
        'data: "volume":55,"muted":false,"revision":3}',
        '',
        'event: resync',
        'data: {}',
        '',
      ]);

      final frames = await parseSseLines(lines).toList();
      expect(frames, hasLength(2));
      expect(frames[0].event, 'zone.volume');
      expect(frames[0].id, '42');
      expect(jsonDecode(frames[0].data), {
        'zoneId': 'z1',
        'volume': 55,
        'muted': false,
        'revision': 3,
      });
      expect(frames[1].event, 'resync');
    });
  });
}
