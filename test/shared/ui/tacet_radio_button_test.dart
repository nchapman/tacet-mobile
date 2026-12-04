import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:remix/remix.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/shared/ui/tacet_radio_button.dart';

import 'selector_test_app.dart';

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

class _RecordingSession extends _IdleSession {
  RadioSeedKind? startedKind;
  String? startedId;
  List<String>? albumIds;
  List<String>? artistIds;
  String? suffix;

  @override
  Future<RadioStationSummary?> startRadio({
    required RadioSeedKind kind,
    required String id,
    int? limit,
    RadioScope? scope,
    List<String>? candidateAlbumIds,
    List<String>? candidateArtistIds,
    String? keySuffix,
  }) async {
    startedKind = kind;
    startedId = id;
    albumIds = candidateAlbumIds;
    artistIds = candidateArtistIds;
    suffix = keySuffix;
    return _station;
  }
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
        child: const SelectorTestApp(
          child: TacetRadioButton(
            kind: RadioSeedKind.album,
            seedId: 'local:a1',
            fallbackLabel: 'Kind of Blue',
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
        child: const SelectorTestApp(
          child: TacetRadioIconButton(
            kind: RadioSeedKind.track,
            seedId: '',
            tooltip: 'Start Song Radio from X',
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Start Song Radio from X'), findsNothing);
    expect(find.byIcon(LucideIcons.radio), findsNothing);
  });

  testWidgets('icon action forwards the shelf seed and options', (
    tester,
  ) async {
    final session = _RecordingSession();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(() => session)],
        child: const SelectorTestApp(
          child: TacetRadioIconButton(
            kind: RadioSeedKind.album,
            seedId: 'a1',
            tooltip: 'Start suggested radio',
            options: RadioStartOptions(
              candidateAlbumIds: ['a2'],
              candidateArtistIds: ['p1'],
              keySuffix: 'suggested',
            ),
          ),
        ),
      ),
    );
    final trigger = find.bySemanticsLabel('Start suggested radio');
    expect(
      tester.getSemantics(trigger),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tester.tap(trigger);
    await tester.pump();
    expect(session.startedKind, RadioSeedKind.album);
    expect(session.startedId, 'a1');
    expect(session.albumIds, ['a2']);
    expect(session.artistIds, ['p1']);
    expect(session.suffix, 'suggested');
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
          child: const SelectorTestApp(
            child: Row(
              children: [
                TacetRadioIconButton(kind: RadioSeedKind.track, seedId: 't1'),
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
      );

      // Shelf-scoped album button is the busy one.
      expect(find.byType(RemixSpinner), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Start Song Radio')),
        isSemantics(isButton: true, hasTapAction: false),
      );

      // Hover the track button to reveal the default tooltip.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(
        tester.getCenter(find.bySemanticsLabel('Start Song Radio')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Start Song Radio'), findsOneWidget);
    },
  );
}
