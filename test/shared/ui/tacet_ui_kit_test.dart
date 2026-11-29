import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

void main() {
  testWidgets('Tacet Mix/Remix UI kit renders and handles interactions', (
    tester,
  ) async {
    var tapped = false;
    var switched = false;
    var chipTapped = false;

    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  TacetCard.glass(
                    child: Column(
                      children: [
                        TacetButton.primary(
                          label: 'Play',
                          leadingIcon: LucideIcons.play,
                          pill: true,
                          onPressed: () => tapped = true,
                        ),
                        const TacetBadge.hiRes(),
                        const TacetSignalBadge(
                          provider: 'qobuz',
                          format: 'FLAC 24/96',
                        ),
                        TacetChip(
                          label: 'Jazz',
                          selected: true,
                          onTap: () => chipTapped = true,
                        ),
                        TacetSwitch(
                          value: switched,
                          onChanged: (v) => switched = v,
                        ),
                        TacetSlider(value: 0.4, onChanged: (_) {}),
                        const TacetProgress(value: 0.5),
                        const TacetDivider(),
                        const TacetListRow(child: Text('Track Row')),
                        const PlayingBars(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Play'), findsOneWidget);
    expect(find.text('HI-RES'), findsOneWidget);
    expect(find.text('Qobuz'), findsOneWidget);
    expect(find.text('FLAC 24/96'), findsOneWidget);
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('Track Row'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.tap(find.text('Jazz'));
    await tester.tap(find.byType(TacetSwitch));
    await tester.pump();

    expect(tapped, isTrue);
    expect(chipTapped, isTrue);
    expect(switched, isTrue);
  });

  test('truncateAtSentence truncates cleanly on sentence boundaries', () {
    const longText =
        'Miles Davis recorded Kind of Blue in spring 1959 at Columbia 30th Street Studio in New York. '
        'It remains one of the most influential jazz albums ever made, featuring Bill Evans, John Coltrane, Cannonball Adderley, Paul Chambers, and Jimmy Cobb. '
        'Every track was captured in nearly first-take modal improvisation.';
    final res = truncateAtSentence(longText, targetWords: 20);
    expect(res.truncated, isTrue);
    expect(res.preview, endsWith('New York.'));

    final shortRes = truncateAtSentence('Short album note.', targetWords: 35);
    expect(shortRes.truncated, isFalse);
    expect(shortRes.preview, 'Short album note.');
  });

  testWidgets(
    'EditorialNote, ExplicitBadge, SignalPathTrigger, and TacetToaster',
    (tester) async {
      const longBio =
          'First sentence introduces the artist and their seminal recordings across four decades of jazz innovation. '
          'Second sentence adds deep historical context about their collaborations, studio sessions, and enduring legacy around the world. '
          'Third sentence wraps up with discography highlights.\n© Qobuz Editorial';
      const track = Track(
        id: 't1',
        source: 'local',
        title: 'So What',
        artist: 'Miles Davis',
        album: 'Kind of Blue',
        durationSec: 562,
        mime: 'audio/flac',
        ext: '.flac',
        sampleRate: 96000,
        bitDepth: 24,
        channels: 2,
        explicit: true,
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TacetMixScope(
            child: MaterialApp(
              home: Scaffold(
                body: Stack(
                  children: [
                    Column(
                      children: const [
                        ExplicitBadge(),
                        EditorialNote(
                          text: longBio,
                          title: 'About Miles Davis',
                          targetWords: 15,
                        ),
                        SignalPathTrigger(track: track, zone: null),
                      ],
                    ),
                    const TacetToaster(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('E'), findsOneWidget);
      expect(find.text('Read more'), findsOneWidget);

      // Open EditorialNote reader sheet
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('About Miles Davis'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();

      // Open SignalPath sheet
      await tester.tap(find.byType(SignalPathTrigger));
      await tester.pumpAndSettle();
      expect(find.text('Signal Path'), findsOneWidget);
      expect(find.text('Lossless · Hi-Res'), findsOneWidget);
      Navigator.of(tester.element(find.text('Signal Path'))).pop();
      await tester.pumpAndSettle();

      // Show and dismiss a Radio toast
      container
          .read(tacetToastProvider.notifier)
          .show(
            'Radio Started — So What',
            detail: '30 tracks queued',
            tone: TacetToastTone.radio,
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Radio Started — So What'), findsOneWidget);
      expect(find.text('30 tracks queued'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      expect(find.text('Radio Started — So What'), findsNothing);
    },
  );
}
