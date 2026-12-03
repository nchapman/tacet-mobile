import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/debug_mode.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/library/artist_detail_screen.dart';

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
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(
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
            child: MaterialApp(
              theme: TacetTheme.dark(),
              home: const Scaffold(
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
}
