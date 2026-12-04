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
              // A bar-like parent: 44dp tall with room around the buttons.
              // (Hit testing starts at the parent, so the ring is effective
              // wherever the parent leaves space — see _MinTapTarget.)
              child: SizedBox(
                width: 200,
                height: 44,
                child: Row(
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

    // The gap between adjacent buttons counts for the button it is next to…
    await tester.tapAt(Offset(first.right + 3, first.center.dy));
    await tester.pump();
    expect(taps, 1);
    await tester.tapAt(Offset(second.left - 3, second.center.dy));
    await tester.pump();
    expect(taps, 2);

    // …as do 3dp above, below and to the right (the far edge is not dead)…
    await tester.tapAt(Offset(first.center.dx, first.top - 3));
    await tester.tapAt(Offset(first.center.dx, first.bottom + 3));
    await tester.tapAt(Offset(second.right + 3, second.center.dy));
    await tester.pump();
    expect(taps, 5);

    // …while 6dp away is outside the 44dp ring.
    await tester.tapAt(Offset(first.center.dx, first.top - 6));
    await tester.pump();
    expect(taps, 5);

    // Inside still works, and the neighbour's ring does not steal it.
    await tester.tap(find.bySemanticsLabel('Queue'));
    await tester.pump();
    expect(taps, 6);
  });
}
