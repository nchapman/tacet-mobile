// Responses mixing local and Qobuz items.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';
import 'track.dart';

class UnifiedArtistItem {
  const UnifiedArtistItem({
    required this.name,
    required this.inLibrary,
    required this.albumCount,
    required this.trackCount,
    required this.score,
    this.qobuzId,
    this.artworkUrl,
    this.sources = const [],
  });

  final String name;
  final int? qobuzId;
  final String? artworkUrl;
  final bool inLibrary;
  final int albumCount;
  final int trackCount;
  final double score;
  final List<String> sources;

  factory UnifiedArtistItem.fromJson(Map<String, dynamic> json) {
    return UnifiedArtistItem(
      name: json['name'] as String? ?? '',
      qobuzId: (json['qobuzId'] as num?)?.toInt(),
      artworkUrl: json['artworkUrl'] as String?,
      inLibrary: json['inLibrary'] as bool? ?? false,
      albumCount: (json['albumCount'] as num?)?.toInt() ?? 0,
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toDouble() ?? 0,
      sources: ((json['sources'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class UnifiedTrackItem {
  const UnifiedTrackItem({
    required this.track,
    required this.score,
    this.sources = const [],
  });

  final Track track;
  final double score;
  final List<String> sources;

  factory UnifiedTrackItem.fromJson(Map<String, dynamic> json) {
    return UnifiedTrackItem(
      track: Track.fromJson(
        (json['track'] as Map<String, dynamic>?) ?? const {},
      ),
      score: (json['score'] as num?)?.toDouble() ?? 0,
      sources: ((json['sources'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class UnifiedAlbumsResponse {
  const UnifiedAlbumsResponse({
    required this.items,
    this.signals = const [],
    this.availableModes = const [],
  });

  final List<Album> items;
  final List<String> signals;
  final List<SimilarMode> availableModes;

  factory UnifiedAlbumsResponse.fromJson(Map<String, dynamic> json) {
    return UnifiedAlbumsResponse(
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      signals: ((json['signals'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
      availableModes: ((json['availableModes'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .map(SimilarMode.tryFromJson)
          .whereType<SimilarMode>()
          .toList(growable: false),
    );
  }
}

class UnifiedArtistsResponse {
  const UnifiedArtistsResponse({
    required this.items,
    this.signals = const [],
    this.availableModes = const [],
  });

  final List<UnifiedArtistItem> items;
  final List<String> signals;
  final List<SimilarMode> availableModes;

  factory UnifiedArtistsResponse.fromJson(Map<String, dynamic> json) {
    return UnifiedArtistsResponse(
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(UnifiedArtistItem.fromJson)
          .toList(growable: false),
      signals: ((json['signals'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
      availableModes: ((json['availableModes'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .map(SimilarMode.tryFromJson)
          .whereType<SimilarMode>()
          .toList(growable: false),
    );
  }
}

class UnifiedTracksResponse {
  const UnifiedTracksResponse({
    required this.items,
    this.signals = const [],
    this.availableModes = const [],
  });

  final List<UnifiedTrackItem> items;
  final List<String> signals;
  final List<SimilarMode> availableModes;

  factory UnifiedTracksResponse.fromJson(Map<String, dynamic> json) {
    return UnifiedTracksResponse(
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(UnifiedTrackItem.fromJson)
          .toList(growable: false),
      signals: ((json['signals'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
      availableModes: ((json['availableModes'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .map(SimilarMode.tryFromJson)
          .whereType<SimilarMode>()
          .toList(growable: false),
    );
  }
}
