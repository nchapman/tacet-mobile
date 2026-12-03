import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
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

  group('playbackTrackKey', () {
    ZoneSnapshot zone({
      String? currentItemId,
      Track? currentTrack,
      int currentIndex = -1,
    }) => ZoneSnapshot(
      zoneId: 'z1',
      renderer: const RendererInfo(
        id: 'wiim',
        name: 'WiiM',
        location: 'http://192.168.1.5/desc.xml',
        host: '192.168.1.5',
        kind: 'upnp',
        hasVolume: true,
        supportsSetNext: true,
        supportsSeek: true,
        supportsEvents: true,
      ),
      revision: 1,
      state: PlaybackState.playing,
      positionSec: 0,
      positionUpdatedAt: '',
      durationSec: 0,
      volume: 50,
      muted: false,
      queue: const [],
      currentIndex: currentIndex,
      currentItemId: currentItemId,
      currentTrack: currentTrack,
      gaplessArmed: false,
      eventsActive: true,
      repeat: PlaybackRepeatMode.off,
      shuffle: false,
    );

    const external = Track(
      id: '',
      source: 'upnp',
      title: 'Blue in Green',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      durationSec: 213,
      mime: 'audio/flac',
      ext: 'flac',
    );

    test('prefers a non-empty currentItemId', () {
      expect(playbackTrackKey(zone(currentItemId: 'item-1')), 'item-1');
    });

    test('treats an empty currentItemId as external and keys on title0artist0album', () {
      // Web: `${title}\0${artist}\0${album}`.
      expect(
        playbackTrackKey(zone(currentItemId: '', currentTrack: external)),
        'Blue in Green\u0000Miles Davis\u0000Kind of Blue',
      );
      expect(
        playbackTrackKey(zone(currentTrack: external)),
        'Blue in Green\u0000Miles Davis\u0000Kind of Blue',
      );
    });

    test('prefers the track id when the external track carries one', () {
      expect(
        playbackTrackKey(
          zone(
            currentItemId: '',
            currentTrack: const Track(
              id: 'qobuz:42',
              source: 'qobuz',
              title: 'So What',
              artist: 'Miles Davis',
              album: 'Kind of Blue',
              durationSec: 562,
              mime: 'audio/flac',
              ext: 'flac',
            ),
          ),
        ),
        'qobuz:42',
      );
    });

    test('falls back to the queue index when nothing else is known', () {
      expect(playbackTrackKey(zone(currentIndex: 3)), 'idx:3');
    });

    test('blank external metadata yields a stable (degenerate) key like web', () {
      // Mirrors usePlaybackClock: a current track with no id, title, or artist
      // keys on the empty title\0artist pair rather than the queue index.
      const blank = Track(
        id: '',
        source: 'upnp',
        title: '',
        artist: '',
        album: '',
        durationSec: 0,
        mime: 'audio/flac',
        ext: 'flac',
      );
      expect(
        playbackTrackKey(zone(currentItemId: '', currentTrack: blank)),
        '\u0000\u0000',
      );
    });
  });
}
