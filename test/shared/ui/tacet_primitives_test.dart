import 'dart:ui' show SemanticsAction, SemanticsRole;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remix/remix.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/shared/ui/tacet_primitives.dart';

import 'selector_test_app.dart';

void main() {
  testWidgets('nested pages consume the IME once and restore both bars', (
    tester,
  ) async {
    const body = ValueKey('body');
    tester.view.padding = FakeViewPadding(
      bottom: 24 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      const SelectorTestApp(
        child: TacetPage(
          bottomNavigationBar: SizedBox(height: 60, child: Text('Shell bar')),
          body: DefaultTextStyle(
            style: TextStyle(fontSize: 18),
            child: TacetPage(
              bottomNavigationBar: SizedBox(
                height: 30,
                child: Text('Page bar'),
              ),
              body: SizedBox.expand(key: body),
            ),
          ),
        ),
      ),
    );
    final region = find.byKey(body);
    final height = tester.getSize(region).height;
    expect(MediaQuery.paddingOf(tester.element(region)).bottom, 0);
    expect(
      MediaQuery.paddingOf(tester.element(find.text('Shell bar'))).bottom,
      24,
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('Shell bar')))
          .style
          .fontFamily,
      TacetTheme.fontFamily,
    );
    expect(DefaultTextStyle.of(tester.element(region)).style.fontSize, 18);
    tester.view.viewInsets = FakeViewPadding(
      bottom: 200 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(find.text('Shell bar'), findsNothing);
    expect(find.text('Page bar'), findsNothing);
    expect(tester.getSize(region).height, height + 90 - 200);
    expect(MediaQuery.viewInsetsOf(tester.element(region)).bottom, 0);
    tester.view.resetViewInsets();
    await tester.pump();
    expect(tester.getSize(region).height, height);
  });

  testWidgets('disabled buttons are skipped; Enter and Space activate once', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      SelectorTestApp(
        child: Column(
          children: [
            const TacetPressable(onTap: null, child: Text('Unavailable')),
            TacetPressable(onTap: () => calls++, child: const Text('Play')),
          ],
        ),
      ),
    );
    final disabled = tester
        .getSemantics(find.text('Unavailable'))
        .getSemanticsData();
    expect(disabled.hasAction(SemanticsAction.tap), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, 2);
  });

  testWidgets(
    'spinner exposes loading semantics unless decorative and applies arc styles',
    (tester) async {
      Future<void> mount(TacetSpinner spinner) =>
          tester.pumpWidget(SelectorTestApp(child: spinner));
      RemixSpinnerPainter painter() =>
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(TacetSpinner),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as RemixSpinnerPainter;
      await mount(const TacetSpinner());
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Loading'))
            .getSemanticsData()
            .role,
        SemanticsRole.loadingSpinner,
      );
      expect(painter().indicatorColor, TacetColors.mutedForeground);
      await mount(
        const TacetSpinner(
          size: 18,
          strokeWidth: 3,
          color: TacetColors.sky,
          semanticsLabel: null,
        ),
      );
      expect(find.bySemanticsLabel('Loading'), findsNothing);
      expect(tester.getSize(find.byType(TacetSpinner)), const Size.square(18));
      expect(painter().indicatorColor, TacetColors.sky);
      expect(painter().strokeWidth, 3);
      expect(painter().strokeCap, StrokeCap.round);
    },
  );
}
