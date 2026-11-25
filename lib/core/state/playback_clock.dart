import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import 'tacet_session.dart';

const double kJitterThresholdSec = 4.0;
const double _minSlewRate = 0.85;
const double _maxSlewRate = 1.15;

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

  @override
  double build() {
    final zone = ref.watch(tacetSessionProvider.select((s) => s.activeZone));

    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });

    if (zone == null) {
      _clock = null;
      _timer?.cancel();
      _timer = null;
      return 0;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final playing = zone.state == PlaybackState.playing;
    final trackKey =
        zone.currentItemId ??
        zone.currentTrack?.id ??
        'idx:${zone.currentIndex}';
    final duration = zone.durationSec > 0
        ? zone.durationSec
        : (zone.currentTrack?.durationSec ?? 0);

    _clock = syncPlaybackClock(
      _clock,
      zoneId: zone.zoneId,
      trackKey: trackKey,
      playing: playing,
      serverPosSec: zone.positionSec,
      positionUpdatedAtMs: _parseIsoMs(zone.positionUpdatedAt),
      durationSec: duration,
      nowMs: nowMs,
    );

    if (playing) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        final current = _clock;
        if (current == null || !current.playing) return;
        final next = tickPlaybackClock(
          current,
          DateTime.now().millisecondsSinceEpoch,
        );
        _clock = next;
        state = next.displayPos;
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }

    return _clock!.displayPos;
  }
}

/// Live smoothly-ticking playback position (in seconds) for the active zone.
final playbackPositionProvider =
    NotifierProvider<PlaybackClockNotifier, double>(PlaybackClockNotifier.new);
