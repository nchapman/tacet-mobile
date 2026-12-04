import 'dart:async';

import 'package:tacet_mobile/core/player/local_audio_engine.dart';

/// In-memory [LocalAudioBackend] that records calls and exposes controller
/// hooks for track completion, becoming-noisy and interruptions.
class FakeAudioBackend implements LocalAudioBackend {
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
