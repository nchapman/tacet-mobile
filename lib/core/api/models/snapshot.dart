// The full server snapshot delivered on the events stream.
//
// Split out of models.dart; import that barrel for the full set.

import 'qobuz.dart';
import 'recommendations.dart';
import 'server.dart';
import 'zone.dart';

class SnapshotEvent {
  const SnapshotEvent({
    required this.zones,
    required this.settings,
    required this.qobuz,
    required this.library,
    this.serverTime,
    this.enrichment,
    this.recommendations,
  });

  final String? serverTime;
  final List<ZoneSnapshot> zones;
  final TacetSettings settings;
  final QobuzStatus qobuz;
  final LibraryStatus library;
  final EnrichmentStatus? enrichment;
  final RecommendStatus? recommendations;

  factory SnapshotEvent.fromJson(Map<String, dynamic> json) {
    final enrichmentMap = json['enrichment'] as Map<String, dynamic>?;
    final recMap = json['recommendations'] as Map<String, dynamic>?;
    return SnapshotEvent(
      serverTime: json['serverTime'] as String?,
      zones: ((json['zones'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ZoneSnapshot.fromJson)
          .toList(growable: false),
      settings: TacetSettings.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
      qobuz: QobuzStatus.fromJson(
        (json['qobuz'] as Map<String, dynamic>?) ?? const {},
      ),
      library: LibraryStatus.fromJson(
        (json['library'] as Map<String, dynamic>?) ?? const {},
      ),
      enrichment: enrichmentMap != null
          ? EnrichmentStatus.fromJson(enrichmentMap)
          : null,
      recommendations: recMap != null ? RecommendStatus.fromJson(recMap) : null,
    );
  }
}
