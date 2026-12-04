import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/shared/ui/tacet_primitives.dart';
import 'package:tacet_mobile/shared/ui/tacet_refresh.dart';

Future<void> _mount(
  WidgetTester tester,
  Widget child,
  Future<void> Function() refresh, {
  ScrollPhysics physics = const ClampingScrollPhysics(),
}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: ScrollConfiguration(
      behavior: const ScrollBehavior().copyWith(physics: physics),
      child: TacetRefresh(onRefresh: refresh, child: child),
    ),
  ),
);

Future<TestGesture> _pull(WidgetTester tester, {double distance = 160}) async {
  final gesture = await tester.startGesture(const Offset(120, 100));
  await gesture.moveBy(const Offset(0, 24)); // Win the vertical drag arena.
  for (var i = 0; i < 4; i++) {
    await gesture.moveBy(Offset(0, distance / 4));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

void main() {
  for (final physics in [
    const ClampingScrollPhysics(),
    const BouncingScrollPhysics(),
  ]) {
    testWidgets(
      '$physics refreshes short content only on release, once until complete',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final pending = Completer<void>();
        var calls = 0;
        await _mount(
          tester,
          ListView(
            controller: controller,
            children: const [SizedBox(height: 40)],
          ),
          () {
            calls++;
            return pending.future;
          },
          physics: physics,
        );
        final gesture = await _pull(tester);
        expect(
          controller.offset,
          physics is BouncingScrollPhysics ? lessThan(0) : equals(0),
        );
        expect(find.byType(TacetSpinner), findsOneWidget);
        expect(calls, 0);
        await gesture.up();
        await tester.pump();
        expect(calls, 1);
        await tester.pump(const Duration(seconds: 1));
        await (await _pull(tester)).up();
        await tester.pump();
        expect(calls, 1);
        expect(find.byType(TacetSpinner), findsOneWidget);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.byType(TacetSpinner), findsNothing);
        await (await _pull(tester)).up();
        expect(calls, 2);
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('short, canceled, and retracted pulls do not refresh', (
    tester,
  ) async {
    var calls = 0;
    await _mount(
      tester,
      ListView(children: const [SizedBox(height: 2000)]),
      () async {
        calls++;
      },
    );
    await (await _pull(tester, distance: 28)).up();
    await tester.pumpAndSettle();
    await (await _pull(tester)).cancel();
    await tester.pumpAndSettle();
    final gesture = await _pull(tester);
    await gesture.moveBy(const Offset(0, -145));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(TacetSpinner), findsNothing);
  });

  testWidgets(
    'programmatic scroll and a pull starting away from the edge do not refresh',
    (tester) async {
      var calls = 0;
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _mount(
        tester,
        ListView(
          controller: controller,
          children: const [SizedBox(height: 2000)],
        ),
        () async {
          calls++;
        },
      );
      controller.jumpTo(60);
      await (await _pull(tester)).up();
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      controller.jumpTo(200);
      final scroll = controller.animateTo(
        -150,
        duration: const Duration(milliseconds: 300),
        curve: Curves.linear,
      );
      await tester.pumpAndSettle();
      await scroll;
      expect(calls, 0);
      expect(find.byType(TacetSpinner), findsNothing);
    },
  );

  testWidgets('nested vertical and horizontal scrolling do not arm refresh', (
    tester,
  ) async {
    var calls = 0;
    await _mount(
      tester,
      ListView(
        children: [
          SizedBox(
            height: 380,
            child: ListView(children: const [SizedBox(height: 1200)]),
          ),
          const SizedBox(height: 1000),
        ],
      ),
      () async {
        calls++;
      },
    );
    final nested = await _pull(tester);
    expect(find.byType(TacetSpinner), findsNothing);
    await nested.up();
    await tester.pumpAndSettle();
    await _mount(
      tester,
      ListView(
        scrollDirection: Axis.horizontal,
        children: const [SizedBox(width: 2000)],
      ),
      () async {
        calls++;
      },
    );
    await tester.dragFrom(const Offset(100, 100), const Offset(280, 180));
    await tester.pumpAndSettle();
    expect(calls, 0);
  });
}
