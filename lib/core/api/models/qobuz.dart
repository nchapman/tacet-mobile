// Qobuz catalogue and account shapes.
//
// Split out of models.dart; import that barrel for the full set.

import 'track.dart';

class QobuzArtist {
  const QobuzArtist({
    required this.id,
    required this.name,
    this.artworkUrl,
    this.albumsCount,
    this.biography,
  });

  final int id;
  final String name;
  final String? artworkUrl;
  final int? albumsCount;
  final String? biography;

  factory QobuzArtist.fromJson(Map<String, dynamic> json) {
    return QobuzArtist(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      artworkUrl: json['artworkUrl'] as String?,
      albumsCount: (json['albumsCount'] as num?)?.toInt(),
      biography: json['biography'] as String?,
    );
  }
}

class QobuzArtistDetail {
  const QobuzArtistDetail({
    required this.artist,
    required this.albums,
    this.tracks = const [],
    this.similarArtists = const [],
  });

  final QobuzArtist artist;
  final List<Album> albums;
  final List<Track> tracks;
  final List<QobuzArtist> similarArtists;

  factory QobuzArtistDetail.fromJson(Map<String, dynamic> json) {
    return QobuzArtistDetail(
      artist: QobuzArtist.fromJson(
        (json['artist'] as Map<String, dynamic>?) ?? const {},
      ),
      albums: ((json['albums'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      tracks: ((json['tracks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false),
      similarArtists: ((json['similarArtists'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QobuzArtist.fromJson)
          .toList(growable: false),
    );
  }
}

class QobuzSearchResult {
  const QobuzSearchResult({
    required this.artists,
    required this.albums,
    required this.tracks,
  });

  final List<QobuzArtist> artists;
  final List<Album> albums;
  final List<Track> tracks;

  factory QobuzSearchResult.fromJson(Map<String, dynamic> json) {
    return QobuzSearchResult(
      artists: ((json['artists'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QobuzArtist.fromJson)
          .toList(growable: false),
      albums: ((json['albums'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      tracks: ((json['tracks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false),
    );
  }
}

class QobuzStatus {
  const QobuzStatus({
    required this.configured,
    required this.authenticated,
    required this.maxFormatId,
    required this.maxQuality,
    this.userName,
    this.subscription,
  });

  final bool configured;
  final bool authenticated;
  final String? userName;
  final String? subscription;
  final int maxFormatId;
  final String maxQuality;

  factory QobuzStatus.fromJson(Map<String, dynamic> json) {
    return QobuzStatus(
      configured: json['configured'] as bool? ?? false,
      authenticated: json['authenticated'] as bool? ?? false,
      userName: json['userName'] as String?,
      subscription: json['subscription'] as String?,
      maxFormatId: (json['maxFormatId'] as num?)?.toInt() ?? 0,
      maxQuality: json['maxQuality'] as String? ?? 'flac_24_192',
    );
  }
}
