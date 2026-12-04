import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/settings/widgets/library_settings_section.dart';

import 'connection_settings_test_app.dart';

class _RecordingSession extends TacetSessionNotifier {
  final intervals = <int?>[];

  @override
  TacetSessionState build() => TacetSessionState(
    connected: true,
    libraryStatus: LibraryStatus.fromJson({'configured': true}),
  );

  @override
  Future<void> patchSettings({
    StreamMode? streamMode,
    String? qobuzMaxQuality,
    bool? libraryWatchEnabled,
    int? libraryScanIntervalMin,
  }) async {
    intervals.add(libraryScanIntervalMin);
  }
}

void main() {
  testWidgets('scheduled rescan choices send minutes, including zero for Off', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final session = _RecordingSession();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetSessionProvider.overrideWith(() => session),
        ],
        child: ConnectionSettingsTestApp(
          home: SingleChildScrollView(
            child: LibrarySettingsSection(
              syncing: false,
              runAction: (action, {successMessage}) => action(),
            ),
          ),
        ),
      ),
    );
    for (final label in ['6h', 'Off']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(session.intervals, [360, 0]);
  });
}
