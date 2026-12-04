import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/shared/ui/signal_path_sheet.dart';

import 'selector_test_app.dart';

void main() {
  for (final compact in [true, false]) {
    testWidgets('Signal path opens by keyboard (compact: $compact)', (
      tester,
    ) async {
      await tester.pumpWidget(
        SelectorTestApp(
          child: SignalPathTrigger(
            compact: compact,
            track: const Track(
              id: '1',
              source: 'local',
              title: 'Track',
              artist: 'Artist',
              album: 'Album',
              ext: '.flac',
              durationSec: 60,
              mime: 'audio/flac',
            ),
            zone: null,
          ),
        ),
      );
      expect(find.bySemanticsLabel(RegExp('Signal path')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Signal Path'), findsOneWidget);
    });
  }
}
