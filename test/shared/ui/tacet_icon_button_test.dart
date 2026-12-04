import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

void main() {
  testWidgets('36dp icon buttons keep their size but hit-test a 44dp ring', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              // Bars are at least 44dp tall, which leaves room for the ring.
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TacetIconButton.ghost(
                      icon: LucideIcons.speaker,
                      semanticLabel: 'Output devices',
                      onPressed: () => taps++,
                    ),
                    const SizedBox(width: 8),
                    TacetIconButton.ghost(
                      icon: LucideIcons.listMusic,
                      semanticLabel: 'Queue',
                      onPressed: () => taps++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Layout is unchanged: the circle (and the gap to its neighbour) is 36dp.
    final first = tester.getRect(find.byType(RemixIconButton).first);
    expect(first.size, const Size(36, 36));
    final second = tester.getRect(find.byType(RemixIconButton).last);
    expect(second.left - first.right, 8);

    // 3dp above the circle is inside the 44dp ring: counts as a tap…
    await tester.tapAt(Offset(first.center.dx, first.top - 3));
    await tester.pump();
    expect(taps, 1);

    // …6dp above is outside it: nothing happens.
    await tester.tapAt(Offset(first.center.dx, first.top - 6));
    await tester.pump();
    expect(taps, 1);

    // Inside still works, and the neighbour's ring does not steal it.
    await tester.tap(find.bySemanticsLabel('Queue'));
    await tester.pump();
    expect(taps, 2);
  });
}
