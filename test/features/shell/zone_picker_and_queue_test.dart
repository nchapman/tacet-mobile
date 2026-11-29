import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/shell/zone_picker_sheet.dart';

class _FakeLocalPlayerNotifier extends LocalPlayerNotifier {
  @override
  LocalPlayerState build() => const LocalPlayerState(
    enabled: false,
    status: LocalPlayerStatus.disabled,
    name: 'iPhone',
  );
}

class _ZoneTestSessionNotifier extends TacetSessionNotifier {
  _ZoneTestSessionNotifier(this._initial);

  final TacetSessionState _initial;
  String? selectedZone;

  @override
  TacetSessionState build() => _initial;

  @override
  Future<void> selectZone(String zoneId) async {
    selectedZone = zoneId;
    state = state.copyWith(selectedZoneId: zoneId);
  }
}

ZoneSnapshot _zone(String id, String name, String host, String model) =>
    ZoneSnapshot(
      zoneId: id,
      renderer: RendererInfo(
        id: 'r-$id',
        name: name,
        location: 'http://$host/desc.xml',
        host: host,
        model: model,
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
  testWidgets('ZonePickerSheet lists zones and selects tapped zone', (
    tester,
  ) async {
    final notifier = _ZoneTestSessionNotifier(
      TacetSessionState(
        connected: true,
        selectedZoneId: 'z1',
        zones: [
          _zone('z1', 'Living Room DAC', '192.168.1.50', 'WiiM Pro'),
          _zone('z2', 'Office Streamer', '192.168.1.51', 'BlueSound'),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          localPlayerProvider.overrideWith(_FakeLocalPlayerNotifier.new),
          tacetSessionProvider.overrideWith(() => notifier),
        ],
        child: const TacetMixScope(
          child: MaterialApp(home: Scaffold(body: ZonePickerSheet())),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Living Room DAC'), findsOneWidget);
    expect(find.text('Office Streamer'), findsOneWidget);

    await tester.tap(find.text('Office Streamer'));
    await tester.pump();
    expect(notifier.selectedZone, 'z2');
  });
}
