import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Writes every `binding.takeScreenshot(name)` to `build/screenshots/<name>.png`.
Future<void> main() => integrationDriver(
  onScreenshot:
      (
        String name,
        List<int> screenshotBytes, [
        Map<String, Object?>? args,
      ]) async {
        final file = File('build/screenshots/$name.png')
          ..createSync(recursive: true);
        await file.writeAsBytes(screenshotBytes, flush: true);
        return true;
      },
);
