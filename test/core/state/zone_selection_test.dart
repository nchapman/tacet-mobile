import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

ZoneSnapshot _zone(String id, String name, {String kind = 'upnp'}) =>
    ZoneSnapshot(
      zoneId: id,
      renderer: RendererInfo(
        id: 'r-$id',
        name: name,
        location: 'http://192.168.1.50/desc.xml',
        host: '192.168.1.50',
        model: 'Speaker',
        kind: kind,
        hasVolume: true,
        supportsSetNext: true,
        supportsSeek: true,
        supportsEvents: true,
      ),
      revision: 1,
      state: PlaybackState.stopped,
      positionSec: 0,
      positionUpdatedAt: '',
      durationSec: 0,
      volume: 50,
      muted: false,
      queue: const [],
      currentIndex: -1,
      currentTrack: null,
      gaplessArmed: false,
      eventsActive: true,
      repeat: PlaybackRepeatMode.off,
      shuffle: false,
    );

void main() {
  group('Safe zone selection (never defaults to network renderers)', () {
    test('activeZone is null when selectedZoneId is null even if network zones exist', () {
      final state = TacetSessionState(
        connected: true,
        selectedZoneId: null,
        zones: [
          _zone('upnp-living-room', 'Living Room DAC'),
          _zone('upnp-bedroom', 'Bedroom Speaker'),
        ],
      );

      expect(state.activeZone, isNull);
    });

    test('activeZone is null when selectedZoneId is offline instead of falling back to another zone', () {
      final state = TacetSessionState(
        connected: true,
        selectedZoneId: 'mobile-this-phone',
        zones: [
          _zone('upnp-living-room', 'Living Room DAC'),
          _zone('upnp-bedroom', 'Bedroom Speaker'),
        ],
      );

      expect(state.activeZone, isNull);
    });

    test(
      'activeZone returns the matching zone when selectedZoneId is present',
      () {
        final local = _zone(
          'mobile-this-phone',
          'This Android',
          kind: 'browser',
        );
        final state = TacetSessionState(
          connected: true,
          selectedZoneId: 'mobile-this-phone',
          zones: [_zone('upnp-living-room', 'Living Room DAC'), local],
        );

        expect(state.activeZone?.zoneId, 'mobile-this-phone');
      },
    );

    test('resolveSelectedZone never falls back to a network zone when current is null or missing', () {
      final zones = [
        _zone('upnp-living-room', 'Living Room DAC'),
        _zone('upnp-bedroom', 'Bedroom Speaker'),
      ];

      expect(TacetSessionNotifier.resolveSelectedZone(zones, null), isNull);
      expect(
        TacetSessionNotifier.resolveSelectedZone(zones, 'mobile-reconnecting'),
        'mobile-reconnecting',
      );
      expect(
        TacetSessionNotifier.resolveSelectedZone(zones, 'upnp-bedroom'),
        'upnp-bedroom',
      );
    });
  });
}
