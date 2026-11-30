import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/settings/settings_activity_strip.dart';
import 'package:tacet_mobile/features/settings/settings_screen.dart';
import 'package:tacet_mobile/features/settings/widgets/devices_and_server_sections.dart';
import 'package:tacet_mobile/features/settings/widgets/settings_primitives.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

class _IdleSessionNotifier extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

void main() {
  testWidgets('SettingsToggleRow toggles when tapping either row or switch', (
    tester,
  ) async {
    var enabled = false;

    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SettingsToggleRow(
                title: 'Group album versions',
                subtitle: 'Combine local and Qobuz editions',
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Group album versions'));
    await tester.pump();
    expect(enabled, isTrue);

    await tester.tap(find.byType(TacetSwitch));
    await tester.pump();
    expect(enabled, isFalse);
  });

  testWidgets('ConnectRendererDialog disables Connect until URL is entered', (
    tester,
  ) async {
    String? result;

    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TacetButton.primary(
                label: 'Open',
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => const ConnectRendererDialog(),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Tapping Connect while empty does not dismiss dialog.
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectRendererDialog), findsOneWidget);

    await tester.enterText(
      find.byType(EditableText),
      '  http://192.168.1.50:49152/desc.xml  ',
    );
    await tester.pump();

    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(result, 'http://192.168.1.50:49152/desc.xml');
  });

  testWidgets(
    'QobuzSettingsSection uses OAuth Connect Qobuz without email login and DeveloperModeSection toggles persisted flag',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        kServerUrlPrefKey: 'http://192.168.68.100:4320',
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tacetSessionProvider.overrideWith(_IdleSessionNotifier.new),
          ],
          child: TacetMixScope(
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(body: SettingsScreen()),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Connect Qobuz'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Connect Qobuz'), findsOneWidget);
      expect(find.text('Sign in with Email'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Developer mode'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Developer mode'), findsOneWidget);
      expect(prefs.getBool('tacet.debugMode'), isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(DeveloperModeSection),
          matching: find.byType(TacetSwitch),
        ),
      );
      await tester.pump();
      expect(prefs.getBool('tacet.debugMode'), isTrue);
    },
  );

  testWidgets('SettingsActivityStrip hides when empty and renders stages', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SettingsActivityStrip(stages: []),
                SettingsActivityStrip(
                  stages: [
                    ActivityStage(id: 'scan', label: 'Scanning files', pct: 42),
                    ActivityStage(id: 'enrich', label: 'Enriching metadata'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Scanning files'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('Enriching metadata'), findsOneWidget);
  });

  testWidgets('SettingsScreen places Tacet Server card above Library', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      kServerUrlPrefKey: 'http://192.168.68.100:4320',
      kTailscaleUrlPrefKey: 'http://music-nas.tail123.ts.net:4320',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetSessionProvider.overrideWith(_IdleSessionNotifier.new),
        ],
        child: TacetMixScope(
          child: MaterialApp(
            theme: TacetTheme.dark(),
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Tacet Server'), findsOneWidget);
    expect(find.text('Change Server'), findsOneWidget);
    expect(find.text('http://192.168.68.100:4320'), findsOneWidget);
    expect(find.text('http://music-nas.tail123.ts.net:4320'), findsOneWidget);

    final serverTop = tester.getTopLeft(find.text('Tacet Server')).dy;
    final libraryTop = tester.getTopLeft(find.text('Library')).dy;
    expect(serverTop, lessThan(libraryTop));
  });
}
