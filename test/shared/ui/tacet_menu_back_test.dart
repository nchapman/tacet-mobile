import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

void main() {
  testWidgets('system Back closes the open menu before leaving the page', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          initialRoute: '/tracks',
          routes: {
            '/': (_) => const Center(child: Text('Library')),
            '/tracks': (_) => Center(
              child: TacetMenu<String>(
                semanticLabel: 'Track actions',
                items: const [RemixMenuItem(value: 'play', label: 'Play next')],
                onSelected: selected.add,
              ),
            ),
          },
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Track actions'));
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsNothing);
    expect(selected, isEmpty);
    expect(find.bySemanticsLabel('Track actions'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsOneWidget);
  });
}
