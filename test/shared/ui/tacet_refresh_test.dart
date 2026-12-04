import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:tacet_mobile/shared/ui/tacet_refresh.dart';

Future<void> _mount(
  WidgetTester tester,
  Widget child,
  Future<void> Function() refresh,
) => tester.pumpWidget(
  MaterialApp(
    home: TacetRefresh(onRefresh: refresh, child: child),
  ),
);

Future<TestGesture> _pull(WidgetTester tester, double distance) async {
  final gesture = await tester.startGesture(const Offset(120, 80));
  await gesture.moveBy(const Offset(0, 24)); // Win the vertical drag arena.
  for (var i = 0; i < 8; i++) {
    await gesture.moveBy(Offset(0, distance / 8));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

void main() {
  testWidgets(
    'short lists refresh on release and wait for the request before accepting another pull',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await _mount(
        tester,
        ListView(children: const [SizedBox(height: 40)]),
        () {
          calls++;
          return pending.future;
        },
      );
      await (await _pull(tester, 40)).up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      final gesture = await _pull(tester, 440);
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, 0);
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, 1);
      await (await _pull(tester, 440)).up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, 1);
      pending.complete();
      await tester.pumpAndSettle();
      await (await _pull(tester, 440)).up();
      await tester.pumpAndSettle();
      expect(calls, 2);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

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
      await (await _pull(tester, 440)).up();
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
            height: 520,
            child: ListView(children: const [SizedBox(height: 1200)]),
          ),
          const SizedBox(height: 1000),
        ],
      ),
      () async {
        calls++;
      },
    );
    await (await _pull(tester, 400)).up();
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
