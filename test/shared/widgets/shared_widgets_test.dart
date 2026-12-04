import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/shared/widgets/filter_pills.dart';
import 'package:tacet_mobile/shared/widgets/track_overflow_menu.dart';

import '../ui/selector_test_app.dart';

class _RecordingSessionNotifier extends TacetSessionNotifier {
  final List<(QueueSource, QueuePosition)> added = [];

  @override
  TacetSessionState build() => const TacetSessionState(connected: true);

  @override
  Future<bool> addSource(
    QueueSource source, {
    QueuePosition position = QueuePosition.end,
    bool autoplay = false,
  }) async {
    added.add((source, position));
    return true;
  }
}

const _track = Track(
  id: 't-1',
  source: 'qobuz',
  title: 'Blue in Green',
  artist: 'Miles Davis',
  album: 'Kind of Blue',
  albumId: 'a-1',
  mime: 'audio/flac',
  ext: 'flac',
  durationSec: 327,
  provider: 'qobuz',
);

void main() {
  testWidgets('SourceSegmentedPill switches selected option', (tester) async {
    String selected = 'all';
    await tester.pumpWidget(
      SelectorTestApp(
        child: StatefulBuilder(
          builder: (context, setState) => SourceSegmentedPill(
            value: selected,
            onChanged: (v) => setState(() => selected = v),
          ),
        ),
      ),
    );

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Local'), findsOneWidget);
    expect(find.text('Qobuz'), findsOneWidget);

    await tester.tap(find.text('Qobuz'));
    await tester.pump();
    expect(selected, 'remote');
  });

  testWidgets('FilterDropdownPill opens menu and selects item', (tester) async {
    String sort = 'recent';
    await tester.pumpWidget(
      SelectorTestApp(
        child: StatefulBuilder(
          builder: (context, setState) => FilterDropdownPill<String>(
            label: sort == 'recent' ? 'Recently Added' : 'Title',
            value: sort,
            items: const [('recent', 'Recently Added'), ('title', 'Title')],
            onSelected: (v) => setState(() => sort = v),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Recently Added'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(sort, 'title');
  });

  testWidgets(
    'nullable genre is checked and selectable; dismissal does not select',
    (tester) async {
      String? genre;
      final changes = <String?>[];
      await tester.pumpWidget(
        SelectorTestApp(
          child: StatefulBuilder(
            builder: (context, setState) => FilterDropdownPill<String?>(
              label: genre ?? 'All genres',
              value: genre,
              items: const [(null, 'All genres'), ('Jazz', 'Jazz (7)')],
              onSelected: (next) {
                changes.add(next);
                setState(() => genre = next);
              },
            ),
          ),
        ),
      );

      Future<void> open(String label) async {
        final trigger = find.bySemanticsLabel(label);
        expect(
          tester.getSemantics(trigger),
          isSemantics(
            isButton: true,
            hasTapAction: true,
            isExpanded: false,
            value: label,
          ),
        );
        await tester.tap(trigger);
        await tester.pumpAndSettle();
      }

      await open('All genres');
      final checked = find.byKey(const ValueKey('fortal-select-indicator'));
      expect(checked, findsOneWidget);
      expect(
        tester.getSemantics(find.text('All genres').last),
        isSemantics(isSelected: true),
      );
      await tester.tapAt(const Offset(790, 590));
      await tester.pumpAndSettle();
      expect(find.text('Jazz (7)'), findsNothing);
      expect(changes, isEmpty);

      await open('All genres');
      await tester.tap(find.text('Jazz (7)'));
      await tester.pumpAndSettle();
      expect(changes, ['Jazz']);
      expect(find.text('Jazz (7)'), findsNothing);
      await open('Jazz');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('All genres'), findsNothing);
      expect(changes, ['Jazz']);

      await open('Jazz');
      await tester.tap(find.text('All genres'));
      await tester.pumpAndSettle();
      expect(changes, ['Jazz', null]);
      expect(find.text('All genres'), findsOneWidget);
    },
  );

  testWidgets('TrackOverflowMenu invokes play, queue, album, artist, and add', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier();
    var played = false;
    var openedAlbum = false;
    var openedArtist = false;
    var addedToLib = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(() => notifier)],
        child: SelectorTestApp(
          child: TrackOverflowMenu(
            track: _track,
            onPlay: () => played = true,
            onAddToLibrary: () => addedToLib = true,
            onOpenAlbum: () => openedAlbum = true,
            onOpenArtist: () => openedArtist = true,
          ),
        ),
      ),
    );

    final trigger = find.bySemanticsLabel('More actions for Blue in Green');

    Future<void> choose(String action) async {
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('Play now');
    expect(played, isTrue);
    await choose('Play Next');
    expect(notifier.added.length, 1);
    expect(notifier.added.last.$2, QueuePosition.next);
    await choose('Append to Queue');
    expect(notifier.added.length, 2);
    expect(notifier.added.last.$2, QueuePosition.end);
    await choose('Go to Album');
    expect(openedAlbum, isTrue);
    await choose('Go to Artist');
    expect(openedArtist, isTrue);
    await choose('Add Track to Library');
    expect(addedToLib, isTrue);
  });

  testWidgets('track actions fade in at full size and dismiss without acting', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier();
    var plays = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(() => notifier)],
        child: SelectorTestApp(
          child: Center(
            child: TrackOverflowMenu(track: _track, onPlay: () => plays++),
          ),
        ),
      ),
    );
    final trigger = find.bySemanticsLabel('More actions for Blue in Green');
    expect(
      tester.getSemantics(trigger),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tester.tap(trigger);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    final first = find.text('Play now');
    final last = find.text('Add to Playlist');
    final fades = tester.widgetList<FadeTransition>(
      find.ancestor(of: last, matching: find.byType(FadeTransition)),
    );
    expect(
      fades.map((fade) => fade.opacity.value),
      contains(allOf(greaterThan(0), lessThan(1))),
    );
    // The bottom action is already inside the panel, not gradually revealed.
    expect(last.hitTestable(), findsOneWidget);
    final openingBounds = (tester.getRect(first), tester.getRect(last));
    await tester.pumpAndSettle();
    expect((tester.getRect(first), tester.getRect(last)), openingBounds);
    expect(find.text('Go to Album'), findsNothing);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    expect(plays, 0);
    expect(notifier.added, isEmpty);
    expect(trigger, findsOneWidget);
  });
}
