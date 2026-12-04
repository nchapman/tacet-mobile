// Output zones, their renderers and the SSE events that update them.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';
import 'track.dart';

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
    this.supportsQueue,
    this.sinkProtocols,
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
  final bool? supportsQueue;
  final List<String>? sinkProtocols;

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
      supportsQueue: json['supportsQueue'] as bool?,
      sinkProtocols: (json['sinkProtocols'] as List<dynamic>?)
          ?.whereType<String>()
          .toList(growable: false),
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

class PlaylistQueueSource extends QueueSource {
  const PlaylistQueueSource(this.playlistId);
  final String playlistId;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'playlist',
    'playlistId': playlistId,
  };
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
    this.serverTime,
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
  final String? serverTime;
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
      serverTime: json['serverTime'] as String?,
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

class ZoneErrorEvent {
  const ZoneErrorEvent({
    required this.id,
    required this.zoneId,
    required this.code,
    required this.message,
    required this.occurredAt,
    this.retryable = false,
    this.details,
  });

  final String id;
  final String zoneId;
  final String code;
  final String message;
  final String occurredAt;
  final bool retryable;
  final Map<String, dynamic>? details;

  factory ZoneErrorEvent.fromJson(Map<String, dynamic> json) {
    final rawErr = json['error'];
    final errMap = rawErr is Map<String, dynamic> ? rawErr : null;
    final message = errMap != null
        ? (errMap['message'] as String? ?? 'Playback error')
        : (rawErr is String && rawErr.isNotEmpty ? rawErr : 'Playback error');
    final rawDetails = errMap?['details'];
    return ZoneErrorEvent(
      id: json['id'] as String? ?? '',
      zoneId: json['zoneId'] as String? ?? '',
      code: errMap?['code'] as String? ?? 'ZONE_ERROR',
      message: message,
      occurredAt: json['occurredAt'] as String? ?? '',
      retryable: errMap?['retryable'] as bool? ?? false,
      details: rawDetails is Map<String, dynamic> ? rawDetails : null,
    );
  }
}
