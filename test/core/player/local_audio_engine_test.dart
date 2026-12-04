import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/player/local_audio_engine.dart';

class _FakeBackend implements LocalAudioBackend {
  final List<String> calls = [];
  String? currentUrl;
  String? preloadedNextUrl;
  Duration pos = Duration.zero;
  Duration? dur = const Duration(seconds: 210);
  bool isPlaying = false;
  double volume = 1.0;

  final completedCtrl = StreamController<void>.broadcast();
  final noisyCtrl = StreamController<void>.broadcast();
  final playingCtrl = StreamController<bool>.broadcast();
  final interruptionCtrl = StreamController<bool>.broadcast();

  @override
  Future<void> setUrl(String url) async {
    calls.add('setUrl:$url');
    currentUrl = url;
    preloadedNextUrl = null;
    pos = Duration.zero;
  }

  @override
  Future<void> preloadNextUrl(String url) async {
    calls.add('preloadNext:$url');
    preloadedNextUrl = url;
  }

  @override
  Future<void> clearNext() async {
    calls.add('clearNext');
    preloadedNextUrl = null;
  }

  @override
  Future<bool> promoteNextAndPlay() async {
    if (preloadedNextUrl == null) return false;
    calls.add('promoteNext:$preloadedNextUrl');
    currentUrl = preloadedNextUrl;
    preloadedNextUrl = null;
    pos = Duration.zero;
    isPlaying = true;
    playingCtrl.add(true);
    return true;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    isPlaying = true;
    playingCtrl.add(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    isPlaying = false;
    playingCtrl.add(false);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    isPlaying = false;
    pos = Duration.zero;
    playingCtrl.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inSeconds}');
    pos = position;
  }

  @override
  Future<void> setVolume(double v) async {
    calls.add('vol:${v.toStringAsFixed(2)}');
    volume = v;
  }

  @override
  Duration get position => pos;

  @override
  Duration? get duration => dur;

  @override
  bool get playing => isPlaying;

  @override
  Stream<void> get onCompleted => completedCtrl.stream;

  @override
  Stream<void> get onBecomingNoisy => noisyCtrl.stream;

  @override
  Stream<bool> get onPlayingChanged => playingCtrl.stream;

  @override
  Stream<bool> get onInterruptionPaused => interruptionCtrl.stream;

  @override
  Future<void> dispose() async {
    await completedCtrl.close();
    await noisyCtrl.close();
    await playingCtrl.close();
    await interruptionCtrl.close();
  }
}

void main() {
  test(
    'handles set_uri, play, seek, set_volume, set_mute, pause, stop with acks',
    () async {
      final backend = _FakeBackend();
      final reports = <PlayerStateReport>[];
      final engine = LocalAudioEngine(
        resolveUrl: (u) => 'http://192.168.1.10:4320$u',
        onReportState: (r) async => reports.add(r),
        backend: backend,
      );

      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'cmd-1',
          'type': 'set_uri',
          'media': {
            'id': 'track-1',
            'url': '/media/local/t1.flac',
            'title': 'Daydreaming',
            'artist': 'Radiohead',
            'album': 'A Moon Shaped Pool',
            'mime': 'audio/flac',
            'durationSec': 210,
            'seekable': true,
            'transcoded': false,
          },
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({'id': 'cmd-2', 'type': 'play'}),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'cmd-3',
          'type': 'seek',
          'positionSec': 45,
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'cmd-4',
          'type': 'set_volume',
          'volume': 50,
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'cmd-5',
          'type': 'set_mute',
          'muted': true,
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({'id': 'cmd-6', 'type': 'pause'}),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({'id': 'cmd-7', 'type': 'stop'}),
      );
      await engine.flushReports();

      expect(backend.calls, [
        'clearNext',
        'setUrl:http://192.168.1.10:4320/media/local/t1.flac',
        'play',
        'seek:45',
        'vol:0.50',
        'vol:0.00',
        'pause',
        'stop',
      ]);
      expect(reports.map((r) => '${r.cmdId}:${r.state}').toList(), [
        'cmd-1:TRANSITIONING',
        'cmd-2:PLAYING',
        'cmd-3:PLAYING',
        'cmd-4:null',
        'cmd-5:null',
        'cmd-6:PAUSED_PLAYBACK',
        'cmd-7:STOPPED',
      ]);
      expect(reports[2].positionSec, 45.0);
      expect(reports[3].volume, 50);
      expect(reports[4].muted, isTrue);

      await engine.dispose();
    },
  );

  test(
    'promotes next track gaplessly on completion when set_next_uri is queued',
    () async {
      final backend = _FakeBackend();
      final reports = <PlayerStateReport>[];
      final engine = LocalAudioEngine(
        resolveUrl: (u) => 'http://192.168.1.10:4320$u',
        onReportState: (r) async => reports.add(r),
        backend: backend,
      );

      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'c1',
          'type': 'set_uri',
          'media': {
            'id': 't1',
            'url': '/media/local/t1.flac',
            'title': 'Track 1',
            'artist': 'Artist',
            'album': 'Album',
            'mime': 'audio/flac',
            'durationSec': 15,
            'seekable': true,
            'transcoded': false,
          },
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({'id': 'c2', 'type': 'play'}),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'c3',
          'type': 'set_next_uri',
          'media': {
            'id': 't2',
            'url': '/media/local/t2.flac',
            'title': 'Track 2',
            'artist': 'Artist',
            'album': 'Album',
            'mime': 'audio/flac',
            'durationSec': 180,
            'seekable': true,
            'transcoded': false,
          },
        }),
      );

      // Track 1 finishes -> should promote Track 2 and report PLAYING with t2 URI.
      backend.completedCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await engine.flushReports();

      expect(reports.last.state, 'PLAYING');
      expect(reports.last.trackUri, '/media/local/t2.flac');

      // Track 2 finishes with no next track -> should report STOPPED.
      backend.completedCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await engine.flushReports();

      expect(reports.last.state, 'STOPPED');
      expect(reports.last.trackUri, '/media/local/t2.flac');

      await engine.dispose();
    },
  );

  test(
    'syncs OS audio interruption pause and resume with server state reports',
    () async {
      final backend = _FakeBackend();
      final reports = <PlayerStateReport>[];
      final engine = LocalAudioEngine(
        resolveUrl: (u) => 'http://192.168.1.10:4320$u',
        onReportState: (r) async => reports.add(r),
        backend: backend,
      );

      await engine.handleCommand(
        PlayerCommand.fromJson({
          'id': 'c1',
          'type': 'set_uri',
          'media': {
            'id': 't1',
            'url': '/media/local/t1.flac',
            'title': 'Track 1',
            'artist': 'Artist',
            'album': 'Album',
            'mime': 'audio/flac',
            'durationSec': 180,
            'seekable': true,
            'transcoded': false,
          },
        }),
      );
      await engine.handleCommand(
        PlayerCommand.fromJson({'id': 'c2', 'type': 'play'}),
      );

      backend.interruptionCtrl.add(true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(backend.isPlaying, isFalse);
      await engine.flushReports();
      expect(reports.last.state, 'PAUSED_PLAYBACK');

      backend.interruptionCtrl.add(false);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(backend.isPlaying, isTrue);
      await engine.flushReports();
      expect(reports.last.state, 'PLAYING');

      await engine.dispose();
    },
  );

  test('acks never block the command chain on a slow state report', () async {
    // Regression: acks were awaited inside the serialized chain with the
    // default 15 s REST timeout (twice), while the server drops a command it
    // cannot ack within ~10 s; a slow link stalled every later command.
    final backend = _FakeBackend();
    final reports = <PlayerStateReport>[];
    final gate = Completer<void>();
    var releaseGate = false;
    final engine = LocalAudioEngine(
      resolveUrl: (u) => u,
      onReportState: (r) async {
        reports.add(r);
        if (!releaseGate) await gate.future;
      },
      backend: backend,
    );

    await engine.handleCommand(
      PlayerCommand.fromJson({
        'id': 'load',
        'type': 'set_uri',
        'media': {'url': '/media/local/t1.flac'},
      }),
    );
    // The first ack is parked, yet play still runs to completion.
    await engine.handleCommand(
      PlayerCommand.fromJson({'id': 'play', 'type': 'play'}),
    );
    expect(backend.isPlaying, isTrue);
    // Reports stay ordered behind the parked one rather than interleaving.
    expect(reports.map((r) => r.cmdId), ['load']);

    releaseGate = true;
    gate.complete();
    await engine.flushReports();
    expect(reports.map((r) => r.cmdId), ['load', 'play']);
    await engine.dispose();
  });

  test('retries a failed state report once', () async {
    final backend = _FakeBackend();
    final attempts = <String>[];
    final engine = LocalAudioEngine(
      resolveUrl: (u) => u,
      onReportState: (r) async {
        attempts.add(r.cmdId ?? '');
        if (attempts.length == 1) throw http.ClientException('dropped');
      },
      backend: backend,
    );
    await engine.handleCommand(
      PlayerCommand.fromJson({'id': 'c1', 'type': 'play'}),
    );
    await engine.flushReports();
    expect(attempts, ['c1', 'c1']);
    await engine.dispose();
  });

  group('describeCommandError', () {
    test('reports the message of a timeout, not its Dart toString', () {
      final err = TimeoutException(
        'SSE stream inactive',
        const Duration(seconds: 75),
      );
      expect(describeCommandError(err), 'SSE stream inactive');
      expect(
        describeCommandError(
          TimeoutException('no response', const Duration(seconds: 4)),
        ),
        'no response',
      );
    });

    test('strips exception type prefixes and unwraps platform errors', () {
      expect(describeCommandError(Exception('boom')), 'boom');
      expect(
        describeCommandError(
          http.ClientException('Connection closed', Uri.parse('http://x/')),
        ),
        'Connection closed',
      );
      expect(
        describeCommandError(
          PlatformException(code: 'E_LOAD', message: 'bad source'),
        ),
        'bad source',
      );
      expect(describeCommandError(PlatformException(code: 'E_LOAD')), 'E_LOAD');
      expect(
        describeCommandError(StateError('bad state')),
        'Bad state: bad state',
      );
    });
  });
}
