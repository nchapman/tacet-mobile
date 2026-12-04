import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/shared/ui/tacet_toast.dart';

import 'selector_test_app.dart';

void main() {
  testWidgets('announces full messages separately from actionable dismissal', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SelectorTestApp(
          child: Stack(
            fit: StackFit.expand,
            children: [TacetToaster(error: 'Disconnected')],
          ),
        ),
      ),
    );
    container
        .read(tacetToastProvider.notifier)
        .show('Playing', detail: 'Track one');
    await tester.pumpAndSettle();
    for (final message in ['Playing\nTrack one', 'Disconnected']) {
      final node = tester.getSemantics(find.bySemanticsLabel(message));
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    }
    final dismiss = find.bySemanticsLabel('Dismiss notification');
    expect(dismiss, findsOneWidget);
    expect(tester.getSize(dismiss).shortestSide, greaterThanOrEqualTo(48));
    tester.semantics.tap(find.semantics.byLabel('Dismiss notification'));
    await tester.pump();
    expect(find.text('Playing'), findsNothing);
    expect(find.text('Disconnected'), findsOneWidget);
    expect(dismiss, findsNothing);
  });

  testWidgets('stack stays reachable when the page is short', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(tacetToastProvider.notifier);
    for (final title in ['First', 'Second', 'Newest']) {
      notifier.show(title);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SelectorTestApp(
          child: SizedBox(
            width: 400,
            height: 120,
            child: Stack(children: [TacetToaster()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.text('First');
    expect(find.text('Newest').hitTestable(), findsOneWidget);
    await tester.ensureVisible(first);
    expect(first.hitTestable(), findsOneWidget);
  });

  testWidgets(
    'stack cap, manual dismissal and timeouts respect individual IDs',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(tacetToastProvider.notifier);
      List<TacetToastItem> items() => container.read(tacetToastProvider);
      notifier.show('evicted', duration: const Duration(milliseconds: 1));
      notifier.show('short', duration: const Duration(seconds: 1));
      notifier.show('duplicate');
      notifier.show('duplicate');
      expect(items().map((e) => e.title), ['short', 'duplicate', 'duplicate']);
      final survivor = items().last.id;
      notifier.dismiss(items()[1].id);
      await tester.pump(const Duration(seconds: 1));
      expect(items().single.id, survivor);
      await tester.pump(const Duration(seconds: 3));
      expect(items(), isEmpty);
    },
  );
}
