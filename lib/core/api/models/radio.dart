// Radio stations started from a seed.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';
import 'server.dart';
import 'track.dart';
import 'zone.dart';

class RadioStationSummary {
  const RadioStationSummary({
    required this.seedKind,
    required this.seedLabel,
    required this.trackCount,
    this.seedTrackId,
    this.sourceCounts = const {},
  });

  final RadioSeedKind seedKind;
  final String seedLabel;
  final String? seedTrackId;
  final int trackCount;
  final Map<String, int> sourceCounts;

  factory RadioStationSummary.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['sourceCounts'] as Map<String, dynamic>?;
    final counts = <String, int>{};
    if (rawCounts != null) {
      for (final entry in rawCounts.entries) {
        final v = entry.value;
        if (v is num) counts[entry.key] = v.toInt();
      }
    }
    return RadioStationSummary(
      seedKind: RadioSeedKind.fromJson(json['seedKind'] as String?),
      seedLabel: json['seedLabel'] as String? ?? '',
      seedTrackId: json['seedTrackId'] as String?,
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      sourceCounts: counts,
    );
  }
}

class StartRadioResponse {
  const StartRadioResponse({required this.zone, required this.station});

  final ZoneSnapshot zone;
  final RadioStationSummary station;

  factory StartRadioResponse.fromJson(Map<String, dynamic> json) {
    final rawZone = json['zone'];
    if (rawZone is! Map<String, dynamic>) {
      throw const TacetApiException(
        status: 500,
        code: 'INVALID_RESPONSE',
        message: 'Radio response missing zone payload',
      );
    }
    final zone = ZoneSnapshot.fromJson(rawZone);
    if (zone.zoneId.isEmpty) {
      throw const TacetApiException(
        status: 500,
        code: 'INVALID_RESPONSE',
        message: 'Radio response zone missing zoneId',
      );
    }
    final rawStation = json['station'];
    return StartRadioResponse(
      zone: zone,
      station: RadioStationSummary.fromJson(
        rawStation is Map<String, dynamic> ? rawStation : const {},
      ),
    );
  }
}

class RadioPreviewResponse {
  const RadioPreviewResponse({
    required this.seedKind,
    required this.seedLabel,
    required this.tracks,
    this.seedTrackId,
    this.sourceCounts = const {},
  });

  final RadioSeedKind seedKind;
  final String seedLabel;
  final String? seedTrackId;
  final List<Track> tracks;
  final Map<String, int> sourceCounts;

  factory RadioPreviewResponse.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['sourceCounts'] as Map<String, dynamic>?;
    final counts = <String, int>{};
    if (rawCounts != null) {
      for (final entry in rawCounts.entries) {
        final v = entry.value;
        if (v is num) counts[entry.key] = v.toInt();
      }
    }
    return RadioPreviewResponse(
      seedKind: RadioSeedKind.fromJson(json['seedKind'] as String?),
      seedLabel: json['seedLabel'] as String? ?? '',
      seedTrackId: json['seedTrackId'] as String?,
      tracks: ((json['tracks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false),
      sourceCounts: counts,
    );
  }
}
