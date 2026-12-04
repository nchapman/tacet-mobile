// Playlists, their items and the suggestion responses.
//
// Split out of models.dart; import that barrel for the full set.

import 'track.dart';

class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.source,
    required this.isReadOnly,
    required this.name,
    required this.trackCount,
    required this.durationSec,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.artworkUrl,
    this.mosaicArtworkUrls = const [],
    this.lastPlayedAt,
  });

  final String id;
  final String source;
  final bool isReadOnly;
  final String name;
  final String? description;
  final String? artworkUrl;
  final List<String> mosaicArtworkUrls;
  final int trackCount;
  final int durationSec;
  final String createdAt;
  final String updatedAt;
  final String? lastPlayedAt;

  bool get isQobuz => source == 'qobuz';

  PlaylistSummary copyWith({
    String? name,
    String? description,
    String? artworkUrl,
    List<String>? mosaicArtworkUrls,
    int? trackCount,
    int? durationSec,
    String? updatedAt,
  }) {
    return PlaylistSummary(
      id: id,
      source: source,
      isReadOnly: isReadOnly,
      name: name ?? this.name,
      description: description ?? this.description,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      mosaicArtworkUrls: mosaicArtworkUrls ?? this.mosaicArtworkUrls,
      trackCount: trackCount ?? this.trackCount,
      durationSec: durationSec ?? this.durationSec,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastPlayedAt: lastPlayedAt,
    );
  }

  factory PlaylistSummary.fromJson(Map<String, dynamic> json) {
    return PlaylistSummary(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? 'local',
      isReadOnly: json['isReadOnly'] as bool? ?? false,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      artworkUrl: json['artworkUrl'] as String?,
      mosaicArtworkUrls:
          ((json['mosaicArtworkUrls'] as List<dynamic>?) ?? const [])
              .whereType<String>()
              .where((u) => u.isNotEmpty)
              .toList(growable: false),
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] as String? ?? '',
      updatedAt: json['updatedAt'] as String? ?? '',
      lastPlayedAt: json['lastPlayedAt'] as String?,
    );
  }
}

class PlaylistItem {
  const PlaylistItem({
    required this.id,
    required this.position,
    required this.trackId,
    required this.addedAt,
    required this.available,
    required this.track,
    this.notSynced = false,
  });

  /// Stable playlist-item id (`pli:{pid}:{ext}`) used for remove/move.
  final String id;
  final int position;
  final String trackId;
  final String addedAt;
  final bool available;

  /// Local-only track kept on a Qobuz-synced playlist (render CloudOff).
  final bool notSynced;
  final Track track;

  PlaylistItem copyWith({int? position, bool? notSynced, bool? available}) {
    return PlaylistItem(
      id: id,
      position: position ?? this.position,
      trackId: trackId,
      addedAt: addedAt,
      available: available ?? this.available,
      notSynced: notSynced ?? this.notSynced,
      track: track,
    );
  }

  factory PlaylistItem.fromJson(Map<String, dynamic> json) {
    return PlaylistItem(
      id: json['id'] as String? ?? '',
      position: (json['position'] as num?)?.toInt() ?? 0,
      trackId: json['trackId'] as String? ?? '',
      addedAt: json['addedAt'] as String? ?? '',
      available: json['available'] as bool? ?? true,
      notSynced: json['notSynced'] as bool? ?? false,
      track: Track.fromJson(
        (json['track'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
      ),
    );
  }
}

/// Flat on the wire (Rust `#[serde(flatten)] summary`), matching the web's
/// `PlaylistDetail extends PlaylistSummary`.
class PlaylistDetail {
  const PlaylistDetail({required this.summary, required this.items});

  final PlaylistSummary summary;
  final List<PlaylistItem> items;

  String get id => summary.id;
  String get name => summary.name;
  bool get isReadOnly => summary.isReadOnly;

  PlaylistDetail copyWith({
    PlaylistSummary? summary,
    List<PlaylistItem>? items,
  }) {
    return PlaylistDetail(
      summary: summary ?? this.summary,
      items: items ?? this.items,
    );
  }

  factory PlaylistDetail.fromJson(Map<String, dynamic> json) {
    return PlaylistDetail(
      summary: PlaylistSummary.fromJson(json),
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PlaylistItem.fromJson)
          .toList(growable: false),
    );
  }
}

class PlaylistsResponse {
  const PlaylistsResponse({
    required this.playlists,
    required this.total,
    this.synced,
  });

  final List<PlaylistSummary> playlists;
  final int total;

  /// Only present on `POST /playlists/sync`.
  final int? synced;

  factory PlaylistsResponse.fromJson(Map<String, dynamic> json) {
    final playlists = ((json['playlists'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PlaylistSummary.fromJson)
        .toList(growable: false);
    return PlaylistsResponse(
      playlists: playlists,
      total: (json['total'] as num?)?.toInt() ?? playlists.length,
      synced: (json['synced'] as num?)?.toInt(),
    );
  }
}

class PlaylistAddTracksResponse {
  const PlaylistAddTracksResponse({
    required this.playlist,
    required this.added,
    required this.skipped,
    this.localOnly,
  });

  final PlaylistDetail playlist;
  final int added;
  final int skipped;
  final int? localOnly;

  factory PlaylistAddTracksResponse.fromJson(Map<String, dynamic> json) {
    return PlaylistAddTracksResponse(
      playlist: PlaylistDetail.fromJson(
        (json['playlist'] as Map<String, dynamic>?) ?? const {},
      ),
      added: (json['added'] as num?)?.toInt() ?? 0,
      skipped: (json['skipped'] as num?)?.toInt() ?? 0,
      localOnly: (json['localOnly'] as num?)?.toInt(),
    );
  }
}

class PlaylistSuggestionsResponse {
  const PlaylistSuggestionsResponse({
    required this.tracks,
    this.sourceCounts = const {},
    this.signalsUsed = const [],
  });

  final List<Track> tracks;
  final Map<String, int> sourceCounts;
  final List<String> signalsUsed;

  factory PlaylistSuggestionsResponse.fromJson(Map<String, dynamic> json) {
    final counts = json['sourceCounts'] as Map<String, dynamic>? ?? const {};
    return PlaylistSuggestionsResponse(
      tracks: ((json['tracks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false),
      sourceCounts: {
        for (final e in counts.entries)
          if (e.value is num) e.key: (e.value as num).toInt(),
      },
      signalsUsed: ((json['signalsUsed'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

/// Payload of the `playlists.updated` SSE event; `deleted` is set when the
/// playlist was removed.
class PlaylistsUpdatedEvent {
  const PlaylistsUpdatedEvent({required this.playlistId, this.deleted = false});

  final String playlistId;
  final bool deleted;

  factory PlaylistsUpdatedEvent.fromJson(Map<String, dynamic> json) {
    return PlaylistsUpdatedEvent(
      playlistId: json['playlistId'] as String? ?? '',
      deleted: json['deleted'] as bool? ?? false,
    );
  }
}

/// Input for creating a playlist or adding tracks with snapshot metadata so
/// local-only and remote-only tracks can be stored without a library lookup.
class PlaylistTrackInput {
  const PlaylistTrackInput({
    required this.trackId,
    this.title,
    this.artist,
    this.album,
    this.albumId,
    this.durationSec,
    this.artworkUrl,
    this.isrc,
  });

  final String trackId;
  final String? title;
  final String? artist;
  final String? album;
  final String? albumId;
  final double? durationSec;
  final String? artworkUrl;
  final String? isrc;

  /// Mirrors `trackToPlaylistInput` on web.
  factory PlaylistTrackInput.fromTrack(Track t) => PlaylistTrackInput(
    trackId: t.id,
    title: t.title,
    artist: t.artist,
    album: t.album,
    albumId: t.albumId,
    durationSec: t.durationSec,
    artworkUrl: t.artworkUrl,
    isrc: t.isrc,
  );

  Map<String, dynamic> toJson() => {
    'trackId': trackId,
    'title': ?title,
    'artist': ?artist,
    'album': ?album,
    'albumId': ?albumId,
    // Server stores duration_sec as i32; a fractional double is rejected.
    'durationSec': ?durationSec?.round(),
    'artworkUrl': ?artworkUrl,
    'isrc': ?isrc,
  };
}
