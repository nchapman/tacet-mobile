import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/tacet_radio_button.dart';

const _station = RadioStationSummary(
  seedKind: RadioSeedKind.track,
  seedLabel: 'So What',
  trackCount: 12,
);

class _IdleSession extends TacetSessionNotifier {
  _IdleSession({this.startingRadioKey});

  final String? startingRadioKey;

  @override
  TacetSessionState build() =>
      TacetSessionState(connected: true, startingRadioKey: startingRadioKey);
}

void main() {
  group('radioKindLabel', () {
    test('labels seed kinds as Song/Album/Artist Radio like web', () {
      expect(radioKindLabel(RadioSeedKind.track), 'Song Radio');
      expect(radioKindLabel(RadioSeedKind.album), 'Album Radio');
      expect(radioKindLabel(RadioSeedKind.artist), 'Artist Radio');
    });
  });

  group('radioSeedKey', () {
    test('is kind:id without a suffix and kind:id:suffix with one', () {
      expect(radioSeedKey(RadioSeedKind.album, 'a1'), 'album:a1');
      expect(
        radioSeedKey(RadioSeedKind.album, 'a1', keySuffix: 'suggested'),
        'album:a1:suggested',
      );
      expect(
        radioSeedKey(RadioSeedKind.album, 'a1', keySuffix: ''),
        'album:a1',
      );
    });
  });

  testWidgets('TacetRadioButton defaults to the web hero label', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(_IdleSession.new)],
        child: TacetMixScope(
          child: const MaterialApp(
            home: Scaffold(
              body: TacetRadioButton(
                kind: RadioSeedKind.album,
                seedId: 'local:a1',
                fallbackLabel: 'Kind of Blue',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Start Album Radio from Kind of Blue'), findsOneWidget);
  });

  testWidgets('TacetRadioIconButton renders nothing for an empty seed', (
    tester,
  ) async {
    // External tracks carry `id: ""`; web's RadioIconButton returns null.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(_IdleSession.new)],
        child: TacetMixScope(
          child: const MaterialApp(
            home: Scaffold(
              body: TacetRadioIconButton(
                kind: RadioSeedKind.track,
                seedId: '',
                tooltip: 'Start Song Radio from X',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Start Song Radio from X'), findsNothing);
    expect(find.byIcon(LucideIcons.radio), findsNothing);
  });

  group('radioStartedTitle', () {
    test('prefers the seed label', () {
      expect(
        radioStartedTitle(station: _station, options: null),
        'So What Radio Started',
      );
      // Web only uses the server's seedLabel; an empty one falls back to
      // the kind ("<Kind> Started"), never to a client-side label.
      expect(
        radioStartedTitle(
          station: const RadioStationSummary(
            seedKind: RadioSeedKind.track,
            seedLabel: '',
            trackCount: 1,
          ),
          options: null,
        ),
        'Song Radio Started',
      );
    });

    test('names shelf-scoped stations by their shelf', () {
      const unlabeled = RadioStationSummary(
        seedKind: RadioSeedKind.album,
        seedLabel: '',
        trackCount: 3,
      );
      expect(
        radioStartedTitle(
          station: unlabeled,
          options: const RadioStartOptions(candidateAlbumIds: ['a1']),
        ),
        'Suggested Albums Radio Started',
      );
      expect(
        radioStartedTitle(
          station: unlabeled,
          options: const RadioStartOptions(candidateArtistIds: ['x']),
        ),
        'Suggested Artists Radio Started',
      );
    });

    test('falls back to the seed kind label', () {
      expect(
        radioStartedTitle(
          station: const RadioStationSummary(
            seedKind: RadioSeedKind.track,
            seedLabel: '',
            trackCount: 3,
          ),
          options: const RadioStartOptions(candidateAlbumIds: []),
        ),
        'Song Radio Started',
      );
    });
  });

  testWidgets(
    'TacetRadioIconButton tooltip reads "Start Song Radio" and spins on its own key',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetSessionProvider.overrideWith(
              () => _IdleSession(startingRadioKey: 'album:a1:suggested'),
            ),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(
                body: Row(
                  children: [
                    TacetRadioIconButton(
                      kind: RadioSeedKind.track,
                      seedId: 't1',
                    ),
                    TacetRadioIconButton(
                      kind: RadioSeedKind.album,
                      seedId: 'a1',
                      options: RadioStartOptions(
                        candidateAlbumIds: ['a2'],
                        keySuffix: 'suggested',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      // Shelf-scoped album button is the busy one.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(LucideIcons.radio), findsOneWidget);

      // Hover the track button to reveal the default tooltip.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.byIcon(LucideIcons.radio)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Start Song Radio'), findsOneWidget);
    },
  );
}
