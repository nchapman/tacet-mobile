import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';
import 'package:tacet_mobile/shared/widgets/album_card.dart';
import 'package:tacet_mobile/shared/widgets/ambient_backdrop.dart';

void main() {
  testWidgets('Tacet Mix/Remix UI kit renders and handles interactions', (
    tester,
  ) async {
    var tapped = false;
    var switched = false;
    var chipTapped = false;

    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  TacetCard.glass(
                    child: Column(
                      children: [
                        TacetButton.primary(
                          label: 'Play',
                          leadingIcon: LucideIcons.play,
                          pill: true,
                          onPressed: () => tapped = true,
                        ),
                        const TacetBadge.hiRes(),
                        const TacetSignalBadge(
                          provider: 'qobuz',
                          format: 'FLAC 24/96',
                        ),
                        TacetChip(
                          label: 'Jazz',
                          selected: true,
                          onTap: () => chipTapped = true,
                        ),
                        TacetSwitch(
                          value: switched,
                          onChanged: (v) => switched = v,
                        ),
                        TacetSlider(value: 0.4, onChanged: (_) {}),
                        const TacetProgress(value: 0.5),
                        const TacetDivider(),
                        const TacetListRow(child: Text('Track Row')),
                        const PlayingBars(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Play'), findsOneWidget);
    expect(find.text('HI-RES'), findsOneWidget);
    expect(find.text('Qobuz'), findsOneWidget);
    expect(find.text('FLAC 24/96'), findsOneWidget);
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('Track Row'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.tap(find.text('Jazz'));
    await tester.tap(find.byType(TacetSwitch));
    await tester.pump();

    expect(tapped, isTrue);
    expect(chipTapped, isTrue);
    expect(switched, isTrue);
  });

  test('truncateAtSentence truncates cleanly on sentence boundaries', () {
    const longText =
        'Miles Davis recorded Kind of Blue in spring 1959 at Columbia 30th Street Studio in New York. '
        'It remains one of the most influential jazz albums ever made, featuring Bill Evans, John Coltrane, Cannonball Adderley, Paul Chambers, and Jimmy Cobb. '
        'Every track was captured in nearly first-take modal improvisation.';
    final res = truncateAtSentence(longText, targetWords: 20);
    expect(res.truncated, isTrue);
    expect(res.preview, endsWith('New York.'));

    final shortRes = truncateAtSentence('Short album note.', targetWords: 35);
    expect(shortRes.truncated, isFalse);
    expect(shortRes.preview, 'Short album note.');
  });

  testWidgets(
    'EditorialNote, ExplicitBadge, SignalPathTrigger, and TacetToaster',
    (tester) async {
      const longBio =
          'First sentence introduces the artist and their seminal recordings across four decades of jazz innovation. '
          'Second sentence adds deep historical context about their collaborations, studio sessions, and enduring legacy around the world. '
          'Third sentence wraps up with discography highlights.\n© Qobuz Editorial';
      const track = Track(
        id: 't1',
        source: 'local',
        title: 'So What',
        artist: 'Miles Davis',
        album: 'Kind of Blue',
        durationSec: 562,
        mime: 'audio/flac',
        ext: '.flac',
        sampleRate: 96000,
        bitDepth: 24,
        channels: 2,
        explicit: true,
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TacetMixScope(
            child: MaterialApp(
              home: Scaffold(
                body: Stack(
                  children: [
                    Column(
                      children: const [
                        ExplicitBadge(),
                        EditorialNote(
                          text: longBio,
                          title: 'About Miles Davis',
                          targetWords: 15,
                        ),
                        SignalPathTrigger(track: track, zone: null),
                      ],
                    ),
                    const TacetToaster(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('E'), findsOneWidget);
      expect(find.text('Read more'), findsOneWidget);

      // Open EditorialNote reader sheet
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('About Miles Davis'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();

      // Open SignalPath sheet
      await tester.tap(find.byType(SignalPathTrigger));
      await tester.pumpAndSettle();
      expect(find.text('Signal Path'), findsOneWidget);
      expect(find.text('Lossless · Hi-Res'), findsOneWidget);
      Navigator.of(tester.element(find.text('Signal Path'))).pop();
      await tester.pumpAndSettle();

      // Show and dismiss a Radio toast
      container
          .read(tacetToastProvider.notifier)
          .show(
            'Radio Started — So What',
            detail: '30 tracks queued',
            tone: TacetToastTone.radio,
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Radio Started — So What'), findsOneWidget);
      expect(find.text('30 tracks queued'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      expect(find.text('Radio Started — So What'), findsNothing);
    },
  );

  testWidgets(
    'TacetToaster renders persistent zone error banner and invokes onDismissError',
    (tester) async {
      var dismissed = false;
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TacetMixScope(
            child: MaterialApp(
              home: Scaffold(
                body: Stack(
                  children: [
                    TacetToaster(
                      error: 'UPnP renderer unreachable',
                      onDismissError: () => dismissed = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('UPnP renderer unreachable'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      expect(dismissed, isTrue);
    },
  );

  testWidgets('SimilarModeSelect switches modes and hides when single option', (
    tester,
  ) async {
    var mode = SimilarMode.personalized;

    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SimilarModeSelect(
                value: mode,
                availableModes: const [
                  SimilarMode.personalized,
                  SimilarMode.smart,
                  SimilarMode.qobuz,
                ],
                onChanged: (next) => setState(() => mode = next),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Personalized'), findsOneWidget);
    expect(find.text('Smart'), findsOneWidget);
    expect(find.text('Qobuz'), findsOneWidget);
    expect(find.text('Sonic'), findsNothing);

    await tester.tap(find.text('Smart'));
    await tester.pump();
    expect(mode, SimilarMode.smart);

    await tester.tap(find.text('Qobuz'));
    await tester.pump();
    expect(mode, SimilarMode.qobuz);

    // Server advertising a single mode hides the widget.
    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: SimilarModeSelect(
              value: SimilarMode.smart,
              availableModes: const [SimilarMode.smart],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Smart'), findsNothing);
  });

  testWidgets('AlbumCard displays DSD, HI-RES, Library, and versions badges', (
    tester,
  ) async {
    const dsdAlbum = Album(
      id: 'local:dsd',
      source: 'local',
      title: 'Kind of Blue',
      artist: 'Miles Davis',
      trackCount: 5,
      maxSampleRate: 2822400,
      inLibrary: true,
      versionCount: 3,
    );
    const hiResAlbum = Album(
      id: 'local:hires',
      source: 'local',
      title: 'In Rainbows',
      artist: 'Radiohead',
      trackCount: 10,
      maxBitDepth: 24,
      maxSampleRate: 96000,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [tacetClientProvider.overrideWithValue(null)],
        child: TacetMixScope(
          child: MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  SizedBox(
                    width: 180,
                    child: AlbumCard(
                      album: dsdAlbum,
                      showInLibraryBadge: true,
                      onTap: () {},
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: AlbumCard(album: hiResAlbum, onTap: () {}),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('DSD'), findsOneWidget);
    expect(find.text('HI-RES'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('3 versions'), findsOneWidget);
  });

  test(
    'AmbientArtworkOverrideNotifier restores previous route artwork on pop',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(ambientArtworkOverrideProvider.notifier);
      final albumToken = Object();
      final artistToken = Object();

      expect(container.read(ambientArtworkOverrideProvider), isNull);

      notifier.setForToken(albumToken, '/media/art/album1');
      expect(
        container.read(ambientArtworkOverrideProvider),
        '/media/art/album1',
      );

      notifier.setForToken(artistToken, '/media/art/artist1');
      expect(
        container.read(ambientArtworkOverrideProvider),
        '/media/art/artist1',
      );

      // A loading or art-less route pushing null should not mask lower artwork.
      final loadingToken = Object();
      notifier.setForToken(loadingToken, null);
      expect(
        container.read(ambientArtworkOverrideProvider),
        '/media/art/artist1',
      );
      notifier.clearForToken(loadingToken);

      notifier.clearForToken(artistToken);
      expect(
        container.read(ambientArtworkOverrideProvider),
        '/media/art/album1',
      );

      notifier.clearForToken(albumToken);
      expect(container.read(ambientArtworkOverrideProvider), isNull);
    },
  );

  testWidgets('TacetDialog scrolls content and renders wrapped actions', (
    tester,
  ) async {
    var confirmed = false;
    await tester.pumpWidget(
      TacetMixScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: TacetDialog(
                title: 'Confirm Action',
                content: const Text('Dialog body content'),
                actions: [
                  TacetButton.ghost(
                    label: 'Cancel',
                    compact: true,
                    onPressed: () {},
                  ),
                  TacetButton.primary(
                    label: 'Confirm',
                    compact: true,
                    onPressed: () => confirmed = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Confirm Action'), findsOneWidget);
    expect(find.text('Dialog body content'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(confirmed, isTrue);
  });

  testWidgets(
    'TacetButton loading stays full opacity, TacetSlider enforces touch height, and TacetChip supports null onTap',
    (tester) async {
      await tester.pumpWidget(
        TacetMixScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TacetButton.primary(
                      label: 'Connecting…',
                      loading: true,
                      onPressed: null,
                    ),
                    TacetButton.ghost(
                      label:
                          'Very Long Album Title That Should Ellipsize Cleanly',
                      compact: true,
                      onPressed: () {},
                    ),
                    TacetSlider(value: 0.5, onChanged: (_) {}),
                    TacetSlider(value: 0.5, compact: true, onChanged: (_) {}),
                    const TacetChip(
                      label: 'Active Edition',
                      selected: true,
                      onTap: null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Loading primary button should not be wrapped in dimmed Opacity.
      expect(
        find.descendant(
          of: find.byType(TacetButton).first,
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );

      // Regular slider >= 40pt touch height; compact slider >= 28pt.
      final sliders = find.byType(TacetSlider);
      expect(tester.getSize(sliders.at(0)).height, greaterThanOrEqualTo(40));
      expect(tester.getSize(sliders.at(1)).height, greaterThanOrEqualTo(28));

      // Non-interactive selected chip renders without throwing on tap.
      await tester.tap(find.text('Active Edition'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  test('buildSignalPath handles AAC transcode, DSD->PCM, gapless, and Relay/Handoff', () {
    const dsdTrack = Track(
      id: 'local:dsd1',
      source: 'local',
      title: 'Blue in Green',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      durationSec: 327,
      mime: 'audio/dsd',
      ext: '.dsf',
      bitDepth: 1,
      sampleRate: 2822400,
      channels: 2,
    );
    const qobuzTrack = Track(
      id: 'qobuz:123',
      source: 'qobuz',
      provider: 'qobuz',
      title: 'So What',
      artist: 'Miles Davis',
      album: 'Kind of Blue',
      durationSec: 545,
      mime: 'audio/flac',
      ext: '.flac',
      bitDepth: 24,
      sampleRate: 96000,
      channels: 2,
    );

    const aacUpnpZone = ZoneSnapshot(
      zoneId: 'upnp-1',
      revision: 1,
      renderer: RendererInfo(
        id: 'upnp-1',
        name: 'Living Room',
        kind: 'upnp',
        host: '192.168.1.50',
        location: 'http://192.168.1.50:49152/desc.xml',
        hasVolume: true,
        supportsEvents: true,
        supportsSeek: true,
        supportsSetNext: true,
        sinkProtocols: ['http-get:*:audio/aac:*'],
      ),
      state: PlaybackState.playing,
      positionSec: 0,
      positionUpdatedAt: '2026-01-01T00:00:00Z',
      durationSec: 300,
      volume: 50,
      muted: false,
      shuffle: false,
      repeat: PlaybackRepeatMode.off,
      currentIndex: 0,
      eventsActive: true,
      gaplessArmed: true,
      activeQuality: 'opus_160',
      queue: [],
    );

    final aacPath = buildSignalPath(
      track: qobuzTrack,
      zone: aacUpnpZone,
      streamMode: StreamMode.direct,
    );
    expect(aacPath.statusLabel, 'Transcoded');
    expect(aacPath.stages[1].title, 'AAC Transcode');
    expect(aacPath.stages[1].detail, 'ffmpeg aac · ADTS');
    expect(aacPath.stages[2].title, 'UPnP / DLNA AVTransport');
    expect(aacPath.stages[2].detail, 'Gapless armed');
    expect(aacPath.stages[2].meta, 'Relay');

    final dsdWavZone = aacUpnpZone.copyWith(activeQuality: 'wav');
    final dsdPath = buildSignalPath(track: dsdTrack, zone: dsdWavZone);
    expect(dsdPath.statusLabel, 'Lossless · Hi-Res');
    expect(dsdPath.stages[1].title, 'DSD → PCM Decode');
    expect(dsdPath.stages[1].detail, '24-bit / 88.2 kHz PCM');

    final handoffZone = aacUpnpZone.copyWith(
      activeQuality: 'original',
      gaplessArmed: false,
    );
    final handoffPath = buildSignalPath(
      track: qobuzTrack,
      zone: handoffZone,
      streamMode: StreamMode.direct,
    );
    expect(handoffPath.stages[2].detail, 'Gapless ready');
    expect(handoffPath.stages[2].meta, 'Handoff');
  });
}
