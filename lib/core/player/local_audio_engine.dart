import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

import '../api/models.dart';
import 'tacet_audio_handler.dart';

/// Text sent with a failed command ack. The server relays it verbatim as a
/// `zone.error` toast on every client, so report the exception's message rather
/// than Dart's verbose `toString()` (web's browser player reports `err.message`).
@visibleForTesting
String describeCommandError(Object err) {
  if (err is TimeoutException) return err.message ?? 'Timed out';
  if (err is http.ClientException) return err.message;
  if (err is PlatformException) return err.message ?? err.code;
  return err.toString().replaceFirst(RegExp(r'^[A-Za-z]*Exception:\s*'), '');
}

/// Minimal audio player backend interface so [LocalAudioEngine] can be tested
/// deterministically without native platform channels.
abstract class LocalAudioBackend {
  Future<void> setUrl(String url);
  Future<void> preloadNextUrl(String url);
  Future<void> clearNext();
  Future<bool> promoteNextAndPlay();
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);

  Duration get position;
  Duration? get duration;
  bool get playing;

  Stream<void> get onCompleted;
  Stream<void> get onBecomingNoisy;
  Stream<bool> get onPlayingChanged;

  /// Emits `true` when an OS audio interruption pauses playback (e.g. phone
  /// call) and `false` when the interruption ends and playback may resume.
  Stream<bool> get onInterruptionPaused => const Stream<bool>.empty();

  Future<void> dispose();
}

/// Production backend using `just_audio` (AVPlayer on iOS, ExoPlayer on
/// Android) and `audio_session` for background music playback and interruption
/// handling.
class JustAudioBackend implements LocalAudioBackend {
  // The engine owns interruption handling; neither player may resume on its own.
  JustAudioBackend()
    : _active = AudioPlayer(handleInterruptions: false),
      _standby = AudioPlayer(handleInterruptions: false) {
    _attachActiveListeners();
  }

  AudioPlayer _active;
  AudioPlayer _standby;
  String? _preloadedNextUrl;
  bool _sessionConfigured = false;
  bool _pausedByInterruption = false;
  bool _completedEmitted = false;
  bool _disposed = false;

  final _completedCtrl = StreamController<void>.broadcast();
  final _noisyCtrl = StreamController<void>.broadcast();
  final _playingCtrl = StreamController<bool>.broadcast();
  final _interruptionCtrl = StreamController<bool>.broadcast();

  StreamSubscription<PlayerState>? _activeStateSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  Future<void> _ensureAudioSession() async {
    if (_sessionConfigured || _disposed) return;
    _sessionConfigured = true;
    try {
      final session = await AudioSession.instance;
      if (_disposed) return;
      await session.configure(const AudioSessionConfiguration.music());
      if (_disposed) return;
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        if (!_disposed) _noisyCtrl.add(null);
      });
      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (_disposed) return;
        if (event.begin) {
          if (_active.playing) {
            _pausedByInterruption = true;
            _interruptionCtrl.add(true);
          }
        } else if (_pausedByInterruption) {
          _pausedByInterruption = false;
          if (event.type == AudioInterruptionType.pause ||
              event.type == AudioInterruptionType.duck) {
            _interruptionCtrl.add(false);
          }
        }
      });
    } catch (_) {
      // AudioSession may be unavailable in headless test environments.
    }
  }

  void _attachActiveListeners() {
    unawaited(_activeStateSub?.cancel());
    _activeStateSub = _active.playerStateStream.listen((state) {
      if (_disposed) return;
      if (state.processingState == ProcessingState.completed) {
        if (!_completedEmitted) {
          _completedEmitted = true;
          _completedCtrl.add(null);
        }
      } else {
        _playingCtrl.add(state.playing);
      }
    });
  }

  @override
  Future<void> setUrl(String url) async {
    await _ensureAudioSession();
    _preloadedNextUrl = null;
    _completedEmitted = false;
    await _active.setUrl(url);
  }

  @override
  Future<void> preloadNextUrl(String url) async {
    if (_preloadedNextUrl == url) return;
    await _ensureAudioSession();
    try {
      await _standby.setUrl(url);
      _preloadedNextUrl = url;
    } catch (_) {
      _preloadedNextUrl = null;
      rethrow;
    }
  }

  @override
  Future<void> clearNext() async {
    _preloadedNextUrl = null;
    try {
      await _standby.stop();
    } catch (_) {}
  }

  @override
  Future<bool> promoteNextAndPlay() async {
    if (_preloadedNextUrl == null) return false;
    final oldActive = _active;
    _active = _standby;
    _standby = oldActive;
    _preloadedNextUrl = null;
    _completedEmitted = false;

    await _active.setVolume(oldActive.volume);
    _attachActiveListeners();
    unawaited(oldActive.stop());
    unawaited(_active.play());
    return true;
  }

  @override
  Future<void> play() async {
    await _ensureAudioSession();
    try {
      final session = await AudioSession.instance;
      await session.setActive(true);
    } catch (_) {}
    // Do not await AudioPlayer.play() because just_audio's play() Future only
    // completes once playback finishes or pauses.
    unawaited(_active.play());
  }

  @override
  Future<void> pause() => _active.pause();

  @override
  Future<void> stop() async {
    _preloadedNextUrl = null;
    await _active.stop();
    try {
      await _standby.stop();
    } catch (_) {}
  }

  @override
  Future<void> seek(Duration position) => _active.seek(position);

  @override
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    await _active.setVolume(clamped);
    await _standby.setVolume(clamped);
  }

  @override
  Duration get position => _active.position;

  @override
  Duration? get duration => _active.duration;

  @override
  bool get playing => _active.playing;

  @override
  Stream<void> get onCompleted => _completedCtrl.stream;

  @override
  Stream<void> get onBecomingNoisy => _noisyCtrl.stream;

  @override
  Stream<bool> get onPlayingChanged => _playingCtrl.stream;

  @override
  Stream<bool> get onInterruptionPaused => _interruptionCtrl.stream;

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _activeStateSub?.cancel();
    await _noisySub?.cancel();
    await _interruptionSub?.cancel();
    await _active.dispose();
    await _standby.dispose();
    await _completedCtrl.close();
    await _noisyCtrl.close();
    await _playingCtrl.close();
    await _interruptionCtrl.close();
  }
}

/// Builds the on-device engine; overridable so the player controller can be
/// exercised without just_audio's platform channels.
typedef LocalAudioEngineFactory = LocalAudioEngine Function({
  required String Function(String url) resolveUrl,
  required Future<void> Function(PlayerStateReport report) onReportState,
  LocalAudioBackend? backend,
  TacetAudioHandler? audioHandler,
});

final localAudioEngineFactoryProvider = Provider<LocalAudioEngineFactory>(
  (ref) => LocalAudioEngine.new,
);

/// Executes Tacet `/api/v1/players` commands against a [LocalAudioBackend] and
/// reports playback state and acknowledgements back to the server.
class LocalAudioEngine {
  LocalAudioEngine({
    required this.resolveUrl,
    required this.onReportState,
    LocalAudioBackend? backend,
    this.audioHandler,
  }) : _backend = backend ?? JustAudioBackend() {
    _completedSub = _backend.onCompleted.listen((_) {
      _enqueue(_handleTrackCompleted);
    });
    _noisySub = _backend.onBecomingNoisy.listen((_) {
      _enqueue(_handleBecomingNoisy);
    });
    _interruptionSub = _backend.onInterruptionPaused.listen((paused) {
      _enqueue(() => _handleInterruption(paused));
    });
    _playingSub = _backend.onPlayingChanged.listen((isPlaying) {
      if (_disposed || _currentMedia == null) return;
      if (isPlaying) {
        _startProgressTimer();
      } else {
        _stopProgressTimer();
      }
    });
  }

  final String Function(String url) resolveUrl;
  final Future<void> Function(PlayerStateReport report) onReportState;

  /// Whether audio is currently playing; background playback keeps the
  /// player's command stream alive.
  bool get playing => _backend.playing;
  final LocalAudioBackend _backend;
  final TacetAudioHandler? audioHandler;

  PlayerMediaPayload? _currentMedia;
  PlayerMediaPayload? _nextMedia;
  int _volume = 100;
  bool _muted = false;
  bool _disposed = false;
  bool _preloadingNext = false;
  bool _resumeAfterInterruption = false;

  Future<void> _commandChain = Future<void>.value();
  Timer? _progressTimer;
  StreamSubscription<void>? _completedSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<bool>? _interruptionSub;
  StreamSubscription<bool>? _playingSub;

  /// Enqueues an incoming server command so rapid commands (e.g. `set_uri`
  /// followed immediately by `play`) execute strictly in order.
  Future<void> handleCommand(PlayerCommand cmd) {
    return _enqueue(() => _executeCommand(cmd));
  }

  Future<void> _enqueue(Future<void> Function() task) {
    _commandChain = _commandChain
        .then((_) {
          if (_disposed) return Future<void>.value();
          return task();
        })
        .catchError((Object _) {});
    return _commandChain;
  }

  Future<void> _executeCommand(PlayerCommand cmd) async {
    try {
      switch (cmd.type) {
        case PlayerCommandType.setUri:
          _resumeAfterInterruption = false;
          final media = cmd.media;
          if (media == null || media.url.isEmpty) {
            await _backend.stop();
            _currentMedia = null;
            _nextMedia = null;
            _stopProgressTimer();
            audioHandler?.clearNowPlaying();
            _ack(cmd.id, state: 'STOPPED', positionSec: 0);
            return;
          }
          _currentMedia = media;
          _nextMedia = null;
          _preloadingNext = false;
          await _backend.clearNext();
          audioHandler?.updateNowPlaying(media, resolveUrl: resolveUrl);
          audioHandler?.updateTransportState(
            playing: false,
            processingState: AudioProcessingState.buffering,
            position: Duration.zero,
            seekable: media.seekable && !media.transcoded,
          );
          final resolved = resolveUrl(media.url);
          await _backend.setUrl(resolved);
          _ack(
            cmd.id,
            state: 'TRANSITIONING',
            positionSec: 0,
            durationSec: _effectiveDuration(media),
            trackUri: media.url,
          );

        case PlayerCommandType.setNextUri:
          final media = cmd.media;
          if (media == null || media.url.isEmpty) {
            _nextMedia = null;
            _preloadingNext = false;
            await _backend.clearNext();
          } else {
            _nextMedia = media;
            _preloadingNext = false;
            _maybePreloadNext();
          }
          _ack(cmd.id);

        case PlayerCommandType.play:
          _resumeAfterInterruption = false;
          await _backend.play();
          _startProgressTimer();
          audioHandler?.updateTransportState(
            playing: true,
            processingState: AudioProcessingState.ready,
            position: _backend.position,
            seekable:
                (_currentMedia?.seekable ?? true) &&
                !(_currentMedia?.transcoded ?? false),
          );
          _ack(cmd.id, state: 'PLAYING');

        case PlayerCommandType.pause:
          _resumeAfterInterruption = false;
          await _backend.pause();
          _stopProgressTimer();
          audioHandler?.updateTransportState(
            playing: false,
            processingState: AudioProcessingState.ready,
            position: _backend.position,
            seekable:
                (_currentMedia?.seekable ?? true) &&
                !(_currentMedia?.transcoded ?? false),
          );
          _ack(cmd.id, state: 'PAUSED_PLAYBACK');

        case PlayerCommandType.stop:
          _resumeAfterInterruption = false;
          await _backend.stop();
          _currentMedia = null;
          _nextMedia = null;
          _preloadingNext = false;
          _stopProgressTimer();
          audioHandler?.clearNowPlaying();
          _ack(cmd.id, state: 'STOPPED', positionSec: 0, trackUri: '');

        case PlayerCommandType.seek:
          final targetSec = (cmd.positionSec ?? 0).clamp(0, 86400);
          final targetPos = Duration(seconds: targetSec);
          await _backend.seek(targetPos);
          audioHandler?.updateTransportState(
            playing: _backend.playing,
            processingState: AudioProcessingState.ready,
            position: targetPos,
            seekable:
                (_currentMedia?.seekable ?? true) &&
                !(_currentMedia?.transcoded ?? false),
          );
          _ack(
            cmd.id,
            state: _backend.playing ? 'PLAYING' : 'PAUSED_PLAYBACK',
            positionSec: targetSec.toDouble(),
          );

        case PlayerCommandType.setVolume:
          _volume = (cmd.volume ?? _volume).clamp(0, 100);
          await _applyEffectiveVolume();
          _ack(cmd.id);

        case PlayerCommandType.setMute:
          _muted = cmd.muted ?? !_muted;
          await _applyEffectiveVolume();
          _ack(cmd.id);

        case PlayerCommandType.unknown:
          _ack(cmd.id);
      }
    } catch (err) {
      _queueReport(
        PlayerStateReport(
          cmdId: cmd.id,
          ok: false,
          errorCode: 'PLAYER_ERROR',
          errorMessage: describeCommandError(err),
          state: 'STOPPED',
          volume: _volume,
          muted: _muted,
        ),
      );
    }
  }

  Future<void> _handleTrackCompleted() async {
    _resumeAfterInterruption = false;
    if (_disposed) return;
    _stopProgressTimer();

    final next = _nextMedia;
    if (next != null && next.url.isNotEmpty) {
      _nextMedia = null;
      _preloadingNext = false;
      _currentMedia = next;
      try {
        final promoted = await _backend.promoteNextAndPlay();
        if (!promoted) {
          await _backend.setUrl(resolveUrl(next.url));
          await _backend.play();
        }
        _startProgressTimer();
        audioHandler?.updateNowPlaying(next, resolveUrl: resolveUrl);
        audioHandler?.updateTransportState(
          playing: true,
          processingState: AudioProcessingState.ready,
          position: Duration.zero,
          seekable: next.seekable && !next.transcoded,
        );
        _queueReport(
          PlayerStateReport(
            state: 'PLAYING',
            positionSec: 0,
            durationSec: _effectiveDuration(next),
            trackUri: next.url,
            volume: _volume,
            muted: _muted,
          ),
        );
        return;
      } catch (_) {
        // Fall through to report STOPPED so the server recovers cleanly.
      }
    }

    final finishedUri = _currentMedia?.url ?? '';
    _currentMedia = null;
    audioHandler?.clearNowPlaying();
    _queueReport(
      PlayerStateReport(
        state: 'STOPPED',
        positionSec: 0,
        durationSec: 0,
        trackUri: finishedUri,
        volume: _volume,
        muted: _muted,
      ),
    );
  }

  Future<void> _handleBecomingNoisy() async {
    _resumeAfterInterruption = false;
    if (_disposed || !_backend.playing) return;
    await _backend.pause();
    _stopProgressTimer();
    audioHandler?.updateTransportState(
      playing: false,
      processingState: AudioProcessingState.ready,
      position: _backend.position,
      seekable:
          (_currentMedia?.seekable ?? true) &&
          !(_currentMedia?.transcoded ?? false),
    );
    _queueReport(
      PlayerStateReport(
        state: 'PAUSED_PLAYBACK',
        positionSec: _backend.position.inMilliseconds / 1000.0,
        durationSec: _effectiveDuration(_currentMedia),
        trackUri: _currentMedia?.url,
        volume: _volume,
        muted: _muted,
      ),
    );
  }

  Future<void> _applyEffectiveVolume() {
    final level = _muted ? 0.0 : (_volume / 100.0).clamp(0.0, 1.0);
    return _backend.setVolume(level);
  }

  double _effectiveDuration(PlayerMediaPayload? media) {
    if (media == null) return 0;
    if (media.transcoded || !media.seekable) {
      return media.durationSec;
    }
    final nativeSec = (_backend.duration?.inMilliseconds ?? 0) / 1000.0;
    if (nativeSec > 0 && media.durationSec > 0) {
      final ratio = nativeSec / media.durationSec;
      if (ratio >= 0.5 && ratio <= 1.5) return nativeSec;
    }
    return nativeSec > 0 ? nativeSec : media.durationSec;
  }

  Future<void> _handleInterruption(bool paused) async {
    if (_disposed || _currentMedia == null) return;
    if (paused) {
      if (!_backend.playing) return;
      _resumeAfterInterruption = true;
      await _backend.pause();
      _stopProgressTimer();
      audioHandler?.updateTransportState(
        playing: false,
        processingState: AudioProcessingState.ready,
        position: _backend.position,
        seekable:
            (_currentMedia?.seekable ?? true) &&
            !(_currentMedia?.transcoded ?? false),
      );
      _queueReport(
        PlayerStateReport(
          state: 'PAUSED_PLAYBACK',
          positionSec: _backend.position.inMilliseconds / 1000.0,
          durationSec: _effectiveDuration(_currentMedia),
          trackUri: _currentMedia?.url,
          volume: _volume,
          muted: _muted,
        ),
      );
    } else {
      if (!_resumeAfterInterruption) return;
      _resumeAfterInterruption = false;
      await _backend.play();
      _startProgressTimer();
      audioHandler?.updateTransportState(
        playing: true,
        processingState: AudioProcessingState.ready,
        position: _backend.position,
        seekable:
            (_currentMedia?.seekable ?? true) &&
            !(_currentMedia?.transcoded ?? false),
      );
      _queueReport(
        PlayerStateReport(
          state: 'PLAYING',
          positionSec: _backend.position.inMilliseconds / 1000.0,
          durationSec: _effectiveDuration(_currentMedia),
          trackUri: _currentMedia?.url,
          volume: _volume,
          muted: _muted,
        ),
      );
    }
  }

  void _maybePreloadNext() {
    final next = _nextMedia;
    if (next == null || next.url.isEmpty || _preloadingNext) return;
    final dur = _effectiveDuration(_currentMedia);
    final pos = _backend.position.inMilliseconds / 1000.0;
    if (dur <= 0 || (dur - pos) <= 20.0) {
      _preloadingNext = true;
      unawaited(
        _backend.preloadNextUrl(resolveUrl(next.url)).catchError((Object _) {
          // Allow a subsequent progress tick to retry if preload failed.
          if (_nextMedia?.url == next.url) {
            _preloadingNext = false;
          }
        }),
      );
    }
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_disposed || !_backend.playing || _currentMedia == null) return;
      _maybePreloadNext();
      _queueReport(
        PlayerStateReport(
          state: 'PLAYING',
          positionSec: _backend.position.inMilliseconds / 1000.0,
          durationSec: _effectiveDuration(_currentMedia),
          trackUri: _currentMedia?.url,
          volume: _volume,
          muted: _muted,
        ),
      );
    });
  }

  void _stopProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = null;
  }

  void _ack(
    String cmdId, {
    String? state,
    double? positionSec,
    double? durationSec,
    String? trackUri,
  }) {
    _queueReport(
      PlayerStateReport(
        cmdId: cmdId,
        ok: true,
        state: state,
        positionSec: positionSec ?? (_backend.position.inMilliseconds / 1000.0),
        durationSec: durationSec ?? _effectiveDuration(_currentMedia),
        trackUri: trackUri ?? _currentMedia?.url,
        volume: _volume,
        muted: _muted,
      ),
    );
  }

  Future<void> _reportQueue = Future<void>.value();

  /// State reports and command acks never block the audio work that triggered
  /// them: the server matches acks by cmdId and gives up on a command after
  /// ~10 s, so a slow POST must not hold up the next command either. A single
  /// slot keeps them in order.
  void _queueReport(PlayerStateReport report) {
    _reportQueue = _reportQueue.then((_) => _safeReport(report));
  }

  /// Resolves once every queued report has been sent (or dropped).
  @visibleForTesting
  Future<void> flushReports() => _reportQueue;

  Future<void> _safeReport(PlayerStateReport report) async {
    if (_disposed) return;
    try {
      await onReportState(report);
    } catch (_) {
      // Transient network errors during state reporting shouldn't crash audio;
      // retry once, since a dropped keep-alive connection is the usual cause.
      if (_disposed) return;
      try {
        await onReportState(report);
      } catch (_) {}
    }
  }

  Future<void> stopAndReset() async {
    _resumeAfterInterruption = false;
    _stopProgressTimer();
    _currentMedia = null;
    _nextMedia = null;
    _preloadingNext = false;
    audioHandler?.clearNowPlaying();
    try {
      await _backend.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    _stopProgressTimer();
    audioHandler?.clearNowPlaying();
    await _completedSub?.cancel();
    await _noisySub?.cancel();
    await _interruptionSub?.cancel();
    await _playingSub?.cancel();
    await _backend.dispose();
  }
}
