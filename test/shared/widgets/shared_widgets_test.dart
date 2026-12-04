import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/widgets/filter_pills.dart';
import 'package:tacet_mobile/shared/widgets/track_overflow_menu.dart';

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

void main() {
  testWidgets('SourceSegmentedPill switches selected option', (tester) async {
    String selected = 'all';
    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SourceSegmentedPill(
                value: selected,
                onChanged: (v) => setState(() => selected = v),
              ),
            ),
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
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => FilterDropdownPill<String>(
                label: sort == 'recent' ? 'Recently Added' : 'Title',
                value: sort,
                items: const [('recent', 'Recently Added'), ('title', 'Title')],
                onSelected: (v) => setState(() => sort = v),
              ),
            ),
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

  testWidgets('TrackOverflowMenu invokes play, queue, album, artist, and add', (
    tester,
  ) async {
    final notifier = _RecordingSessionNotifier();
    var played = false;
    var openedAlbum = false;
    var openedArtist = false;
    var addedToLib = false;

    const track = Track(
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetSessionProvider.overrideWith(() => notifier)],
        child: TacetMixScope(
          child: MaterialApp(
            home: Scaffold(
              body: TrackOverflowMenu(
                track: track,
                onPlay: () => played = true,
                onAddToLibrary: () => addedToLib = true,
                onOpenAlbum: () => openedAlbum = true,
                onOpenArtist: () => openedArtist = true,
              ),
            ),
          ),
        ),
      ),
    );

    // Play now
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play now'));
    await tester.pumpAndSettle();
    expect(played, isTrue);

    // Play Next
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play Next'));
    await tester.pumpAndSettle();
    expect(notifier.added.length, 1);
    expect(notifier.added.last.$2, QueuePosition.next);

    // Append to Queue
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Append to Queue'));
    await tester.pumpAndSettle();
    expect(notifier.added.length, 2);
    expect(notifier.added.last.$2, QueuePosition.end);

    // Go to Album, Go to Artist, Add to Library
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to Album'));
    await tester.pumpAndSettle();
    expect(openedAlbum, isTrue);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to Artist'));
    await tester.pumpAndSettle();
    expect(openedArtist, isTrue);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Track to Library'));
    await tester.pumpAndSettle();
    expect(addedToLib, isTrue);
  });
}
