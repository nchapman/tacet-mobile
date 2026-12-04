import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/settings/settings_activity_strip.dart';
import 'package:tacet_mobile/features/settings/settings_screen.dart';
import 'package:tacet_mobile/features/settings/widgets/devices_and_server_sections.dart';
import 'package:tacet_mobile/features/settings/widgets/settings_primitives.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

import 'connection_settings_test_app.dart';

class _IdleSessionNotifier extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

class _FailingSyncNotifier extends _IdleSessionNotifier {
  @override
  Future<void> syncLibrary({String provider = 'all'}) async {
    throw StateError('Server unavailable');
  }
}

void main() {
  testWidgets('SettingsToggleRow is one row-wide accessible toggle', (
    tester,
  ) async {
    const title = 'Group album versions';
    const subtitle = 'Combine local and Qobuz editions';
    final changes = <bool>[];
    await tester.pumpWidget(
      ConnectionSettingsTestApp(
        home: TacetPage(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => SettingsToggleRow(
                title: title,
                subtitle: subtitle,
                value: changes.lastOrNull ?? false,
                onChanged: (v) => setState(() => changes.add(v)),
              ),
            ),
          ),
        ),
      ),
    );

    final row = find.byType(SettingsToggleRow);
    final control = find.semantics.byAction(SemanticsAction.tap);
    expect(control, findsOne);
    final node = control.evaluate().single;
    expect(node.label, '$title\n$subtitle');
    expect(node.rect.size, tester.getSize(row));
    expect(node.flagsCollection.isToggled, Tristate.isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focus = FocusManager.instance.primaryFocus!;
    expect(focus.enclosingScope!.traversalDescendants, [focus]);
    expect(node.flagsCollection.isFocused, Tristate.isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(node.flagsCollection.isToggled, Tristate.isTrue);
    tester.semantics.tap(control);
    await tester.pump();
    await tester.tap(find.text(title));
    await tester.pump();
    final indicator = tester.getRect(find.byType(TacetSwitch));
    await tester.tapAt(indicator.centerLeft - const Offset(7, 0));
    await tester.pump();
    await tester.tapAt(indicator.center);
    await tester.pump();
    expect(changes, [true, false, true, false, true]);
  });

  testWidgets('ConnectRendererDialog disables Connect until URL is entered', (
    tester,
  ) async {
    String? result;

    await tester.pumpWidget(
      ConnectionSettingsTestApp(
        home: TacetPage(
          body: Builder(
            builder: (context) => TacetButton.primary(
              label: 'Open',
              onPressed: () async {
                result = await showTacetDialog<String>(
                  context: context,
                  builder: (_) => const ConnectRendererDialog(),
                );
              },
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
          child: const ConnectionSettingsTestApp(
            home: TacetPage(body: SettingsScreen()),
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
      const ConnectionSettingsTestApp(
        home: TacetPage(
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
    );
    await tester.pump();

    expect(find.text('Scanning files'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(
      tester.widget<TacetProgress>(find.byType(TacetProgress)).value,
      0.42,
    );
    expect(find.byType(TacetSpinner), findsOneWidget);
    expect(find.text('Enriching metadata'), findsOneWidget);
  });

  testWidgets('failed library sync appears in the shell toaster', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetSessionProvider.overrideWith(_FailingSyncNotifier.new),
        ],
        child: const ConnectionSettingsTestApp(
          home: TacetPage(
            body: Stack(children: [SettingsScreen(), TacetToaster()]),
          ),
        ),
      ),
    );
    final sync = find.text('Sync All Sources');
    await tester.ensureVisible(sync);
    await tester.tap(sync);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.textContaining('Server unavailable').hitTestable(),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('Server unavailable'), findsNothing);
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
        child: const ConnectionSettingsTestApp(
          home: TacetPage(body: SettingsScreen()),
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
