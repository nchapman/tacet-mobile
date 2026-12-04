import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('production components do not import or re-export Material', () {
    // The app host and its ThemeData retain Material routing infrastructure.
    const infrastructure = {'lib/app.dart', 'lib/core/theme/tacet_theme.dart'};
    final directive = RegExp(
      r'^\s*(?:import|export)\s+[^;]+;',
      multiLine: true,
    );
    final materialUri = RegExp(
      r'''['"]package:(?:material_ui/|flutter/(?:material\.dart['"]|src/material/))''',
    );
    final violations = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files) {
      final path = file.path.replaceAll(Platform.pathSeparator, '/');
      if (!path.endsWith('.dart') || infrastructure.contains(path)) continue;
      for (final match in directive.allMatches(file.readAsStringSync())) {
        final statement = match.group(0)!.trim();
        // Remix has no pull-to-refresh control. Allow exactly the adaptive
        // indicator's import, not other Material widgets or a re-export.
        if (path == 'lib/shared/ui/tacet_refresh.dart' &&
            statement ==
                "import 'package:material_ui/material_ui.dart' show RefreshIndicator;") {
          continue;
        }
        if (materialUri.hasMatch(statement)) {
          violations.add('$path: $statement');
        }
      }
    }
    expect(
      violations..sort(),
      isEmpty,
      reason: 'Use Tacet or Flutter widgets instead.',
    );
  });
}
