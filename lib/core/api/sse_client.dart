import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// A single Server-Sent Event frame.
class SseFrame {
  const SseFrame({required this.event, required this.data, this.id});

  final String event;
  final String data;
  final String? id;
}

/// Pure SSE line parser that converts a stream of lines into [SseFrame]s.
Stream<SseFrame> parseSseLines(Stream<String> lines) async* {
  var eventName = 'message';
  final dataLines = <String>[];
  String? id;

  await for (final rawLine in lines) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;

    if (line.isEmpty) {
      if (dataLines.isNotEmpty) {
        yield SseFrame(event: eventName, data: dataLines.join('\n'), id: id);
      }
      eventName = 'message';
      dataLines.clear();
      id = null;
      continue;
    }

    if (line.startsWith(':')) continue;

    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);

    switch (field) {
      case 'event':
        eventName = value.isEmpty ? 'message' : value;
      case 'data':
        dataLines.add(value);
      case 'id':
        id = value;
    }
  }

  if (dataLines.isNotEmpty) {
    yield SseFrame(event: eventName, data: dataLines.join('\n'), id: id);
  }
}

/// Manages a resilient SSE HTTP connection with exponential backoff reconnection.
class SseConnection {
  SseConnection({
    required this.uri,
    required this.onFrame,
    this.headers = const {},
    this.onOpen,
    this.onError,
    this.onDone,
    this.autoReconnect = true,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final Uri uri;
  final Map<String, String> headers;
  final void Function(SseFrame frame) onFrame;
  final void Function()? onOpen;
  final void Function(Object error)? onError;
  final void Function()? onDone;
  final bool autoReconnect;

  final http.Client _httpClient;
  final bool _ownsClient;
  bool _closed = false;
  StreamSubscription<SseFrame>? _sub;
  Timer? _retryTimer;

  void start() {
    if (_closed) return;
    unawaited(_connect(attempt: 0));
  }

  Future<void> _connect({required int attempt}) async {
    if (_closed) return;
    try {
      final request = http.Request('GET', uri);
      request.headers.addAll({
        'Accept': 'text/event-stream',
        'Cache-Control': 'no-cache',
        ...headers,
      });

      final response = await _httpClient.send(request);
      if (_closed) return;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw http.ClientException(
          'SSE connection failed with HTTP ${response.statusCode}',
          uri,
        );
      }

      onOpen?.call();

      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      final completer = Completer<void>();

      _sub = parseSseLines(lines).listen(
        onFrame,
        onError: (Object err) {
          onError?.call(err);
          if (!completer.isCompleted) completer.complete();
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );

      await completer.future;
      await _sub?.cancel();
      _sub = null;

      if (!_closed) {
        if (autoReconnect) {
          _scheduleReconnect(attempt: 0);
        } else {
          onDone?.call();
        }
      }
    } catch (err) {
      if (_closed) return;
      onError?.call(err);
      if (autoReconnect) {
        _scheduleReconnect(attempt: attempt + 1);
      } else {
        onDone?.call();
      }
    }
  }

  void _scheduleReconnect({required int attempt}) {
    if (_closed) return;
    final delaySec = (1 << attempt.clamp(0, 4)).clamp(1, 15);
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      if (!_closed) unawaited(_connect(attempt: attempt));
    });
  }

  Future<void> close() async {
    _closed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _sub?.cancel();
    _sub = null;
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
