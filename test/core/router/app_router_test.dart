import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/app.dart';
import 'package:tacet_mobile/core/discovery/server_discovery.dart';
import 'package:tacet_mobile/core/router/app_router.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/features/shell/mobile_bottom_nav.dart';

class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

void main() {
  group('decodeAlbumKey', () {
    test('decodes percent-encoded canonical album IDs', () {
      expect(
        decodeAlbumKey('local%3A2b3793f99ccc8e05'),
        'local:2b3793f99ccc8e05',
      );
      expect(decodeAlbumKey('qobuz%3A0060254728859'), 'qobuz:0060254728859');
    });

    test('handles malformed percent-encoding without throwing', () {
      expect(decodeAlbumKey('local-100%ZZ'), 'local:100%ZZ');
      expect(decodeAlbumKey('%E0%A4%A'), '%E0%A4%A');
    });

    test('decodes canonical web dash-form album keys', () {
      expect(
        decodeAlbumKey('local-2b3793f99ccc8e05'),
        'local:2b3793f99ccc8e05',
      );
      expect(decodeAlbumKey('qobuz-0060254728859'), 'qobuz:0060254728859');
      expect(
        decodeAlbumKey('local-with-extra-dashes'),
        'local:with-extra-dashes',
      );
    });

    test('leaves unknown prefixes and bare IDs untouched', () {
      expect(decodeAlbumKey('custom-album-id'), 'custom-album-id');
      expect(decodeAlbumKey('local-'), 'local-');
      expect(decodeAlbumKey('local:already:colon'), 'local:already:colon');
    });
  });

  group('route path builders', () {
    test('albumDetailPath encodes album ID and optional from param', () {
      expect(albumDetailPath('local:abc'), '/albums/local%3Aabc');
      expect(
        albumDetailPath('local:abc', from: 'Home'),
        '/albums/local%3Aabc?from=Home',
      );
    });

    test('artistDetailPath encodes artist name, qobuzId, and from param', () {
      expect(artistDetailPath('Miles Davis'), '/artists/Miles%20Davis');
      expect(
        artistDetailPath('2Pac', qobuzId: 42, from: 'Search'),
        '/artists/2Pac?qobuzId=42&from=Search',
      );
    });
  });

  GoRouter routerOf(ProviderContainer c) => c.read(appRouterProvider);

  /// The server picker animates forever (discovery spinner), so settle by
  /// pumping past the route transition instead of waiting for quiet.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    required bool configured,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      if (configured) kServerUrlPrefKey: 'http://192.168.1.10:4320',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tacetClientProvider.overrideWithValue(null),
        tacetSessionProvider.overrideWith(_IdleSession.new),
        serverDiscoveryRunnerProvider.overrideWithValue(
          ({onServerFound, cancelToken}) async => const DiscoverySummary(
            servers: [],
            mdnsStatus: DiscoverySourceStatus.ok,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const TacetApp()),
    );
    await settle(tester);
    return container;
  }

  testWidgets(
    'an unconfigured app sends every deep link to the server picker',
    (tester) async {
      final container = await pumpApp(tester, configured: false);

      routerOf(container).go(albumDetailPath('abc'));
      await settle(tester);

      expect(
        routerOf(container).routeInformationProvider.value.uri.path,
        '/connect',
      );
      expect(find.text('Connect to Tacet'), findsOneWidget);
      expect(find.byType(MobileBottomNav), findsNothing);
    },
  );

  testWidgets('a configured app leaves /connect for home', (tester) async {
    final container = await pumpApp(tester, configured: true);

    routerOf(container).go('/connect');
    await settle(tester);

    expect(routerOf(container).routeInformationProvider.value.uri.path, '/');
    expect(find.byType(MobileBottomNav), findsOneWidget);
    expect(find.text('Connect to Tacet'), findsNothing);
  });

  testWidgets('a configured app keeps deep links', (tester) async {
    final container = await pumpApp(tester, configured: true);

    routerOf(container).go(albumDetailPath('Radiohead/OK Computer'));
    await settle(tester);

    final path = routerOf(container).routeInformationProvider.value.uri.path;
    expect(path, startsWith('/albums/'));
    expect(Uri.decodeComponent(path), '/albums/Radiohead/OK Computer');
  });

  testWidgets(
    'a configured app redirects to /connect once the server is forgotten',
    (tester) async {
      final container = await pumpApp(tester, configured: true);
      routerOf(container).go('/playlists');
      await settle(tester);
      expect(find.byType(MobileBottomNav), findsOneWidget);

      // The connection provider drives the router's refresh listener.
      await container.read(sharedPreferencesProvider).remove(kServerUrlPrefKey);
      container.invalidate(serverConnectionProvider);
      await settle(tester);

      expect(
        routerOf(container).routeInformationProvider.value.uri.path,
        '/connect',
      );
      expect(find.text('Connect to Tacet'), findsOneWidget);
    },
  );
}
