// Playback, queue, player and recommendation enums shared across the API models.
//
// Split out of models.dart; import that barrel for the full set.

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

/// Playlist source: `local` (Tacet-owned, editable), `qobuz` (read-only mirror
/// of a Qobuz playlist), or hybrid (local playlist linked via `qobuz_id`).
enum PlaylistSourceFilter { all, local, qobuz }

/// Candidate pool for playlist suggestions; local playlists default to
/// `local` and Qobuz playlists to `qobuz`, with `all` one tap away.
enum PlaylistSuggestScope {
  all,
  local,
  qobuz;

  static PlaylistSuggestScope? tryFromJson(String? value) {
    return switch (value) {
      'all' => PlaylistSuggestScope.all,
      'local' => PlaylistSuggestScope.local,
      'qobuz' => PlaylistSuggestScope.qobuz,
      _ => null,
    };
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

enum RadioSeedKind {
  track,
  album,
  artist;

  static RadioSeedKind fromJson(String? value) {
    return switch (value) {
      'album' => RadioSeedKind.album,
      'artist' => RadioSeedKind.artist,
      _ => RadioSeedKind.track,
    };
  }

  /// User-facing name matching `radioKindLabel` in
  /// `web/src/components/RadioButton.tsx` ("Song Radio" for tracks).
  String get label {
    return switch (this) {
      RadioSeedKind.album => 'Album Radio',
      RadioSeedKind.artist => 'Artist Radio',
      RadioSeedKind.track => 'Song Radio',
    };
  }
}

/// Loading key for a radio trigger. [keySuffix] distinguishes a shelf-scoped
/// station (e.g. Album Radio seeded from Suggested Albums) from the plain
/// button for the same seed; an empty suffix is treated as none.
String radioSeedKey(RadioSeedKind kind, String id, {String? keySuffix}) {
  final suffix = (keySuffix == null || keySuffix.isEmpty) ? '' : ':$keySuffix';
  return '${kind.name}:$id$suffix';
}

enum RadioScope { all, local }

enum SimilarMode {
  personalized,
  smart,
  qobuz;

  static SimilarMode? tryFromJson(String? value) {
    return switch (value) {
      'personalized' => SimilarMode.personalized,
      'smart' => SimilarMode.smart,
      'qobuz' => SimilarMode.qobuz,
      _ => null,
    };
  }
}

enum RecommendBundleVariant {
  mini,
  lite,
  full;

  static RecommendBundleVariant fromJson(String? value) {
    return switch (value) {
      'mini' => RecommendBundleVariant.mini,
      'full' => RecommendBundleVariant.full,
      _ => RecommendBundleVariant.lite,
    };
  }
}
