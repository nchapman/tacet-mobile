import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/tacet_dialog.dart';
import 'package:tacet_mobile/shared/ui/tacet_sheet.dart';

Future<BuildContext> host(WidgetTester tester) async {
  late BuildContext caller;
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xff000000),
      onGenerateRoute: (_) => PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => TacetMixScope(
          child: Builder(
            builder: (context) {
              caller = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    ),
  );
  return caller;
}

void main() {
  testWidgets('dialog avoids IME and returns a typed result', (tester) async {
    final caller = await host(tester);
    final result = showTacetDialog<String>(
      context: caller,
      builder: (ctx) => TacetDialog(
        title: 'Name',
        content: const SizedBox(height: 800),
        actions: [
          GestureDetector(
            onTap: () => Navigator.pop(ctx, 'saved'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    tester.view.viewInsets = FakeViewPadding(
      bottom: 200 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Save')).dy, lessThan(400));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await result, 'saved');
  });

  testWidgets('regular sheets stay centered and bounded on wide screens', (
    tester,
  ) async {
    final caller = await host(tester);
    final result = showTacetSheet<void>(
      context: caller,
      builder: (_) => const SizedBox(key: Key('regular'), height: 120),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const Key('regular'))),
      const Rect.fromLTRB(80, 480, 720, 600),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await result;
  });

  testWidgets('sheet honors outside tap, Back and drag opt-out', (
    tester,
  ) async {
    final caller = await host(tester);
    Future<int?> open() => showTacetSheet<int>(
      context: caller,
      enableDrag: false,
      builder: (ctx) => GestureDetector(
        onTap: () => Navigator.pop(ctx, 42),
        child: const SizedBox(height: 120, child: Center(child: Text('Sheet'))),
      ),
    );
    var result = open();
    await tester.pumpAndSettle();
    await tester.drag(find.text('Sheet'), const Offset(0, 150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sheet'));
    await tester.pumpAndSettle();
    expect(await result, 42);
    result = open();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsNothing);
    expect(await result, isNull);
    result = open();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });

  testWidgets('full height sheet dismisses on a downward drag', (tester) async {
    final caller = await host(tester);
    final result = showTacetSheet<void>(
      context: caller,
      isScrollControlled: true,
      maxWidth: double.infinity,
      builder: (_) => const SizedBox.expand(key: Key('player')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('player'))),
      const Size(800, 600),
    );
    await tester.dragFrom(const Offset(100, 50), const Offset(0, 380));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player')), findsNothing);
    await result;
  });
  testWidgets(
    'sheet with a scrollable player body scrolls before dismissing at its leading edge',
    (tester) async {
      final caller = await host(tester);
      final controller = ScrollController(initialScrollOffset: 400);
      addTearDown(controller.dispose);
      final result = showTacetSheet<void>(
        context: caller,
        isScrollControlled: true,
        builder: (_) => SingleChildScrollView(
          key: const Key('scroll'),
          controller: controller,
          physics: const ClampingScrollPhysics(),
          child: const SizedBox(height: 1200),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(100, 80), const Offset(0, 180));
      await tester.pumpAndSettle();
      expect(controller.offset, lessThan(400));
      controller.jumpTo(0);
      await tester.dragFrom(const Offset(100, 80), const Offset(0, 360));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('scroll')), findsNothing);
      await result;
    },
  );

  testWidgets('nested draggable sheet resizes then dismisses at minimum', (
    tester,
  ) async {
    final caller = await host(tester);
    final result = showTacetSheet<void>(
      context: caller,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        builder: (_, controller) => ListView.builder(
          key: const Key('reader'),
          controller: controller,
          itemExtent: 50,
          itemCount: 50,
          itemBuilder: (_, i) => Text('$i'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final reader = find.byKey(const Key('reader'));
    final original = tester.getSize(reader).height;
    await tester.drag(reader, const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(tester.getSize(reader).height, greaterThan(original));
    await tester.dragFrom(
      tester.getTopLeft(reader) + const Offset(20, 20),
      const Offset(0, 365),
    );
    await tester.pumpAndSettle();
    expect(reader, findsNothing);
    await result;
  });

  testWidgets('sheet uses safe area and consumes the IME inset once', (
    tester,
  ) async {
    final caller = await host(tester);
    final scale = tester.view.devicePixelRatio;
    tester.view.viewInsets = FakeViewPadding(bottom: 120 * scale);
    tester.view.padding = FakeViewPadding(top: 24 * scale);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetPadding);
    final result = showTacetSheet<void>(
      context: caller,
      useSafeArea: true,
      maxWidth: double.infinity,
      isScrollControlled: true,
      builder: (ctx) {
        expect(MediaQuery.viewInsetsOf(ctx).bottom, 0);
        return const SizedBox.expand(key: Key('body'));
      },
    );
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const Key('body'))),
      const Rect.fromLTRB(0, 24, 800, 480),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await result;
  });

  testWidgets('dialog respects PopScope on outside tap and Back', (
    tester,
  ) async {
    final caller = await host(tester);
    final result = showTacetDialog<void>(
      context: caller,
      builder: (ctx) => PopScope(
        canPop: false,
        child: TacetDialog(
          title: 'Saving',
          content: const SizedBox.shrink(),
          actions: [
            GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: const Text('Finish'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Saving'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    await result;
  });
  testWidgets(
    'dialog uses root navigator; sheets can use nearest or root navigator',
    (tester) async {
      final inner = GlobalKey<NavigatorState>();
      late BuildContext caller;
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff000000),
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => Navigator(
              key: inner,
              onGenerateRoute: (_) => PageRouteBuilder<void>(
                pageBuilder: (ctx, _, _) {
                  caller = ctx;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      final dialog = showTacetDialog<void>(
        context: caller,
        builder: (_) => const Center(child: Text('Dialog')),
      );
      await tester.pumpAndSettle();
      expect(inner.currentState!.canPop(), isFalse);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Dialog'), findsNothing);
      await dialog;
      for (final root in [false, true]) {
        final sheet = showTacetSheet<void>(
          context: caller,
          useRootNavigator: root,
          builder: (_) => const Text('Sheet'),
        );
        await tester.pumpAndSettle();
        expect(inner.currentState!.canPop(), !root);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Sheet'), findsNothing);
        await sheet;
      }
    },
  );
}
