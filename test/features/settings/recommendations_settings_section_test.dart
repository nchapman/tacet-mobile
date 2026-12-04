import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';
import 'package:tacet_mobile/features/settings/recommendations_settings_section.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

const _kLoaded = RecommendStatus(
  enabled: true,
  variant: RecommendBundleVariant.mini,
  approxSizeMb: 527,
  bundleReady: true,
  loaded: true,
  loading: false,
  downloading: false,
  hasVibe: true,
  hasAcarec: true,
  modelVersion: 'tacet-rec 0.8.4-mini',
  tasteProfile: TasteProfileSummary(
    itemCount: 321,
    clusters: [
      TasteClusterSummary(weight: 0.2, itemCount: 40, topGenres: ['Jazz']),
      TasteClusterSummary(
        weight: 0.5,
        itemCount: 180,
        topGenres: ['Soul', ' Funk', '', 'Soul'],
      ),
      TasteClusterSummary(weight: 0.3, itemCount: 101, topGenres: []),
    ],
  ),
);

class _SessionWithRecommend extends TacetSessionNotifier {
  _SessionWithRecommend(this.status);

  final RecommendStatus? status;
  RecommendConfigRequest? lastConfig;

  @override
  TacetSessionState build() =>
      TacetSessionState(connected: true, recommendStatus: status);

  @override
  Future<RecommendStatus?> updateRecommendConfig({
    bool? enabled,
    RecommendBundleVariant? variant,
  }) async {
    lastConfig = (enabled: enabled, variant: variant);
    final next = RecommendStatus(
      enabled: enabled ?? (status?.enabled ?? false),
      variant: variant ?? (status?.variant ?? RecommendBundleVariant.mini),
      approxSizeMb: status?.approxSizeMb ?? 527,
      bundleReady: status?.bundleReady ?? true,
      loaded: status?.loaded ?? false,
      loading: status?.loading ?? false,
      downloading: status?.downloading ?? false,
      hasVibe: status?.hasVibe ?? false,
      hasAcarec: status?.hasAcarec ?? false,
      lastError: status?.lastError,
    );
    if (ref.mounted) {
      state = state.copyWith(recommendStatus: next);
    }
    return next;
  }
}

typedef RecommendConfigRequest = ({
  bool? enabled,
  RecommendBundleVariant? variant,
});

Future<void> _pumpSection(
  WidgetTester tester, {
  required RecommendStatus? status,
  bool debugMode = false,
  _SessionWithRecommend? notifier,
  TacetClient? client,
}) async {
  SharedPreferences.setMockInitialValues({
    if (debugMode) 'tacet.debugMode': true,
  });
  final prefs = await SharedPreferences.getInstance();
  final session = notifier ?? _SessionWithRecommend(status);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tacetSessionProvider.overrideWith(() => session),
        if (client != null) tacetClientProvider.overrideWithValue(client),
      ],
      child: TacetMixScope(
        child: MaterialApp(
          theme: TacetTheme.dark(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: RecommendationsSettingsSection(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('formatRecommendSummarySubtitle', () {
    test('describes each model lifecycle state like web', () {
      expect(formatRecommendSummarySubtitle(null), 'Loading status…');
      expect(
        formatRecommendSummarySubtitle(
          const RecommendStatus(
            enabled: false,
            variant: RecommendBundleVariant.mini,
            approxSizeMb: 527,
            bundleReady: true,
            loaded: false,
            loading: false,
            downloading: false,
            hasVibe: false,
            hasAcarec: false,
          ),
        ),
        'Off',
      );
      expect(formatRecommendSummarySubtitle(_kLoaded), 'tacet-rec 0.8.4-mini');
      expect(
        formatRecommendSummarySubtitle(
          const RecommendStatus(
            enabled: true,
            variant: RecommendBundleVariant.lite,
            approxSizeMb: 1000,
            bundleReady: true,
            loaded: false,
            loading: false,
            downloading: false,
            hasVibe: false,
            hasAcarec: false,
          ),
        ),
        'Lite downloaded',
      );
      expect(
        formatRecommendSummarySubtitle(
          const RecommendStatus(
            enabled: true,
            variant: RecommendBundleVariant.full,
            approxSizeMb: 3200,
            bundleReady: false,
            loaded: false,
            loading: false,
            downloading: false,
            hasVibe: false,
            hasAcarec: false,
          ),
        ),
        'Full pending',
      );
    });

    test('includes percent and MB progress while downloading', () {
      final sub = formatRecommendSummarySubtitle(
        const RecommendStatus(
          enabled: true,
          variant: RecommendBundleVariant.lite,
          approxSizeMb: 1000,
          bundleReady: false,
          loaded: false,
          loading: false,
          downloading: true,
          hasVibe: false,
          hasAcarec: false,
          downloadProgress: RecommendDownloadProgress(
            currentFile: 'a.onnx',
            completedFiles: 0,
            totalFiles: 3,
            downloadedBytes: 524288000,
            totalBytes: 1048576000,
          ),
        ),
      );
      expect(sub, 'Downloading Lite model (50%)…');
    });
  });

  group('buildTasteInterests', () {
    test(
      'sorts clusters by weight, normalizes weights, dedupes and trims genres',
      () {
        final interests = buildTasteInterests(_kLoaded.tasteProfile);

        expect(interests.map((i) => i.percent), [50, 30, 20]);
        expect(interests.first.genres, ['Soul', 'Funk']);
        expect(interests.first.itemCount, 180);
        // Empty genres stay empty so the row renders "Mixed styles".
        expect(interests[1].genres, isEmpty);
      },
    );

    test('returns empty for a null profile', () {
      expect(buildTasteInterests(null), isEmpty);
    });
  });

  test('SimilarMode has no sonic value and ignores sonic from the server', () {
    expect(SimilarMode.values, [
      SimilarMode.personalized,
      SimilarMode.smart,
      SimilarMode.qobuz,
    ]);
    expect(SimilarMode.tryFromJson('sonic'), isNull);
  });

  testWidgets('fetches the status on mount when the session has none', (
    tester,
  ) async {
    // Web's useRecommendationsStatus: GET /recommendations/status once
    // (staleTime: ∞); live updates then arrive via SSE into the session.
    final requests = <String>[];
    final client = TacetClient(
      baseUrl: 'http://127.0.0.1:4320',
      httpClient: MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        return http.Response(
          jsonEncode({
            'enabled': true,
            'variant': 'mini',
            'approxSizeMb': 527,
            'bundleReady': true,
            'loaded': true,
            'loading': false,
            'downloading': false,
            'hasVibe': true,
            'hasAcarec': true,
            'modelVersion': 'tacet-rec 0.8.4-mini',
            'tasteProfile': {
              'itemCount': 321,
              'clusters': [
                {
                  'weight': 0.2,
                  'itemCount': 40,
                  'topGenres': ['Jazz'],
                },
                {
                  'weight': 0.5,
                  'itemCount': 101,
                  'topGenres': ['Soul', 'Funk'],
                },
              ],
            },
          }),
          200,
        );
      }),
    );
    addTearDown(client.close);

    await _pumpSection(tester, status: null, client: client);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(requests, contains('GET /api/v1/recommendations/status'));
    // The fetched status drives the card like web's recQuery.data.
    expect(find.text(formatRecommendSummarySubtitle(_kLoaded)), findsOneWidget);
    expect(
      tester.widget<RemixSwitch>(find.byType(RemixSwitch)).selected,
      isTrue,
    );
  });

  testWidgets(
    'toggle lives in the header and value proposition shows without a profile',
    (tester) async {
      await _pumpSection(
        tester,
        status: const RecommendStatus(
          enabled: false,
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

      expect(find.text('Recommendations'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(
        find.text(
          'Curates recommendations, radio, and Discover, privately, on your server.',
        ),
        findsOneWidget,
      );
      expect(find.text('Music Graph Model'), findsNothing);
      expect(find.text('Model size'), findsNothing);
      expect(find.byType(TacetSwitch), findsOneWidget);
    },
  );

  testWidgets(
    'renders taste profile as weighted interest rows sorted by share',
    (tester) async {
      await _pumpSection(tester, status: _kLoaded);

      expect(
        find.text('Your taste spans 3 styles · 321 matched items'),
        findsOneWidget,
      );
      expect(find.text('Soul'), findsOneWidget);
      expect(find.text('Funk'), findsOneWidget);
      expect(find.text('Jazz'), findsOneWidget);
      expect(find.text('Mixed styles'), findsOneWidget);
      expect(find.text('50% · 180'), findsOneWidget);
      expect(find.text('30% · 101'), findsOneWidget);
      expect(find.text('20% · 40'), findsOneWidget);
      expect(
        find.text(
          'Curates recommendations, radio, and Discover, privately, on your server.',
        ),
        findsNothing,
      );
    },
  );

  testWidgets('model size selector is hidden outside Developer Mode', (
    tester,
  ) async {
    await _pumpSection(tester, status: _kLoaded, debugMode: false);
    expect(find.text('Model size'), findsNothing);
    expect(find.text('Lite 1.0 GB'), findsNothing);
  });

  testWidgets('model size selector switches variant under Developer Mode', (
    tester,
  ) async {
    final session = _SessionWithRecommend(_kLoaded);
    await _pumpSection(
      tester,
      status: _kLoaded,
      debugMode: true,
      notifier: session,
    );
    expect(find.text('Model size'), findsOneWidget);
    expect(find.text('Lite 1.0 GB'), findsOneWidget);

    await tester.tap(find.text('Lite 1.0 GB'));
    await tester.pump();
    expect(session.lastConfig?.enabled, isTrue);
    expect(session.lastConfig?.variant, RecommendBundleVariant.lite);
  });

  testWidgets('model error shows Retry that re-applies the current config', (
    tester,
  ) async {
    const errored = RecommendStatus(
      enabled: true,
      variant: RecommendBundleVariant.mini,
      approxSizeMb: 527,
      bundleReady: true,
      loaded: false,
      loading: false,
      downloading: false,
      hasVibe: false,
      hasAcarec: false,
      lastError: 'onnx session failed to load',
    );
    final session = _SessionWithRecommend(errored);
    await _pumpSection(tester, status: errored, notifier: session);

    expect(
      find.text('Model error: onnx session failed to load'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(session.lastConfig?.enabled, isTrue);
    expect(session.lastConfig?.variant, RecommendBundleVariant.mini);
  });

  testWidgets('header switch toggles recommendations off', (tester) async {
    final session = _SessionWithRecommend(_kLoaded);
    await _pumpSection(tester, status: _kLoaded, notifier: session);

    await tester.tap(find.byType(TacetSwitch));
    await tester.pump();
    expect(session.lastConfig?.enabled, isFalse);
    expect(find.text('Off'), findsOneWidget);
  });

  testWidgets(
    'switching model size while off does not enable Recommendations',
    (tester) async {
      const off = RecommendStatus(
        enabled: false,
        variant: RecommendBundleVariant.mini,
        approxSizeMb: 527,
        bundleReady: true,
        loaded: false,
        loading: false,
        downloading: false,
        hasVibe: false,
        hasAcarec: false,
      );
      final session = _SessionWithRecommend(off);
      await _pumpSection(
        tester,
        status: off,
        debugMode: true,
        notifier: session,
      );

      await tester.tap(find.text('Lite 1.0 GB'));
      await tester.pump();
      expect(session.lastConfig?.enabled, isFalse);
      expect(session.lastConfig?.variant, RecommendBundleVariant.lite);
    },
  );

  testWidgets(
    'taste headline pluralizes styles from cluster count, not items',
    (tester) async {
      // 1 cluster but 2 items: must read "1 style", not "2 styles".
      const single = RecommendStatus(
        enabled: true,
        variant: RecommendBundleVariant.mini,
        approxSizeMb: 527,
        bundleReady: true,
        loaded: true,
        loading: false,
        downloading: false,
        hasVibe: true,
        hasAcarec: true,
        tasteProfile: TasteProfileSummary(
          itemCount: 2,
          clusters: [
            TasteClusterSummary(weight: 1, itemCount: 2, topGenres: ['Jazz']),
          ],
        ),
      );
      await _pumpSection(tester, status: single);
      expect(
        find.text('Your taste spans 1 style · 2 matched items'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Developer Mode model-size pills fit on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpSection(tester, status: _kLoaded, debugMode: true);
    expect(find.text('Model size'), findsOneWidget);
    expect(find.text('Full 3.2 GB'), findsOneWidget);
    // No RenderFlex overflow exception is thrown (the test would fail otherwise).
    expect(tester.takeException(), isNull);
  });
}
