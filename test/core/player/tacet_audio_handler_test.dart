import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';
import 'package:tacet_mobile/core/player/tacet_audio_handler.dart';

void main() {
  test('updates mediaItem and playbackState for Now Playing metadata', () {
    final handler = TacetAudioHandler();

    handler.updateNowPlaying(
      const PlayerMediaPayload(
        id: 't1',
        url: '/media/local/t1.flac',
        title: 'Daydreaming',
        artist: 'Radiohead',
        album: 'A Moon Shaped Pool',
        mime: 'audio/flac',
        durationSec: 384,
        seekable: true,
        transcoded: false,
        artworkUrl: '/media/art/local:a1',
      ),
      resolveUrl: (u) => 'http://192.168.1.10:4320$u',
    );

    final item = handler.mediaItem.value;
    expect(item, isNotNull);
    expect(item!.title, 'Daydreaming');
    expect(item.artist, 'Radiohead');
    expect(item.album, 'A Moon Shaped Pool');
    expect(item.duration, const Duration(seconds: 384));
    expect(
      item.artUri,
      Uri.parse('http://192.168.1.10:4320/media/art/local:a1'),
    );

    handler.updateTransportState(
      playing: true,
      processingState: AudioProcessingState.ready,
      position: const Duration(seconds: 42),
    );

    final state = handler.playbackState.value;
    expect(state.playing, isTrue);
    expect(state.processingState, AudioProcessingState.ready);
    expect(state.updatePosition, const Duration(seconds: 42));
    expect(state.controls, [
      MediaControl.skipToPrevious,
      MediaControl.pause,
      MediaControl.skipToNext,
    ]);
    // Only actions the handler implements are advertised to the lockscreen.
    expect(state.systemActions, {MediaAction.seek});

    handler.updateTransportState(
      playing: true,
      processingState: AudioProcessingState.ready,
      position: const Duration(seconds: 42),
      seekable: false,
    );
    expect(handler.playbackState.value.systemActions, isEmpty);

    handler.clearNowPlaying();
    expect(handler.mediaItem.value, isNull);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
  });

  test('delegates OS media actions to bound transport callbacks', () async {
    final handler = TacetAudioHandler();
    final events = <String>[];

    handler.bindTransport(
      onPlay: () async => events.add('play'),
      onPause: () async => events.add('pause'),
      onStop: () async => events.add('stop'),
      onSkipToNext: () async => events.add('next'),
      onSkipToPrevious: () async => events.add('prev'),
      onSeek: (pos) async => events.add('seek:${pos.inSeconds}'),
    );

    await handler.play();
    await handler.pause();
    await handler.skipToNext();
    await handler.skipToPrevious();
    await handler.seek(const Duration(seconds: 90));
    await handler.stop();

    expect(events, ['play', 'pause', 'next', 'prev', 'seek:90', 'stop']);
  });
}
