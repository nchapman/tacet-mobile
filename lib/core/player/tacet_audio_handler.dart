import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart' show PlayerMediaPayload;

/// Provider overridden in `main.dart` with the initialized [TacetAudioHandler].
/// Remains `null` in headless unit/widget tests where native platform channels
/// are not registered.
final audioHandlerProvider = Provider<TacetAudioHandler?>((ref) => null);

/// Bridges OS-level media controls (iOS Lock Screen / Control Center / AirPods,
/// Android Media Notification / Lock Screen / headset buttons) with the Tacet
/// on-device player and server zone transport API.
class TacetAudioHandler extends BaseAudioHandler with SeekHandler {
  Future<void> Function()? _onPlay;
  Future<void> Function()? _onPause;
  Future<void> Function()? _onStop;
  Future<void> Function()? _onSkipToNext;
  Future<void> Function()? _onSkipToPrevious;
  Future<void> Function(Duration position)? _onSeek;

  /// Binds OS media button callbacks to the active Tacet server zone.
  void bindTransport({
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function() onStop,
    required Future<void> Function() onSkipToNext,
    required Future<void> Function() onSkipToPrevious,
    required Future<void> Function(Duration position) onSeek,
  }) {
    _onPlay = onPlay;
    _onPause = onPause;
    _onStop = onStop;
    _onSkipToNext = onSkipToNext;
    _onSkipToPrevious = onSkipToPrevious;
    _onSeek = onSeek;
  }

  /// Clears bound transport callbacks and resets OS Now Playing metadata.
  void unbindTransport() {
    _onPlay = null;
    _onPause = null;
    _onStop = null;
    _onSkipToNext = null;
    _onSkipToPrevious = null;
    _onSeek = null;
    clearNowPlaying();
  }

  /// Updates OS Lock Screen / Media Notification metadata for the current track.
  void updateNowPlaying(
    PlayerMediaPayload? media, {
    required String Function(String url) resolveUrl,
  }) {
    if (media == null) {
      mediaItem.add(null);
      return;
    }

    Uri? artUri;
    final rawArt = media.artworkUrl;
    if (rawArt != null && rawArt.isNotEmpty) {
      final resolved = resolveUrl(rawArt);
      artUri = Uri.tryParse(resolved);
    }

    mediaItem.add(
      MediaItem(
        id: media.id.isNotEmpty ? media.id : media.url,
        title: media.title.isNotEmpty ? media.title : 'Unknown Track',
        artist: media.artist.isNotEmpty ? media.artist : null,
        album: media.album.isNotEmpty ? media.album : null,
        duration: media.durationSec > 0
            ? Duration(milliseconds: (media.durationSec * 1000).round())
            : null,
        artUri: artUri,
      ),
    );
  }

  /// Updates OS playback state, scrubber position, and transport controls.
  void updateTransportState({
    required bool playing,
    required AudioProcessingState processingState,
    required Duration position,
    bool seekable = true,
  }) {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        // Only `seek` is handled below; advertising seekForward/seekBackward
        // would hand the lockscreen buttons that do nothing.
        systemActions: {if (seekable) MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: position,
        speed: playing ? 1.0 : 0.0,
      ),
    );
  }

  /// Clears OS media notification / Now Playing card when stopped or disabled.
  void clearNowPlaying() {
    mediaItem.add(null);
    playbackState.add(
      PlaybackState(
        controls: const [],
        processingState: AudioProcessingState.idle,
        playing: false,
        updatePosition: Duration.zero,
      ),
    );
  }

  @override
  Future<void> play() async => _onPlay?.call();

  @override
  Future<void> pause() async => _onPause?.call();

  @override
  Future<void> stop() async {
    await _onStop?.call();
    clearNowPlaying();
  }

  @override
  Future<void> skipToNext() async => _onSkipToNext?.call();

  @override
  Future<void> skipToPrevious() async => _onSkipToPrevious?.call();

  @override
  Future<void> seek(Duration position) async => _onSeek?.call(position);
}
