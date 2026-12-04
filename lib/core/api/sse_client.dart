import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// A single Server-Sent Event frame.
class SseFrame {
  const SseFrame({required this.event, required this.data, this.id});

  final String event;
  final String data;
  final String? id;

  @override
  bool operator ==(Object other) =>
      other is SseFrame &&
      other.event == event &&
      other.data == data &&
      other.id == id;

  @override
  int get hashCode => Object.hash(event, data, id);

  @override
  String toString() => 'SseFrame($event${id == null ? '' : ' id=$id'}: $data)';
}

/// Pure SSE line parser that converts a stream of lines into [SseFrame]s.
///
/// Deliberately not an `async*` generator: cancelling a generator parked in
/// `await for` stays pending until the next line arrives, which keeps the
/// underlying HTTP response subscribed for as long as the stream is idle.
/// Cancelling this stream detaches from [lines] synchronously, so closing a
/// connection can never leave a listener on a socket the client tears down.
Stream<SseFrame> parseSseLines(Stream<String> lines) {
  late final StreamController<SseFrame> controller;
  StreamSubscription<String>? subscription;
  var eventName = 'message';
  final dataLines = <String>[];
  String? id;

  SseFrame? flush() {
    final frame = dataLines.isEmpty
        ? null
        : SseFrame(event: eventName, data: dataLines.join('\n'), id: id);
    eventName = 'message';
    dataLines.clear();
    id = null;
    return frame;
  }

  void onLine(String rawLine) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;

    if (line.isEmpty) {
      final frame = flush();
      if (frame != null) controller.add(frame);
      return;
    }

    if (line.startsWith(':')) return;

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

  controller = StreamController<SseFrame>(
    onListen: () {
      subscription = lines.listen(
        onLine,
        onError: (Object error, StackTrace stackTrace) {
          // Like a generator whose body threw: the error ends the stream.
          controller.addError(error, stackTrace);
          controller.close();
        },
        onDone: () {
          // An unterminated trailing block is still a frame.
          if (dataLines.isNotEmpty) {
            controller.add(
              SseFrame(event: eventName, data: dataLines.join('\n'), id: id),
            );
          }
          controller.close();
        },
        cancelOnError: true,
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}

/// Thrown when the SSE endpoint answers with a non-2xx status. Callers match
/// on the status (e.g. 401/404 → re-register the player) instead of parsing
/// the message text.
class SseHttpException implements Exception {
  const SseHttpException(this.statusCode, this.uri);
  final int statusCode;
  final Uri uri;

  @override
  String toString() =>
      'SseHttpException: SSE connection failed with HTTP $statusCode ($uri)';
}

/// Exponential backoff with a 30 s ceiling and ±20% jitter, so a down server
/// is not hammered by every client in lockstep after a restart.
Duration backoffDelay(int attempt, {Random? random}) {
  final baseSec = (1 << attempt.clamp(0, 5)).clamp(1, 30);
  final jitterRange = (baseSec * 0.2).round();
  final jitter = jitterRange == 0
      ? 0
      : (random ?? _backoffJitter).nextInt(2 * jitterRange + 1) - jitterRange;
  return Duration(seconds: baseSec + jitter);
}

final _backoffJitter = Random();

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
    this.connectTimeout = const Duration(seconds: 15),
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

  /// Caps the wait for response headers; the inactivity timer only starts once
  /// they arrive, so a black-holed connect (network switch, half-open socket)
  /// would otherwise park the stream for the OS's TCP timeouts.
  final Duration connectTimeout;
  final http.Client _httpClient;
  final bool _ownsClient;

  /// Diagnostics tap for the integration harness (chunk/timer timeline).
  @visibleForTesting
  static void Function(String line)? debugLog;
  bool _closed = false;
  int _generation = 0;
  String? _lastEventId;
  StreamSubscription<SseFrame>? _sub;
  Completer<void>? _activeCompleter;
  Future<void>? _connecting;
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
    _connecting = _connect(attempt: 0, generation: gen);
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
    _connecting = _connect(attempt: 0, generation: gen);
  }

  /// Discards a response that arrived after its connection was superseded.
  /// Errors here are expected (the socket may already be closing) and must
  /// not escape as unhandled async errors.
  static void _drain(http.StreamedResponse response) {
    unawaited(
      response.stream
          .listen((_) {}, onError: (Object _) {}, cancelOnError: true)
          .cancel(),
    );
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
      if (identical(_sub, localSub)) {
        _sub = null;
      }
      if (localSub != null) {
        unawaited(localSub!.cancel());
        localSub = null;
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

      debugLog?.call('$generation send ${uri.path} attempt=$attempt');
      final pending = _httpClient.send(request);
      final http.StreamedResponse response;
      try {
        response = await pending.timeout(connectTimeout);
      } on TimeoutException {
        // Release the socket if the headers do show up later.
        unawaited(pending.then(_drain, onError: (Object _) {}));
        rethrow;
      }
      debugLog?.call(
        '$generation response ${response.statusCode} stale=${_closed || generation != _generation}',
      );
      if (_closed || generation != _generation) {
        _drain(response);
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        _drain(response);
        throw SseHttpException(response.statusCode, uri);
      }

      onOpen?.call();

      final completer = Completer<void>();
      _activeCompleter = completer;

      void resetInactivityTimer() {
        final timeout = inactivityTimeout;
        if (timeout == null) return;
        localInactivityTimer?.cancel();
        final timer = Timer(timeout, () {
          debugLog?.call('$generation inactivity timer fired');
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
            // Diagnostics only; chunk boundaries can split multi-byte
            // characters, so decode tolerantly and never fail the stream.
            final log = debugLog;
            if (log != null) {
              log(
                '$generation chunk ${utf8.decode(chunk, allowMalformed: true).replaceAll('\n', '\\n')}',
              );
            }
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
    _retryTimer?.cancel();
    _retryTimer = Timer(backoffDelay(attempt), () {
      if (!_closed && generation == _generation) {
        _connecting = _connect(attempt: attempt, generation: generation);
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
    // Let an in-flight connect unwind (it returns as soon as `send` settles
    // because the generation moved) before tearing down its socket, so no
    // listener is left attached to a connection the client is destroying.
    // A hung `send` must not block close() indefinitely.
    final connecting = _connecting;
    if (connecting != null) {
      await connecting.timeout(const Duration(seconds: 2), onTimeout: () {});
    }
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
