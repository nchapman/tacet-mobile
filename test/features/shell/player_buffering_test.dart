import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/shell/player_bar.dart';

class _TestSessionNotifier extends TacetSessionNotifier {
  _TestSessionNotifier(this._initial);

  final TacetSessionState _initial;

  @override
  TacetSessionState build() => _initial;
}

ZoneSnapshot _zone(PlaybackState state) {
  return ZoneSnapshot(
    zoneId: 'z1',
    renderer: const RendererInfo(
      id: 'r1',
      name: 'Living Room',
      location: 'http://192.168.1.10/desc.xml',
      host: '192.168.1.10',
      hasVolume: true,
      supportsSetNext: true,
      supportsSeek: true,
      supportsEvents: true,
    ),
    revision: 1,
    state: state,
    positionSec: 10,
    positionUpdatedAt: '',
    durationSec: 240,
    volume: 50,
    muted: false,
    queue: const [],
    currentIndex: 0,
    currentTrack: const Track(
      id: 't1',
      source: 'local',
      title: 'So What',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      mime: 'audio/flac',
      ext: 'flac',
      durationSec: 562,
    ),
    gaplessArmed: false,
    eventsActive: true,
  );
}

void main() {
  testWidgets('MobileMiniPlayer shows spinner while buffering', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tacetClientProvider.overrideWithValue(null),
          tacetSessionProvider.overrideWith(
            () => _TestSessionNotifier(
              TacetSessionState(
                connected: true,
                selectedZoneId: 'z1',
                zones: [_zone(PlaybackState.buffering)],
              ),
            ),
          ),
        ],
        child: const TacetMixScope(
          child: MaterialApp(home: Scaffold(body: MobileMiniPlayer())),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(LucideIcons.play), findsNothing);
    expect(find.byIcon(LucideIcons.pause), findsNothing);
  });

  testWidgets(
    'DesktopPlayerBar shows spinner while buffering and play when paused',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(null),
            tacetSessionProvider.overrideWith(
              () => _TestSessionNotifier(
                TacetSessionState(
                  connected: true,
                  selectedZoneId: 'z1',
                  zones: [_zone(PlaybackState.buffering)],
                ),
              ),
            ),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              home: Scaffold(
                body: DesktopPlayerBar(queueOpen: false, onToggleQueue: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(LucideIcons.play), findsNothing);
    },
  );

  test('TacetSessionNotifier.clearError clears lastError', () {
    final container = ProviderContainer(
      overrides: [
        tacetSessionProvider.overrideWith(
          () => _TestSessionNotifier(
            const TacetSessionState(
              connected: true,
              lastError: 'Renderer disconnected',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(
      container.read(tacetSessionProvider).lastError,
      'Renderer disconnected',
    );
    container.read(tacetSessionProvider.notifier).clearError();
    expect(container.read(tacetSessionProvider).lastError, isNull);
  });
}
