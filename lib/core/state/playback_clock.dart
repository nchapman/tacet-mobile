import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import 'tacet_session.dart';

const double kJitterThresholdSec = 4.0;
const double _minSlewRate = 0.85;
const double _maxSlewRate = 1.15;

/// Identity of the track the clock is tracking, matching `usePlaybackClock`
/// on web. During external playback (Spotify Connect / AirPlay / a renderer's
/// own queue) the server reports an empty [currentItemId] and often no track
/// id, so fall back to `title\0artist` so metadata-only track changes reset
/// the clock cleanly; an empty-string id is treated as absent.
String playbackTrackKey(ZoneSnapshot z) {
  final itemId = z.currentItemId;
  if (itemId != null && itemId.isNotEmpty) return itemId;
  final trackId = z.currentTrack?.id;
  if (trackId != null && trackId.isNotEmpty) return trackId;
  final track = z.currentTrack;
  // Web keys on title\0artist\0album so two external tracks sharing
  // title+artist but on different albums still reset the clock.
  if (track != null) {
    return '${track.title}\u0000${track.artist}\u0000${track.album}';
  }
  return 'idx:${z.currentIndex}';
}

class PlaybackClockState {
  const PlaybackClockState({
    required this.zoneId,
    required this.trackKey,
    required this.displayPos,
    required this.targetPos,
    required this.targetUpdatedMs,
    required this.lastTickMs,
    required this.playing,
    required this.durationSec,
  });

  final String zoneId;
  final String trackKey;
  final double displayPos;
  final double targetPos;
  final int targetUpdatedMs;
  final int lastTickMs;
  final bool playing;
  final double durationSec;

  PlaybackClockState copyWith({double? displayPos, int? lastTickMs}) {
    return PlaybackClockState(
      zoneId: zoneId,
      trackKey: trackKey,
      displayPos: displayPos ?? this.displayPos,
      targetPos: targetPos,
      targetUpdatedMs: targetUpdatedMs,
      lastTickMs: lastTickMs ?? this.lastTickMs,
      playing: playing,
      durationSec: durationSec,
    );
  }
}

double _clampPos(double pos, double durationSec) {
  final nonNeg = pos < 0 ? 0.0 : pos;
  return durationSec > 0 ? math.min(durationSec, nonNeg) : nonNeg;
}

double estimateServerPos({
  required double serverPosSec,
  required int positionUpdatedAtMs,
  required bool playing,
  required double durationSec,
  required int nowMs,
}) {
  if (!playing || positionUpdatedAtMs <= 0) {
    return _clampPos(serverPosSec, durationSec);
  }
  final elapsedSec = math.max(0.0, (nowMs - positionUpdatedAtMs) / 1000.0);
  return _clampPos(serverPosSec + elapsedSec, durationSec);
}

PlaybackClockState syncPlaybackClock(
  PlaybackClockState? prev, {
  required String zoneId,
  required String trackKey,
  required bool playing,
  required double serverPosSec,
  required int positionUpdatedAtMs,
  required double durationSec,
  required int nowMs,
}) {
  final estServer = estimateServerPos(
    serverPosSec: serverPosSec,
    positionUpdatedAtMs: positionUpdatedAtMs,
    playing: playing,
    durationSec: durationSec,
    nowMs: nowMs,
  );

  final sameTrack =
      prev != null && prev.zoneId == zoneId && prev.trackKey == trackKey;
  if (!sameTrack) {
    return PlaybackClockState(
      zoneId: zoneId,
      trackKey: trackKey,
      displayPos: estServer,
      targetPos: serverPosSec,
      targetUpdatedMs: positionUpdatedAtMs,
      lastTickMs: nowMs,
      playing: playing,
      durationSec: durationSec,
    );
  }

  final current = prev.playing
      ? tickPlaybackClock(prev, nowMs).displayPos
      : prev.displayPos;
  final delta = estServer - current;

  final shouldSnap =
      (!prev.playing && playing) ||
      delta.abs() > kJitterThresholdSec ||
      (!playing && delta.abs() > 1.0);

  return PlaybackClockState(
    zoneId: zoneId,
    trackKey: trackKey,
    displayPos: shouldSnap ? estServer : current,
    targetPos: serverPosSec,
    targetUpdatedMs: positionUpdatedAtMs,
    lastTickMs: nowMs,
    playing: playing,
    durationSec: durationSec,
  );
}

PlaybackClockState tickPlaybackClock(PlaybackClockState state, int nowMs) {
  if (!state.playing) {
    return state.copyWith(lastTickMs: nowMs);
  }
  final dtSec = math.max(0.0, (nowMs - state.lastTickMs) / 1000.0);
  if (dtSec == 0) return state;

  final estServerAtPrev = estimateServerPos(
    serverPosSec: state.targetPos,
    positionUpdatedAtMs: state.targetUpdatedMs,
    playing: true,
    durationSec: state.durationSec,
    nowMs: state.lastTickMs,
  );
  final delta = estServerAtPrev - state.displayPos;

  var rate = 1.0;
  if (delta.abs() > 0.15) {
    rate = (1.0 + delta * 0.15).clamp(_minSlewRate, _maxSlewRate);
  }

  final nextPos = _clampPos(state.displayPos + dtSec * rate, state.durationSec);
  return state.copyWith(displayPos: nextPos, lastTickMs: nowMs);
}

int _parseIsoMs(String iso) {
  if (iso.isEmpty) return 0;
  final parsed = DateTime.tryParse(iso);
  return parsed?.millisecondsSinceEpoch ?? 0;
}

class PlaybackClockNotifier extends Notifier<double> {
  PlaybackClockState? _clock;
  Timer? _timer;
  bool _backgroundPaused = false;

  void _ensureTimer() {
    final current = _clock;
    if (_backgroundPaused || current == null || !current.playing) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
      final c = _clock;
      if (c == null || !c.playing) return;
      final next = tickPlaybackClock(c, DateTime.now().millisecondsSinceEpoch);
      _clock = next;
      state = next.displayPos;
    });
  }

  /// Pauses the 250ms UI ticker while the app is backgrounded.
  void pauseTicking() {
    _backgroundPaused = true;
    _timer?.cancel();
    _timer = null;
  }

  /// Resumes ticking on foreground resume and catches up monotonically.
  void resumeTicking() {
    if (!_backgroundPaused) return;
    _backgroundPaused = false;
    final current = _clock;
    if (current != null && current.playing) {
      final next = tickPlaybackClock(
        current,
        DateTime.now().millisecondsSinceEpoch,
      );
      _clock = next;
      state = next.displayPos;
    }
    _ensureTimer();
  }

  @override
  double build() {
    // Select only the timing-relevant fields as a value-equal Record so
    // volume, mute, shuffle, repeat, or queue edits never rebuild the clock.
    final snap = ref.watch(
      tacetSessionProvider.select((s) {
        final z = s.activeZone;
        if (z == null) return null;
        return (
          zoneId: z.zoneId,
          playing: z.state == PlaybackState.playing,
          positionSec: z.positionSec,
          positionUpdatedAt: z.positionUpdatedAt,
          durationSec: z.durationSec > 0
              ? z.durationSec
              : (z.currentTrack?.durationSec ?? 0),
          trackKey: playbackTrackKey(z),
        );
      }),
    );

    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });

    if (snap == null) {
      _clock = null;
      _timer?.cancel();
      _timer = null;
      return 0;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _clock = syncPlaybackClock(
      _clock,
      zoneId: snap.zoneId,
      trackKey: snap.trackKey,
      playing: snap.playing,
      serverPosSec: snap.positionSec,
      positionUpdatedAtMs: _parseIsoMs(snap.positionUpdatedAt),
      durationSec: snap.durationSec,
      nowMs: nowMs,
    );

    _ensureTimer();
    return _clock!.displayPos;
  }
}

/// Live smoothly-ticking playback position (in seconds) for the active zone.
final playbackPositionProvider =
    NotifierProvider<PlaybackClockNotifier, double>(PlaybackClockNotifier.new);
