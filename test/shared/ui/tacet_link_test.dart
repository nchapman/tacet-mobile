import 'dart:ui' show SemanticsAction;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

import 'selector_test_app.dart';

void main() {
  testWidgets('only actionable links are focusable and activate on Enter', (
    tester,
  ) async {
    var navigations = 0;
    const style = TextStyle(fontSize: 13, color: Color(0xffaaaaaa));
    await tester.pumpWidget(
      SelectorTestApp(
        child: Column(
          children: [
            const TacetLink(
              label: 'Unknown album',
              onPressed: null,
              style: style,
            ),
            TacetLink(
              label: 'Artist',
              onPressed: () => navigations++,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
    final plain = tester
        .getSemantics(find.text('Unknown album'))
        .getSemanticsData();
    expect(plain.flagsCollection.isLink, isFalse);
    expect(plain.hasAction(SemanticsAction.tap), isFalse);
    final artist = tester.widget<Text>(find.text('Artist'));
    expect(artist.style, style);
    expect(artist.maxLines, 1);
    expect(artist.overflow, TextOverflow.ellipsis);
    expect(artist.textAlign, TextAlign.center);
    expect(
      tester
          .getSemantics(find.text('Artist'))
          .getSemanticsData()
          .flagsCollection
          .isLink,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(navigations, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(navigations, 1);
  });
}
