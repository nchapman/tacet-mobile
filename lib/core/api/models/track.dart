// Library tracks, albums and artists.
//
// Split out of models.dart; import that barrel for the full set.

class Track {
  const Track({
    required this.id,
    required this.source,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationSec,
    required this.mime,
    required this.ext,
    this.sourceType,
    this.provider,
    this.externalId,
    this.albumArtist,
    this.albumId,
    this.genre,
    this.trackNumber,
    this.discNumber,
    this.year,
    this.sampleRate,
    this.bitDepth,
    this.channels,
    this.size,
    this.artworkUrl,
    this.playCount,
    this.lastPlayedAt,
    this.addedAt,
    this.loved,
    this.available,
    this.inLibrary,
    this.explicit,
    this.isrc,
  });

  final String id;
  final String source;
  final String? sourceType;
  final String? provider;
  final String? externalId;
  final String title;
  final String artist;
  final String? albumArtist;
  final String album;
  final String? albumId;
  final String? genre;
  final int? trackNumber;
  final int? discNumber;
  final int? year;
  final double durationSec;
  final int? sampleRate;
  final int? bitDepth;
  final int? channels;
  final int? size;
  final String mime;
  final String ext;
  final String? artworkUrl;
  final int? playCount;
  final String? lastPlayedAt;
  final String? addedAt;
  final bool? loved;
  final bool? available;
  final bool? inLibrary;
  final bool? explicit;
  final String? isrc;

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? 'local',
      sourceType: json['sourceType'] as String?,
      provider: json['provider'] as String?,
      externalId: json['externalId'] as String?,
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      albumArtist: json['albumArtist'] as String?,
      album: json['album'] as String? ?? '',
      albumId: json['albumId'] as String?,
      genre: json['genre'] as String?,
      trackNumber: (json['trackNumber'] as num?)?.toInt(),
      discNumber: (json['discNumber'] as num?)?.toInt(),
      year: (json['year'] as num?)?.toInt(),
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0,
      sampleRate: (json['sampleRate'] as num?)?.toInt(),
      bitDepth: (json['bitDepth'] as num?)?.toInt(),
      channels: (json['channels'] as num?)?.toInt(),
      size: (json['size'] as num?)?.toInt(),
      mime: json['mime'] as String? ?? '',
      ext: json['ext'] as String? ?? '',
      artworkUrl: json['artworkUrl'] as String?,
      isrc: json['isrc'] as String?,
      playCount: (json['playCount'] as num?)?.toInt(),
      lastPlayedAt: json['lastPlayedAt'] as String?,
      addedAt: json['addedAt'] as String?,
      loved: json['loved'] as bool?,
      available: json['available'] as bool?,
      inLibrary: json['inLibrary'] as bool?,
      explicit: json['explicit'] as bool?,
    );
  }
}

class AlbumVersion {
  const AlbumVersion({
    required this.id,
    required this.source,
    required this.sourceType,
    required this.provider,
    required this.title,
    required this.trackCount,
    required this.isPrimary,
    required this.available,
    this.year,
    this.primaryFormat,
    this.maxSampleRate,
    this.maxBitDepth,
  });

  final String id;
  final String source;
  final String sourceType;
  final String provider;
  final String title;
  final int? year;
  final int trackCount;
  final String? primaryFormat;
  final int? maxSampleRate;
  final int? maxBitDepth;
  final bool isPrimary;
  final bool available;

  factory AlbumVersion.fromJson(Map<String, dynamic> json) {
    return AlbumVersion(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? 'local',
      sourceType: json['sourceType'] as String? ?? 'local',
      provider: json['provider'] as String? ?? 'local',
      title: json['title'] as String? ?? '',
      year: (json['year'] as num?)?.toInt(),
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      primaryFormat: json['primaryFormat'] as String?,
      maxSampleRate: (json['maxSampleRate'] as num?)?.toInt(),
      maxBitDepth: (json['maxBitDepth'] as num?)?.toInt(),
      isPrimary: json['isPrimary'] as bool? ?? false,
      available: json['available'] as bool? ?? true,
    );
  }
}

class AlbumCredit {
  const AlbumCredit({required this.name, required this.roles});

  final String name;
  final List<String> roles;

  factory AlbumCredit.fromJson(Map<String, dynamic> json) {
    return AlbumCredit(
      name: json['name'] as String? ?? '',
      roles: ((json['roles'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class Album {
  const Album({
    required this.id,
    required this.source,
    required this.title,
    required this.artist,
    required this.trackCount,
    this.sourceType,
    this.provider,
    this.externalId,
    this.genre,
    this.label,
    this.description,
    this.releaseDate,
    this.year,
    this.durationSec,
    this.artworkUrl,
    this.primaryFormat,
    this.maxSampleRate,
    this.maxBitDepth,
    this.copyright,
    this.awards,
    this.bookletUrl,
    this.versionGroupId,
    this.versionCount,
    this.isPrimary,
    this.isPartial,
    this.playCount,
    this.recentPlays,
    this.lastPlayed,
    this.addedAt,
    this.available,
    this.inLibrary,
    this.tracks,
    this.versions,
    this.credits,
  });

  final String id;
  final String source;
  final String? sourceType;
  final String? provider;
  final String? externalId;
  final String title;
  final String artist;
  final String? genre;
  final String? label;
  final String? description;
  final String? releaseDate;
  final int? year;
  final int trackCount;
  final double? durationSec;
  final String? artworkUrl;
  final String? primaryFormat;
  final int? maxSampleRate;
  final int? maxBitDepth;
  final String? copyright;
  final List<String>? awards;
  final String? bookletUrl;
  final String? versionGroupId;
  final int? versionCount;
  final bool? isPrimary;
  final bool? isPartial;
  final int? playCount;
  final int? recentPlays;
  final String? lastPlayed;
  final String? addedAt;
  final bool? available;
  final bool? inLibrary;
  final List<Track>? tracks;
  final List<AlbumVersion>? versions;
  final List<AlbumCredit>? credits;

  factory Album.fromJson(Map<String, dynamic> json) {
    return Album(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? 'local',
      sourceType: json['sourceType'] as String?,
      provider: json['provider'] as String?,
      externalId: json['externalId'] as String?,
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      genre: json['genre'] as String?,
      label: json['label'] as String?,
      description: json['description'] as String?,
      releaseDate: json['releaseDate'] as String?,
      year: (json['year'] as num?)?.toInt(),
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      durationSec: (json['durationSec'] as num?)?.toDouble(),
      artworkUrl: json['artworkUrl'] as String?,
      primaryFormat: json['primaryFormat'] as String?,
      maxSampleRate: (json['maxSampleRate'] as num?)?.toInt(),
      maxBitDepth: (json['maxBitDepth'] as num?)?.toInt(),
      copyright: json['copyright'] as String?,
      awards: (json['awards'] as List<dynamic>?)?.whereType<String>().toList(
        growable: false,
      ),
      bookletUrl: json['bookletUrl'] as String?,
      versionGroupId: json['versionGroupId'] as String?,
      versionCount: (json['versionCount'] as num?)?.toInt(),
      isPrimary: json['isPrimary'] as bool?,
      isPartial: json['isPartial'] as bool?,
      playCount: (json['playCount'] as num?)?.toInt(),
      recentPlays: (json['recentPlays'] as num?)?.toInt(),
      lastPlayed: json['lastPlayed'] as String?,
      addedAt: json['addedAt'] as String?,
      available: json['available'] as bool?,
      inLibrary: json['inLibrary'] as bool?,
      tracks: (json['tracks'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false),
      versions: (json['versions'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(AlbumVersion.fromJson)
          .toList(growable: false),
      credits: (json['credits'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(AlbumCredit.fromJson)
          .toList(growable: false),
    );
  }
}

class ArtistSummary {
  const ArtistSummary({
    required this.name,
    required this.albumCount,
    required this.trackCount,
    this.artworkUrl,
    this.providers = const [],
  });

  final String name;
  final int albumCount;
  final int trackCount;
  final String? artworkUrl;
  final List<String> providers;

  factory ArtistSummary.fromJson(Map<String, dynamic> json) {
    return ArtistSummary(
      name: json['name'] as String? ?? '',
      albumCount: (json['albumCount'] as num?)?.toInt() ?? 0,
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      artworkUrl: json['artworkUrl'] as String?,
      providers: ((json['providers'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class TopSearchResult {
  const TopSearchResult({
    required this.type,
    required this.score,
    this.artist,
    this.album,
    this.track,
  });

  final String type;
  final double score;
  final ArtistSummary? artist;
  final Album? album;
  final Track? track;

  factory TopSearchResult.fromJson(Map<String, dynamic> json) {
    final artistMap = json['artist'] as Map<String, dynamic>?;
    final albumMap = json['album'] as Map<String, dynamic>?;
    final trackMap = json['track'] as Map<String, dynamic>?;
    return TopSearchResult(
      type: json['type'] as String? ?? 'album',
      score: (json['score'] as num?)?.toDouble() ?? 0,
      artist: artistMap != null ? ArtistSummary.fromJson(artistMap) : null,
      album: albumMap != null ? Album.fromJson(albumMap) : null,
      track: trackMap != null ? Track.fromJson(trackMap) : null,
    );
  }
}

class LibrarySearchResult {
  const LibrarySearchResult({
    required this.query,
    required this.artists,
    required this.albums,
    required this.tracks,
    this.topResult,
  });

  final String query;
  final TopSearchResult? topResult;
  final List<ArtistSummary> artists;
  final List<Album> albums;
  final List<Track> tracks;

  factory LibrarySearchResult.fromJson(Map<String, dynamic> json) {
    final topMap = json['topResult'] as Map<String, dynamic>?;
    return LibrarySearchResult(
      query: json['query'] as String? ?? '',
      topResult: topMap != null ? TopSearchResult.fromJson(topMap) : null,
      artists: ((json['artists'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ArtistSummary.fromJson)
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
