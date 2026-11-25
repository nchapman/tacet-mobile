import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/state/playback_clock.dart';

void main() {
  group('PlaybackClock', () {
    test('ticks forward monotonically while playing', () {
      final initial = syncPlaybackClock(
        null,
        zoneId: 'z1',
        trackKey: 'item-1',
        playing: true,
        serverPosSec: 10.0,
        positionUpdatedAtMs: 1000,
        durationSec: 200.0,
        nowMs: 1000,
      );
      expect(initial.displayPos, 10.0);

      final ticked = tickPlaybackClock(initial, 2000);
      expect(ticked.displayPos, closeTo(11.0, 0.05));
    });

    test('does not jump backward on small server jitter', () {
      final s0 = syncPlaybackClock(
        null,
        zoneId: 'z1',
        trackKey: 'item-1',
        playing: true,
        serverPosSec: 20.0,
        positionUpdatedAtMs: 10000,
        durationSec: 200.0,
        nowMs: 10000,
      );
      final s1 = tickPlaybackClock(s0, 12000); // displayPos ~ 22.0

      // Server reports slightly behind (21.2s at 12000ms) -> within jitter threshold.
      final s2 = syncPlaybackClock(
        s1,
        zoneId: 'z1',
        trackKey: 'item-1',
        playing: true,
        serverPosSec: 21.2,
        positionUpdatedAtMs: 12000,
        durationSec: 200.0,
        nowMs: 12000,
      );
      expect(s2.displayPos, greaterThanOrEqualTo(s1.displayPos));
    });

    test('snaps immediately on large seeks or track changes', () {
      final s0 = syncPlaybackClock(
        null,
        zoneId: 'z1',
        trackKey: 'item-1',
        playing: true,
        serverPosSec: 20.0,
        positionUpdatedAtMs: 10000,
        durationSec: 200.0,
        nowMs: 10000,
      );

      final seeked = syncPlaybackClock(
        s0,
        zoneId: 'z1',
        trackKey: 'item-1',
        playing: true,
        serverPosSec: 95.0,
        positionUpdatedAtMs: 11000,
        durationSec: 200.0,
        nowMs: 11000,
      );
      expect(seeked.displayPos, 95.0);

      final nextTrack = syncPlaybackClock(
        seeked,
        zoneId: 'z1',
        trackKey: 'item-2',
        playing: true,
        serverPosSec: 0.0,
        positionUpdatedAtMs: 12000,
        durationSec: 180.0,
        nowMs: 12000,
      );
      expect(nextTrack.displayPos, 0.0);
    });
  });
}
