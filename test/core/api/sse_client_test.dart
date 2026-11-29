import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tacet_mobile/core/api/sse_client.dart';

class _ControlledSseHttpClient extends http.BaseClient {
  final List<StreamController<List<int>>> controllers = [];
  int requestCount = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount++;
    final controller = StreamController<List<int>>();
    controllers.add(controller);
    return http.StreamedResponse(controller.stream, 200);
  }
}

void main() {
  test('SseConnection.reconnect does not allow stale attempt cleanup to kill new stream', () async {
    final client = _ControlledSseHttpClient();
    final frames = <SseFrame>[];
    var openCount = 0;

    final sse = SseConnection(
      uri: Uri.parse('http://127.0.0.1:4320/api/v1/events'),
      httpClient: client,
      autoReconnect: false,
      inactivityTimeout: const Duration(seconds: 30),
      onOpen: () => openCount++,
      onFrame: frames.add,
    );
    addTearDown(() async {
      for (final c in client.controllers) {
        if (!c.isClosed) unawaited(c.close());
      }
      await sse.close();
    });

    sse.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(client.requestCount, 1);
    expect(openCount, 1);

    // Immediately reconnect while generation 1 is active.
    sse.reconnect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(client.requestCount, 2);
    expect(openCount, 2);

    // Generation 2 stream must still be alive and receive frames even after
    // generation 1's cleanup microtask has settled.
    client.controllers[1].add(
      utf8.encode('event: ping\ndata: {"ok":true}\n\n'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(frames, hasLength(1));
    expect(frames.first.event, 'ping');
    expect(frames.first.data, '{"ok":true}');
  });
}
