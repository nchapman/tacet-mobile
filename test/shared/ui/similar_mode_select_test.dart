import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/shared/ui/similar_mode_select.dart';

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
      MaterialApp(
        home: Scaffold(
          body: SimilarModeSelect(
            value: value,
            availableModes: availableModes,
            onChanged: (m) => changed.value = m,
          ),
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
