enum StreamMode {
  direct,
  relay;

  static StreamMode fromJson(String? value) =>
      value == 'relay' ? StreamMode.relay : StreamMode.direct;
}

enum PlaybackState {
  idle,
  playing,
  paused,
  buffering,
  stopped;

  static PlaybackState fromJson(String? value) {
    return switch (value) {
      'playing' => PlaybackState.playing,
      'paused' => PlaybackState.paused,
      'buffering' => PlaybackState.buffering,
      'stopped' => PlaybackState.stopped,
      _ => PlaybackState.idle,
    };
  }
}

enum PlaybackRepeatMode {
  off,
  all,
  one;

  static PlaybackRepeatMode fromJson(String? value) {
    return switch (value) {
      'all' => PlaybackRepeatMode.all,
      'one' => PlaybackRepeatMode.one,
      _ => PlaybackRepeatMode.off,
    };
  }
}

enum TransportAction { play, pause, stop, next, prev }

enum QueuePosition { end, next }

class TacetApiException implements Exception {
  const TacetApiException({
    required this.status,
    required this.code,
    required this.message,
    this.retryable = false,
    this.details,
  });

  final int status;
  final String code;
  final String message;
  final bool retryable;
  final Map<String, dynamic>? details;

  @override
  String toString() => 'TacetApiException($status, $code): $message';
}

class ServerCapabilities {
  const ServerCapabilities({
    required this.localLibrary,
    required this.qobuz,
    required this.gena,
  });

  final bool localLibrary;
  final bool qobuz;
  final bool gena;

  factory ServerCapabilities.fromJson(Map<String, dynamic> json) {
    return ServerCapabilities(
      localLibrary: json['localLibrary'] as bool? ?? false,
      qobuz: json['qobuz'] as bool? ?? false,
      gena: json['gena'] as bool? ?? false,
    );
  }
}

class ServerInfo {
  const ServerInfo({
    required this.name,
    required this.version,
    required this.apiVersion,
    required this.capabilities,
  });

  final String name;
  final String version;
  final int apiVersion;
  final ServerCapabilities capabilities;

  factory ServerInfo.fromJson(Map<String, dynamic> json) {
    return ServerInfo(
      name: json['name'] as String? ?? '',
      version: json['version'] as String? ?? '',
      apiVersion: (json['apiVersion'] as num?)?.toInt() ?? 0,
      capabilities: ServerCapabilities.fromJson(
        (json['capabilities'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class TacetSettings {
  const TacetSettings({
    required this.streamMode,
    required this.qobuzMaxQuality,
    this.transcodeAvailable,
    this.libraryWatchEnabled,
    this.libraryScanIntervalMin,
  });

  final StreamMode streamMode;
  final String qobuzMaxQuality;
  final bool? transcodeAvailable;
  final bool? libraryWatchEnabled;
  final int? libraryScanIntervalMin;

  factory TacetSettings.fromJson(Map<String, dynamic> json) {
    return TacetSettings(
      streamMode: StreamMode.fromJson(json['streamMode'] as String?),
      qobuzMaxQuality: json['qobuzMaxQuality'] as String? ?? 'flac_24_192',
      transcodeAvailable: json['transcodeAvailable'] as bool?,
      libraryWatchEnabled: json['libraryWatchEnabled'] as bool?,
      libraryScanIntervalMin: (json['libraryScanIntervalMin'] as num?)?.toInt(),
    );
  }
}

class ProviderSyncStatus {
  const ProviderSyncStatus({
    required this.provider,
    required this.sourceType,
    required this.connected,
    required this.syncing,
    required this.albums,
    required this.tracks,
    this.lastSyncAt,
    this.lastError,
  });

  final String provider;
  final String sourceType;
  final bool connected;
  final bool syncing;
  final int albums;
  final int tracks;
  final String? lastSyncAt;
  final String? lastError;

  factory ProviderSyncStatus.fromJson(Map<String, dynamic> json) {
    return ProviderSyncStatus(
      provider: json['provider'] as String? ?? '',
      sourceType: json['sourceType'] as String? ?? 'remote',
      connected: json['connected'] as bool? ?? false,
      syncing: json['syncing'] as bool? ?? false,
      albums: (json['albums'] as num?)?.toInt() ?? 0,
      tracks: (json['tracks'] as num?)?.toInt() ?? 0,
      lastSyncAt: json['lastSyncAt'] as String?,
      lastError: json['lastError'] as String?,
    );
  }
}

class LibraryStatus {
  const LibraryStatus({
    required this.configured,
    required this.scanning,
    required this.tracks,
    required this.albums,
    required this.etag,
    this.localTracks,
    this.localAlbums,
    this.remoteTracks,
    this.remoteAlbums,
    this.providers = const [],
  });

  final bool configured;
  final bool scanning;
  final int tracks;
  final int albums;
  final int? localTracks;
  final int? localAlbums;
  final int? remoteTracks;
  final int? remoteAlbums;
  final List<ProviderSyncStatus> providers;
  final String etag;

  factory LibraryStatus.fromJson(Map<String, dynamic> json) {
    return LibraryStatus(
      configured: json['configured'] as bool? ?? false,
      scanning: json['scanning'] as bool? ?? false,
      tracks: (json['tracks'] as num?)?.toInt() ?? 0,
      albums: (json['albums'] as num?)?.toInt() ?? 0,
      localTracks: (json['localTracks'] as num?)?.toInt(),
      localAlbums: (json['localAlbums'] as num?)?.toInt(),
      remoteTracks: (json['remoteTracks'] as num?)?.toInt(),
      remoteAlbums: (json['remoteAlbums'] as num?)?.toInt(),
      providers: ((json['providers'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProviderSyncStatus.fromJson)
          .toList(growable: false),
      etag: json['etag'] as String? ?? '',
    );
  }
}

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
    this.artworkUrl,
    this.playCount,
    this.available,
    this.inLibrary,
    this.explicit,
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
  final String mime;
  final String ext;
  final String? artworkUrl;
  final int? playCount;
  final bool? available;
  final bool? inLibrary;
  final bool? explicit;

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
      mime: json['mime'] as String? ?? '',
      ext: json['ext'] as String? ?? '',
      artworkUrl: json['artworkUrl'] as String?,
      playCount: (json['playCount'] as num?)?.toInt(),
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
    this.versionCount,
    this.playCount,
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
  final int? versionCount;
  final int? playCount;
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
      versionCount: (json['versionCount'] as num?)?.toInt(),
      playCount: (json['playCount'] as num?)?.toInt(),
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

class DiscoverShelfPage {
  const DiscoverShelfPage({
    required this.slug,
    required this.title,
    required this.items,
    required this.hasMore,
    required this.offset,
    required this.limit,
    this.subtitle,
    this.total,
    this.nextOffset,
  });

  final String slug;
  final String title;
  final String? subtitle;
  final List<Album> items;
  final bool hasMore;
  final int? total;
  final int offset;
  final int? nextOffset;
  final int limit;

  factory DiscoverShelfPage.fromJson(Map<String, dynamic> json) {
    return DiscoverShelfPage(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      hasMore: json['hasMore'] as bool? ?? false,
      total: (json['total'] as num?)?.toInt(),
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      nextOffset: (json['nextOffset'] as num?)?.toInt(),
      limit: (json['limit'] as num?)?.toInt() ?? 20,
    );
  }
}

class PagedResponse<T> {
  const PagedResponse({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<T> items;
  final int total;
  final int limit;
  final int offset;

  factory PagedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromItem,
  ) {
    return PagedResponse<T>(
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(fromItem)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 0,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
    );
  }
}

class RendererInfo {
  const RendererInfo({
    required this.id,
    required this.name,
    required this.location,
    required this.host,
    required this.hasVolume,
    required this.supportsSetNext,
    required this.supportsSeek,
    required this.supportsEvents,
    this.kind,
    this.manufacturer,
    this.model,
  });

  final String id;
  final String? kind;
  final String name;
  final String? manufacturer;
  final String? model;
  final String location;
  final String host;
  final bool hasVolume;
  final bool supportsSetNext;
  final bool supportsSeek;
  final bool supportsEvents;

  factory RendererInfo.fromJson(Map<String, dynamic> json) {
    return RendererInfo(
      id: json['id'] as String? ?? '',
      kind: json['kind'] as String?,
      name: json['name'] as String? ?? '',
      manufacturer: json['manufacturer'] as String?,
      model: json['model'] as String?,
      location: json['location'] as String? ?? '',
      host: json['host'] as String? ?? '',
      hasVolume: json['hasVolume'] as bool? ?? true,
      supportsSetNext: json['supportsSetNext'] as bool? ?? false,
      supportsSeek: json['supportsSeek'] as bool? ?? true,
      supportsEvents: json['supportsEvents'] as bool? ?? false,
    );
  }
}

class QueueItem {
  const QueueItem({required this.itemId, required this.track});

  final String itemId;
  final Track track;

  factory QueueItem.fromJson(Map<String, dynamic> json) {
    return QueueItem(
      itemId: json['itemId'] as String? ?? '',
      track: Track.fromJson(
        (json['track'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class ZoneSnapshot {
  const ZoneSnapshot({
    required this.zoneId,
    required this.renderer,
    required this.revision,
    required this.state,
    required this.positionSec,
    required this.positionUpdatedAt,
    required this.durationSec,
    required this.volume,
    required this.muted,
    required this.queue,
    required this.currentIndex,
    required this.gaplessArmed,
    required this.eventsActive,
    this.currentItemId,
    this.currentTrack,
    this.audioQuality,
    this.activeQuality,
    this.shuffle = false,
    this.repeat = PlaybackRepeatMode.off,
  });

  final String zoneId;
  final RendererInfo renderer;
  final int revision;
  final PlaybackState state;
  final double positionSec;
  final String positionUpdatedAt;
  final double durationSec;
  final int volume;
  final bool muted;
  final List<QueueItem> queue;
  final int currentIndex;
  final String? currentItemId;
  final Track? currentTrack;
  final String? audioQuality;
  final String? activeQuality;
  final bool shuffle;
  final PlaybackRepeatMode repeat;
  final bool gaplessArmed;
  final bool eventsActive;

  ZoneSnapshot copyWith({
    int? revision,
    PlaybackState? state,
    double? positionSec,
    String? positionUpdatedAt,
    double? durationSec,
    int? volume,
    bool? muted,
    List<QueueItem>? queue,
    int? currentIndex,
    String? currentItemId,
    Track? currentTrack,
    bool clearCurrentTrack = false,
    String? audioQuality,
    String? activeQuality,
    bool? shuffle,
    PlaybackRepeatMode? repeat,
    bool? gaplessArmed,
    bool? eventsActive,
  }) {
    return ZoneSnapshot(
      zoneId: zoneId,
      renderer: renderer,
      revision: revision ?? this.revision,
      state: state ?? this.state,
      positionSec: positionSec ?? this.positionSec,
      positionUpdatedAt: positionUpdatedAt ?? this.positionUpdatedAt,
      durationSec: durationSec ?? this.durationSec,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      currentItemId: currentItemId ?? this.currentItemId,
      currentTrack: clearCurrentTrack
          ? null
          : (currentTrack ?? this.currentTrack),
      audioQuality: audioQuality ?? this.audioQuality,
      activeQuality: activeQuality ?? this.activeQuality,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      gaplessArmed: gaplessArmed ?? this.gaplessArmed,
      eventsActive: eventsActive ?? this.eventsActive,
    );
  }

  factory ZoneSnapshot.fromJson(Map<String, dynamic> json) {
    final trackMap = json['currentTrack'] as Map<String, dynamic>?;
    return ZoneSnapshot(
      zoneId: json['zoneId'] as String? ?? '',
      renderer: RendererInfo.fromJson(
        (json['renderer'] as Map<String, dynamic>?) ?? const {},
      ),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      state: PlaybackState.fromJson(json['state'] as String?),
      positionSec: (json['positionSec'] as num?)?.toDouble() ?? 0,
      positionUpdatedAt: json['positionUpdatedAt'] as String? ?? '',
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0,
      volume: (json['volume'] as num?)?.toInt() ?? 0,
      muted: json['muted'] as bool? ?? false,
      queue: ((json['queue'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QueueItem.fromJson)
          .toList(growable: false),
      currentIndex: (json['currentIndex'] as num?)?.toInt() ?? -1,
      currentItemId: json['currentItemId'] as String?,
      currentTrack: trackMap != null ? Track.fromJson(trackMap) : null,
      audioQuality: json['audioQuality'] as String?,
      activeQuality: json['activeQuality'] as String?,
      shuffle: json['shuffle'] as bool? ?? false,
      repeat: PlaybackRepeatMode.fromJson(json['repeat'] as String?),
      gaplessArmed: json['gaplessArmed'] as bool? ?? false,
      eventsActive: json['eventsActive'] as bool? ?? false,
    );
  }
}

sealed class QueueSource {
  const QueueSource();
  Map<String, dynamic> toJson();
}

class AlbumQueueSource extends QueueSource {
  const AlbumQueueSource(this.albumId);
  final String albumId;

  @override
  Map<String, dynamic> toJson() => {'type': 'album', 'albumId': albumId};
}

class TracksQueueSource extends QueueSource {
  const TracksQueueSource(this.trackIds);
  final List<String> trackIds;

  @override
  Map<String, dynamic> toJson() => {'type': 'tracks', 'trackIds': trackIds};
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

class DiscoverGenre {
  const DiscoverGenre({required this.id, required this.name});

  final int id;
  final String name;

  factory DiscoverGenre.fromJson(Map<String, dynamic> json) {
    return DiscoverGenre(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
    );
  }
}

class DiscoverShelf {
  const DiscoverShelf({
    required this.slug,
    required this.title,
    required this.items,
    required this.hasMore,
    this.subtitle,
  });

  final String slug;
  final String title;
  final String? subtitle;
  final List<Album> items;
  final bool hasMore;

  factory DiscoverShelf.fromJson(Map<String, dynamic> json) {
    return DiscoverShelf(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      hasMore: json['hasMore'] as bool? ?? false,
    );
  }
}

class DiscoverFeed {
  const DiscoverFeed({
    required this.connected,
    required this.genres,
    required this.shelves,
  });

  final bool connected;
  final List<DiscoverGenre> genres;
  final List<DiscoverShelf> shelves;

  factory DiscoverFeed.fromJson(Map<String, dynamic> json) {
    return DiscoverFeed(
      connected: json['connected'] as bool? ?? false,
      genres: ((json['genres'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DiscoverGenre.fromJson)
          .toList(growable: false),
      shelves: ((json['shelves'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DiscoverShelf.fromJson)
          .toList(growable: false),
    );
  }
}

class SnapshotEvent {
  const SnapshotEvent({
    required this.zones,
    required this.settings,
    required this.qobuz,
    required this.library,
    this.serverTime,
  });

  final String? serverTime;
  final List<ZoneSnapshot> zones;
  final TacetSettings settings;
  final QobuzStatus qobuz;
  final LibraryStatus library;

  factory SnapshotEvent.fromJson(Map<String, dynamic> json) {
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
    );
  }
}

class PlaybackEvent {
  const PlaybackEvent({
    required this.zoneId,
    required this.revision,
    required this.state,
    required this.positionSec,
    required this.positionUpdatedAt,
    required this.durationSec,
    required this.currentIndex,
    required this.gaplessArmed,
    required this.eventsActive,
    this.currentItemId,
    this.currentTrack,
    this.audioQuality,
    this.activeQuality,
    this.shuffle = false,
    this.repeat = PlaybackRepeatMode.off,
  });

  final String zoneId;
  final int revision;
  final PlaybackState state;
  final double positionSec;
  final String positionUpdatedAt;
  final double durationSec;
  final int currentIndex;
  final String? currentItemId;
  final Track? currentTrack;
  final String? audioQuality;
  final String? activeQuality;
  final bool shuffle;
  final PlaybackRepeatMode repeat;
  final bool gaplessArmed;
  final bool eventsActive;

  factory PlaybackEvent.fromJson(Map<String, dynamic> json) {
    final trackMap = json['currentTrack'] as Map<String, dynamic>?;
    return PlaybackEvent(
      zoneId: json['zoneId'] as String? ?? '',
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      state: PlaybackState.fromJson(json['state'] as String?),
      positionSec: (json['positionSec'] as num?)?.toDouble() ?? 0,
      positionUpdatedAt: json['positionUpdatedAt'] as String? ?? '',
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0,
      currentIndex: (json['currentIndex'] as num?)?.toInt() ?? -1,
      currentItemId: json['currentItemId'] as String?,
      currentTrack: trackMap != null ? Track.fromJson(trackMap) : null,
      audioQuality: json['audioQuality'] as String?,
      activeQuality: json['activeQuality'] as String?,
      shuffle: json['shuffle'] as bool? ?? false,
      repeat: PlaybackRepeatMode.fromJson(json['repeat'] as String?),
      gaplessArmed: json['gaplessArmed'] as bool? ?? false,
      eventsActive: json['eventsActive'] as bool? ?? false,
    );
  }
}

class VolumeEvent {
  const VolumeEvent({
    required this.zoneId,
    required this.revision,
    required this.volume,
    required this.muted,
  });

  final String zoneId;
  final int revision;
  final int volume;
  final bool muted;

  factory VolumeEvent.fromJson(Map<String, dynamic> json) {
    return VolumeEvent(
      zoneId: json['zoneId'] as String? ?? '',
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      volume: (json['volume'] as num?)?.toInt() ?? 0,
      muted: json['muted'] as bool? ?? false,
    );
  }
}

class QueueEvent {
  const QueueEvent({
    required this.zoneId,
    required this.revision,
    required this.currentIndex,
    required this.items,
    this.currentItemId,
    this.currentTrack,
  });

  final String zoneId;
  final int revision;
  final int currentIndex;
  final String? currentItemId;
  final Track? currentTrack;
  final List<QueueItem> items;

  factory QueueEvent.fromJson(Map<String, dynamic> json) {
    final trackMap = json['currentTrack'] as Map<String, dynamic>?;
    return QueueEvent(
      zoneId: json['zoneId'] as String? ?? '',
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      currentIndex: (json['currentIndex'] as num?)?.toInt() ?? -1,
      currentItemId: json['currentItemId'] as String?,
      currentTrack: trackMap != null ? Track.fromJson(trackMap) : null,
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QueueItem.fromJson)
          .toList(growable: false),
    );
  }
}

// ---------------------------------------------------------------------------
// Remote / on-device player protocol (/api/v1/players)
// ---------------------------------------------------------------------------

class PlayerRegistration {
  const PlayerRegistration({
    required this.zoneId,
    required this.token,
    required this.renderer,
  });

  final String zoneId;
  final String token;
  final RendererInfo renderer;

  factory PlayerRegistration.fromJson(Map<String, dynamic> json) {
    return PlayerRegistration(
      zoneId: json['zoneId'] as String? ?? '',
      token: json['token'] as String? ?? '',
      renderer: RendererInfo.fromJson(
        (json['renderer'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class PlayerMediaPayload {
  const PlayerMediaPayload({
    required this.id,
    required this.url,
    required this.title,
    required this.artist,
    required this.album,
    required this.mime,
    required this.durationSec,
    required this.seekable,
    required this.transcoded,
    this.artworkUrl,
    this.sampleRate,
    this.bitDepth,
  });

  final String id;
  final String url;
  final String title;
  final String artist;
  final String album;
  final String mime;
  final double durationSec;
  final bool seekable;
  final bool transcoded;
  final String? artworkUrl;
  final int? sampleRate;
  final int? bitDepth;

  factory PlayerMediaPayload.fromJson(Map<String, dynamic> json) {
    return PlayerMediaPayload(
      id: json['id'] as String? ?? '',
      url: json['url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      album: json['album'] as String? ?? '',
      mime: json['mime'] as String? ?? '',
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0,
      seekable: json['seekable'] as bool? ?? true,
      transcoded: json['transcoded'] as bool? ?? false,
      artworkUrl: json['artworkUrl'] as String?,
      sampleRate: (json['sampleRate'] as num?)?.toInt(),
      bitDepth: (json['bitDepth'] as num?)?.toInt(),
    );
  }
}

enum PlayerCommandType {
  setUri,
  setNextUri,
  play,
  pause,
  stop,
  seek,
  setVolume,
  setMute,
  unknown;

  static PlayerCommandType fromApi(String? raw) {
    switch (raw) {
      case 'set_uri':
        return PlayerCommandType.setUri;
      case 'set_next_uri':
        return PlayerCommandType.setNextUri;
      case 'play':
        return PlayerCommandType.play;
      case 'pause':
        return PlayerCommandType.pause;
      case 'stop':
        return PlayerCommandType.stop;
      case 'seek':
        return PlayerCommandType.seek;
      case 'set_volume':
        return PlayerCommandType.setVolume;
      case 'set_mute':
        return PlayerCommandType.setMute;
      default:
        return PlayerCommandType.unknown;
    }
  }
}

class PlayerCommand {
  const PlayerCommand({
    required this.id,
    required this.type,
    this.media,
    this.positionSec,
    this.volume,
    this.muted,
  });

  final String id;
  final PlayerCommandType type;
  final PlayerMediaPayload? media;
  final int? positionSec;
  final int? volume;
  final bool? muted;

  factory PlayerCommand.fromJson(Map<String, dynamic> json) {
    final mediaMap = json['media'] as Map<String, dynamic>?;
    return PlayerCommand(
      id: json['id'] as String? ?? '',
      type: PlayerCommandType.fromApi(json['type'] as String?),
      media: mediaMap != null ? PlayerMediaPayload.fromJson(mediaMap) : null,
      positionSec: (json['positionSec'] as num?)?.toInt(),
      volume: (json['volume'] as num?)?.toInt(),
      muted: json['muted'] as bool?,
    );
  }
}

class PlayerStateReport {
  const PlayerStateReport({
    this.cmdId,
    this.ok,
    this.errorCode,
    this.errorMessage,
    this.state,
    this.positionSec,
    this.durationSec,
    this.trackUri,
    this.volume,
    this.muted,
  });

  final String? cmdId;
  final bool? ok;
  final String? errorCode;
  final String? errorMessage;

  /// Server expects `PLAYING`, `PAUSED_PLAYBACK`, `STOPPED`, or `TRANSITIONING`.
  final String? state;
  final double? positionSec;
  final double? durationSec;
  final String? trackUri;
  final int? volume;
  final bool? muted;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (cmdId != null && cmdId!.isNotEmpty) 'cmdId': cmdId,
      if (ok != null) 'ok': ok,
      if (errorCode != null) 'errorCode': errorCode,
      if (errorMessage != null) 'errorMessage': errorMessage,
      if (state != null) 'state': state,
      if (positionSec != null) 'positionSec': positionSec,
      if (durationSec != null) 'durationSec': durationSec,
      if (trackUri != null) 'trackUri': trackUri,
      if (volume != null) 'volume': volume,
      if (muted != null) 'muted': muted,
    };
  }
}
