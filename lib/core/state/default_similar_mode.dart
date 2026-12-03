import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import 'tacet_session.dart';

/// Web's `useDefaultSimilarMode`: unified Similar shelves request
/// "personalized" when the recommendation model and taste profile are loaded
/// (hydrated from the session snapshot and SSE), else "smart" — avoiding a
/// request the server would clamp to `availableModes[0]`. Without any status
/// yet the default is "personalized", as on web.
final defaultSimilarModeProvider = Provider<SimilarMode>((ref) {
  final rec = ref.watch(tacetSessionProvider.select((s) => s.recommendStatus));
  if (rec == null) return SimilarMode.personalized;
  final hasClusters = rec.tasteProfile?.clusters.isNotEmpty ?? false;
  return rec.loaded && hasClusters
      ? SimilarMode.personalized
      : SimilarMode.smart;
});

/// Web's `effectiveMode`: a selection the server did not advertise is
/// replaced by its first available mode; an empty list means "not reported".
SimilarMode clampSimilarMode(
  SimilarMode selected,
  List<SimilarMode> available,
) {
  if (available.isNotEmpty && !available.contains(selected)) {
    return available.first;
  }
  return selected;
}
