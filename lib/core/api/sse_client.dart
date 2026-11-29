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
    this.inactivityTimeout = const Duration(seconds: 75),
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
  final Duration? inactivityTimeout;

  final http.Client _httpClient;
  final bool _ownsClient;
  bool _closed = false;
  int _generation = 0;
  String? _lastEventId;
  StreamSubscription<SseFrame>? _sub;
  Completer<void>? _activeCompleter;
  Timer? _retryTimer;
  Timer? _inactivityTimer;

  void _completeActive() {
    final c = _activeCompleter;
    _activeCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  void start() {
    if (_closed) return;
    final gen = ++_generation;
    unawaited(_connect(attempt: 0, generation: gen));
  }

  /// Drops any current or pending connection and immediately reconnects.
  void reconnect() {
    if (_closed) return;
    final gen = ++_generation;
    _retryTimer?.cancel();
    _retryTimer = null;
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
    _completeActive();
    final sub = _sub;
    _sub = null;
    if (sub != null) unawaited(sub.cancel());
    unawaited(_connect(attempt: 0, generation: gen));
  }

  Future<void> _connect({required int attempt, required int generation}) async {
    if (_closed || generation != _generation) return;
    final connectedAt = DateTime.now();
    var receivedAnyData = false;
    StreamSubscription<SseFrame>? localSub;
    Timer? localInactivityTimer;

    void cleanupLocal() {
      localInactivityTimer?.cancel();
      if (identical(_inactivityTimer, localInactivityTimer)) {
        _inactivityTimer = null;
      }
      localInactivityTimer = null;
      final sub = localSub;
      localSub = null;
      if (identical(_sub, sub)) {
        _sub = null;
      }
      if (sub != null) {
        unawaited(sub.cancel());
      }
    }

    try {
      final request = http.Request('GET', uri);
      request.headers.addAll({
        'Accept': 'text/event-stream',
        'Cache-Control': 'no-cache',
        if (_lastEventId != null && _lastEventId!.isNotEmpty)
          'Last-Event-ID': _lastEventId!,
        ...headers,
      });

      final response = await _httpClient.send(request);
      if (_closed || generation != _generation) {
        unawaited(response.stream.listen((_) {}).cancel());
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        unawaited(response.stream.listen((_) {}).cancel());
        throw http.ClientException(
          'SSE connection failed with HTTP ${response.statusCode}',
          uri,
        );
      }

      onOpen?.call();

      final completer = Completer<void>();
      _activeCompleter = completer;

      void resetInactivityTimer() {
        final timeout = inactivityTimeout;
        if (timeout == null) return;
        localInactivityTimer?.cancel();
        final timer = Timer(timeout, () {
          if (_closed || generation != _generation) return;
          if (!completer.isCompleted) {
            completer.completeError(
              TimeoutException('SSE stream inactive', timeout),
            );
          }
        });
        localInactivityTimer = timer;
        if (generation == _generation) {
          _inactivityTimer = timer;
        }
      }

      resetInactivityTimer();

      final lines = response.stream
          .map((chunk) {
            receivedAnyData = true;
            resetInactivityTimer();
            return chunk;
          })
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      localSub = parseSseLines(lines).listen(
        (frame) {
          if (_closed || generation != _generation) return;
          if (frame.id != null && frame.id!.isNotEmpty) {
            _lastEventId = frame.id;
          }
          onFrame(frame);
        },
        onError: (Object err) {
          if (generation != _generation) return;
          onError?.call(err);
          if (!completer.isCompleted) completer.complete();
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
      if (generation == _generation) {
        _sub = localSub;
      }

      await completer.future;
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
      cleanupLocal();

      if (!_closed && generation == _generation) {
        if (autoReconnect) {
          // If the stream closed immediately without delivering frames, back off
          // instead of hammering the server every second.
          final quickClose =
              !receivedAnyData &&
              DateTime.now().difference(connectedAt) <
                  const Duration(seconds: 3);
          _scheduleReconnect(
            attempt: quickClose ? attempt + 1 : 0,
            generation: generation,
          );
        } else {
          onDone?.call();
        }
      }
    } catch (err) {
      cleanupLocal();
      if (_closed || generation != _generation) return;
      onError?.call(err);
      if (autoReconnect) {
        _scheduleReconnect(attempt: attempt + 1, generation: generation);
      } else {
        onDone?.call();
      }
    }
  }

  void _scheduleReconnect({required int attempt, required int generation}) {
    if (_closed || generation != _generation) return;
    final delaySec = (1 << attempt.clamp(0, 4)).clamp(1, 15);
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      if (!_closed && generation == _generation) {
        unawaited(_connect(attempt: attempt, generation: generation));
      }
    });
  }

  Future<void> close() async {
    _closed = true;
    _generation++;
    _retryTimer?.cancel();
    _retryTimer = null;
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
    _completeActive();
    await _sub?.cancel();
    _sub = null;
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
