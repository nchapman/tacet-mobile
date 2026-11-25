import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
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
        useGoogleFonts: false,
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
}
