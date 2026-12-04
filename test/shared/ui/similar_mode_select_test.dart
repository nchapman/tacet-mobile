import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/shared/ui/similar_mode_select.dart';

import 'selector_test_app.dart';

/// Mirrors `web/src/components/SimilarModeSelect.tsx`: the selector shows the
/// server-advertised modes, falls back to `["smart"]` (and so hides) when none
/// were reported, and never offers a mode the server did not advertise.
void main() {
  Future<ValueNotifier<SimilarMode?>> pump(
    WidgetTester tester, {
    List<SimilarMode>? availableModes,
    SimilarMode value = SimilarMode.smart,
  }) async {
    final changed = ValueNotifier<SimilarMode?>(null);
    addTearDown(changed.dispose);
    await tester.pumpWidget(
      SelectorTestApp(
        child: SimilarModeSelect(
          value: value,
          availableModes: availableModes,
          onChanged: (m) => changed.value = m,
        ),
      ),
    );
    return changed;
  }

  testWidgets('hides when no modes were reported (web fallback ["smart"])', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(GestureDetector), findsNothing);
    expect(find.text('Personalized'), findsNothing);
    expect(find.text('Smart'), findsNothing);
    expect(find.text('Qobuz'), findsNothing);
  });

  testWidgets('hides for a single advertised mode', (tester) async {
    await pump(tester, availableModes: const [SimilarMode.qobuz]);
    expect(find.byType(GestureDetector), findsNothing);
    expect(find.text('Qobuz'), findsNothing);
  });

  testWidgets('shows exactly the advertised modes', (tester) async {
    await pump(
      tester,
      availableModes: const [SimilarMode.smart, SimilarMode.qobuz],
    );
    expect(find.text('Smart'), findsOneWidget);
    expect(find.text('Qobuz'), findsOneWidget);
    expect(find.text('Personalized'), findsNothing);
  });

  testWidgets('allows an advertised option when the current mode is absent', (
    tester,
  ) async {
    final changed = await pump(
      tester,
      availableModes: const [SimilarMode.personalized, SimilarMode.qobuz],
    );
    expect(find.text('Smart'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Personalized'));
    await tester.pump();
    expect(changed.value, SimilarMode.personalized);
  });

  testWidgets('reports a tapped mode and ignores the current one', (
    tester,
  ) async {
    final changed = await pump(
      tester,
      availableModes: const [SimilarMode.smart, SimilarMode.qobuz],
    );
    await tester.tap(find.text('Qobuz'));
    await tester.pump();
    expect(changed.value, SimilarMode.qobuz);

    await tester.tap(find.text('Smart'));
    await tester.pump();
    expect(changed.value, SimilarMode.qobuz, reason: 'already selected');
  });
}
