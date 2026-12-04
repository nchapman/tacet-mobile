// The on-device player's registration, commands and state reports.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';
import 'zone.dart';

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

// ---------------------------------------------------------------------------
// Genres, Zone Errors, Radio, Unified Similarity & Library Intelligence
// ---------------------------------------------------------------------------
