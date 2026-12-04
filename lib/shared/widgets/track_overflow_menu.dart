import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../ui/ui.dart';
import 'add_to_playlist_dialog.dart';

/// Shared overflow action menu for track rows across Album Detail, Artist
/// Detail, Songs, and Search.
class TrackOverflowMenu extends ConsumerWidget {
  const TrackOverflowMenu({
    super.key,
    required this.track,
    required this.onPlay,
    this.playLabel = 'Play now',
    this.onAddToLibrary,
    this.onOpenAlbum,
    this.onOpenArtist,
  });

  final Track track;
  final VoidCallback onPlay;
  final String playLabel;
  final VoidCallback? onAddToLibrary;
  final VoidCallback? onOpenAlbum;
  final VoidCallback? onOpenArtist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(tacetSessionProvider.notifier);

    return TacetMenu<String>(
      semanticLabel: 'More actions for ${track.title}',
      onSelected: (action) {
        switch (action) {
          case 'play':
            onPlay();
          case 'radio':
            triggerRadioStation(ref, kind: RadioSeedKind.track, id: track.id);
          case 'next':
            notifier.addSource(
              TracksQueueSource([track.id]),
              position: QueuePosition.next,
            );
          case 'end':
            notifier.addSource(
              TracksQueueSource([track.id]),
              position: QueuePosition.end,
            );
          case 'playlist':
            showAddToPlaylistDialog(
              context,
              tracks: [PlaylistTrackInput.fromTrack(track)],
            );
          case 'add':
            onAddToLibrary?.call();
          case 'album':
            onOpenAlbum?.call();
          case 'artist':
            onOpenArtist?.call();
        }
      },
      items: [
        RemixMenuItem(value: 'play', label: playLabel),
        const RemixMenuItem(value: 'radio', label: 'Start Song Radio'),
        const RemixMenuItem(value: 'next', label: 'Play Next'),
        const RemixMenuItem(value: 'end', label: 'Append to Queue'),
        const RemixMenuItem(value: 'playlist', label: 'Add to Playlist'),
        if (onAddToLibrary != null)
          const RemixMenuItem(value: 'add', label: 'Add Track to Library'),
        if (onOpenAlbum != null)
          const RemixMenuItem(value: 'album', label: 'Go to Album'),
        if (onOpenArtist != null)
          const RemixMenuItem(value: 'artist', label: 'Go to Artist'),
      ],
    );
  }
}
