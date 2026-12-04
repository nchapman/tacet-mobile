import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/debug_mode.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/library/artist_detail_screen.dart';
import 'package:tacet_mobile/shared/ui/ui.dart' show TacetPage;
import 'package:tacet_mobile/shared/widgets/ambient_backdrop.dart';

import 'test_routes.dart';

class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

/// Model not loaded → web's default similar mode is "smart".
class _ModelOffSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(
    connected: true,
    recommendStatus: RecommendStatus(
      enabled: true,
      variant: RecommendBundleVariant.mini,
      approxSizeMb: 527,
      bundleReady: true,
      loaded: false,
      loading: false,
      downloading: false,
      hasVibe: false,
      hasAcarec: false,
    ),
  );
}

class _DebugOn extends DebugModeNotifier {
  @override
  bool build() => true;
}

class _DebugOff extends DebugModeNotifier {
  @override
  bool build() => false;
}

/// Regression: a local-only artist (library albums present, no Qobuz detail,
/// no similar artists from any source) used to hit an unconditional `qobuz!`
/// while resolving the Suggested Artists list and crash the whole page.
void main() {
  testWidgets(
    'ArtistDetailScreen renders a local-only artist without Qobuz detail',
    (tester) async {
      final mock = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/v1/library/albums') {
          return http.Response(
            jsonEncode({
              'albums': [
                {
                  'id': 'local:album-1',
                  'source': 'local',
                  'title': 'Local Only Album',
                  'artist': 'Local Artist',
                  'trackCount': 3,
                },
              ],
              'total': 1,
            }),
            200,
          );
        }
        // No Qobuz detail and no unified similar artists for this artist.
        return http.Response('{}', 500);
      });
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      addTearDown(client.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(client),
            tacetSessionProvider.overrideWith(_IdleSession.new),
            debugModeProvider.overrideWith(_DebugOff.new),
          ],
          child: TacetMixScope(
            child: WidgetsApp(
              color: TacetColors.background,
              pageRouteBuilder: featureTestRoute,
              home: const TacetPage(
                body: ArtistDetailScreen(artistName: 'Local Artist'),
              ),
            ),
          ),
        ),
      );

      // Let the provider's Future.wait settle across SWR/cache microtasks.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(tester.takeException(), isNull);
      expect(find.text('Local Artist'), findsWidgets);
      expect(find.text('Suggested Artists'), findsNothing);
    },
  );

  testWidgets(
    'Suggested Artists query the default mode and show the advertised modes',
    (tester) async {
      final similarRequests = <String>[];
      final mock = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/v1/library/albums') {
          return http.Response(
            jsonEncode({
              'albums': [
                {
                  'id': 'local:album-1',
                  'source': 'local',
                  'title': 'Local Only Album',
                  'artist': 'Local Artist',
                  'trackCount': 3,
                },
              ],
              'total': 1,
            }),
            200,
          );
        }
        if (path == '/api/v1/artists/similar') {
          similarRequests.add(req.url.query);
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'name': 'Peer One',
                  'inLibrary': true,
                  'albumCount': 2,
                  'trackCount': 5,
                  'score': 0.9,
                  'sources': ['local'],
                },
              ],
              'availableModes': ['smart', 'qobuz'],
            }),
            200,
          );
        }
        // No Qobuz detail.
        return http.Response('{}', 500);
      });
      final client = TacetClient(
        baseUrl: 'http://127.0.0.1:4320',
        httpClient: mock,
      );
      addTearDown(client.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tacetClientProvider.overrideWithValue(client),
            tacetSessionProvider.overrideWith(_ModelOffSession.new),
            debugModeProvider.overrideWith(_DebugOn.new),
          ],
          child: TacetMixScope(
            child: WidgetsApp(
              color: TacetColors.background,
              pageRouteBuilder: featureTestRoute,
              home: const TacetPage(
                body: ArtistDetailScreen(artistName: 'Local Artist'),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(tester.takeException(), isNull);
      expect(find.text('Suggested Artists'), findsOneWidget);
      expect(find.text('Peer One'), findsWidgets);
      // Web's useDefaultSimilarMode: "smart" while the model is not loaded.
      expect(similarRequests, hasLength(1));
      expect(similarRequests.single, contains('mode=smart'));
      // Developer mode shows exactly the server-advertised modes.
      expect(find.text('Smart'), findsOneWidget);
      expect(find.text('Qobuz'), findsOneWidget);
      expect(find.text('Personalized'), findsNothing);
    },
  );

  testWidgets('shares its hero palette with the shell backdrop while mounted', (
    tester,
  ) async {
    const artwork = 'http://127.0.0.1:4320/art/local-1.jpg';
    final mock = MockClient((req) async {
      if (req.url.path == '/api/v1/library/albums') {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'local:album-1',
                'source': 'local',
                'title': 'Local Only Album',
                'artist': 'Local Artist',
                'trackCount': 3,
                'artworkUrl': artwork,
              },
            ],
            'total': 1,
          }),
          200,
        );
      }
      return http.Response('{}', 500);
    });
    final client = TacetClient(
      baseUrl: 'http://127.0.0.1:4320',
      httpClient: mock,
    );
    addTearDown(client.close);
    final container = ProviderContainer(
      overrides: [
        tacetClientProvider.overrideWithValue(client),
        tacetSessionProvider.overrideWith(_IdleSession.new),
        debugModeProvider.overrideWith(_DebugOff.new),
      ],
    );

    // Stands in for the shell's branch TickerMode, which go_router disables
    // for inactive branches while keeping their pages mounted.
    final branchVisible = ValueNotifier(true);
    addTearDown(branchVisible.dispose);
    Widget app({required Widget home}) => UncontrolledProviderScope(
      container: container,
      child: TacetMixScope(
        child: WidgetsApp(
          color: TacetColors.background,
          pageRouteBuilder: featureTestRoute,
          home: TacetPage(
            body: ValueListenableBuilder<bool>(
              valueListenable: branchVisible,
              builder: (_, visible, child) =>
                  TickerMode(enabled: visible, child: child!),
              child: home,
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      app(home: const ArtistDetailScreen(artistName: 'Local Artist')),
    );
    // Wait for the library albums: the hero title renders from the route
    // parameter before the detail data lands.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Local Only Album').evaluate().isNotEmpty) break;
    }
    expect(find.text('Local Only Album'), findsOneWidget);
    expect(container.read(ambientArtworkOverrideProvider), artwork);

    // A hidden navigation branch keeps the page mounted but must let the
    // visible section's palette through (web clears on leaving the route).
    branchVisible.value = false;
    await tester.pump();
    expect(container.read(ambientArtworkOverrideProvider), isNull);
    branchVisible.value = true;
    await tester.pump();
    expect(container.read(ambientArtworkOverrideProvider), artwork);

    // Popping the screen releases the claim.
    await tester.pumpWidget(app(home: const SizedBox()));
    await tester.pump();
    expect(container.read(ambientArtworkOverrideProvider), isNull);
    // Let the page backdrop's palette-extraction timeout elapse, and dispose
    // here rather than in tearDown so provider timers are cancelled before the
    // framework's pending-timer check.
    await tester.pump(const Duration(seconds: 11));
    container.dispose();
  });
}
