import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/state/default_similar_mode.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

class _Session extends TacetSessionNotifier {
  _Session(this.status);

  final RecommendStatus? status;

  @override
  TacetSessionState build() =>
      TacetSessionState(connected: true, recommendStatus: status);
}

RecommendStatus _status({required bool loaded, int clusters = 1}) {
  return RecommendStatus(
    enabled: true,
    variant: RecommendBundleVariant.mini,
    approxSizeMb: 527,
    bundleReady: true,
    loaded: loaded,
    loading: false,
    downloading: false,
    hasVibe: true,
    hasAcarec: true,
    tasteProfile: TasteProfileSummary(
      itemCount: 321,
      clusters: [
        for (var i = 0; i < clusters; i++)
          TasteClusterSummary(
            weight: 1 / clusters,
            itemCount: 10,
            topGenres: const [],
          ),
      ],
    ),
  );
}

SimilarMode _modeFor(RecommendStatus? status) {
  final container = ProviderContainer(
    overrides: [tacetSessionProvider.overrideWith(() => _Session(status))],
  );
  addTearDown(container.dispose);
  return container.read(defaultSimilarModeProvider);
}

/// Mirrors web's `useDefaultSimilarMode` and the `effectiveMode` clamp in
/// `useSimilarQuery`.
void main() {
  group('defaultSimilarModeProvider', () {
    test('is personalized before any status is known', () {
      expect(_modeFor(null), SimilarMode.personalized);
    });

    test('is personalized once the model and taste profile are loaded', () {
      expect(_modeFor(_status(loaded: true)), SimilarMode.personalized);
    });

    test('is smart when the model is not loaded', () {
      expect(_modeFor(_status(loaded: false)), SimilarMode.smart);
    });

    test('is smart when the model is loaded but has no taste clusters', () {
      expect(_modeFor(_status(loaded: true, clusters: 0)), SimilarMode.smart);
    });
  });

  group('clampSimilarMode', () {
    test('keeps the selection when nothing was reported', () {
      expect(clampSimilarMode(SimilarMode.qobuz, const []), SimilarMode.qobuz);
    });

    test('keeps a selection the server advertises', () {
      expect(
        clampSimilarMode(SimilarMode.smart, const [
          SimilarMode.personalized,
          SimilarMode.smart,
        ]),
        SimilarMode.smart,
      );
    });

    test('replaces an unadvertised selection with the first mode', () {
      expect(
        clampSimilarMode(SimilarMode.personalized, const [
          SimilarMode.smart,
          SimilarMode.qobuz,
        ]),
        SimilarMode.smart,
      );
    });
  });
}
