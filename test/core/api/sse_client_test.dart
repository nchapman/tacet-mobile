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

/// `send` only resolves when the test says so, so `close()` can be observed
/// while a connect attempt is still in flight.
class _GatedSendHttpClient extends http.BaseClient {
  final pending = <Completer<http.StreamedResponse>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final completer = Completer<http.StreamedResponse>();
    pending.add(completer);
    return completer.future;
  }
}

void main() {
  test(
    'parseSseLines: cancelling detaches from the line stream immediately',
    () async {
      // Regression (async* generator): cancel stayed pending while the stream
      // was idle, keeping the HTTP response subscribed, so a later socket
      // teardown delivered "Connection closed while receiving data" into the
      // half-cancelled chain as an unhandled error.
      final lines = StreamController<String>();
      final sub = parseSseLines(lines.stream).listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(lines.hasListener, isTrue);

      await sub.cancel();
      expect(lines.hasListener, isFalse);
      await lines.close();
    },
  );

  test('parseSseLines: an upstream error ends the frame stream', () async {
    final lines = StreamController<String>();
    final frames = <SseFrame>[];
    final errors = <Object>[];
    var done = false;
    parseSseLines(lines.stream)
        .listen(frames.add, onError: errors.add, onDone: () => done = true);
    lines.add('data: one');
    lines.add('');
    lines.addError(StateError('socket gone'));
    await Future<void>.delayed(Duration.zero);
    expect(frames, hasLength(1));
    expect(errors, hasLength(1));
    expect(done, isTrue);
    expect(lines.hasListener, isFalse);
    await lines.close();
  });

  test('SseConnection.close lets an in-flight connect unwind first', () async {
    // Regression: close() tore down the socket while `send` was still pending,
    // so the superseded response was attached to a listener just as the
    // connection died, surfacing an unhandled "Connection closed while
    // receiving data" error.
    final client = _GatedSendHttpClient();
    final sse = SseConnection(
      uri: Uri.parse('http://127.0.0.1:4320/api/v1/events'),
      httpClient: client,
      autoReconnect: false,
      onFrame: (_) {},
    );
    var opened = false;
    sse.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(client.pending, hasLength(1));

    var closed = false;
    final closing = sse.close().then((_) => closed = true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(closed, isFalse, reason: 'close() waits for the pending attempt');

    // The late response belongs to a superseded generation: it is drained
    // (errors swallowed) and close() then completes.
    final body = StreamController<List<int>>();
    client.pending.single.complete(
      http.StreamedResponse(
        body.stream.map((chunk) {
          opened = true;
          return chunk;
        }),
        200,
      ),
    );
    await closing;
    expect(closed, isTrue);
    expect(opened, isFalse, reason: 'the stale response body is never read');
    unawaited(body.close());
  });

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
