import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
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

    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
      icon: const Icon(
        LucideIcons.ellipsisVertical,
        size: 16,
        color: TacetColors.mutedForeground,
      ),
      color: TacetColors.popover,
      onSelected: (action) {
        switch (action) {
          case 'play':
            onPlay();
          case 'radio':
            triggerRadioStation(
              ref,
              kind: RadioSeedKind.track,
              id: track.id,
              fallbackLabel: track.title,
            );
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
      itemBuilder: (_) => [
        PopupMenuItem(value: 'play', child: Text(playLabel)),
        const PopupMenuItem(value: 'radio', child: Text('Start Song Radio')),
        const PopupMenuItem(value: 'next', child: Text('Play Next')),
        const PopupMenuItem(value: 'end', child: Text('Append to Queue')),
        const PopupMenuItem(value: 'playlist', child: Text('Add to Playlist')),
        if (onAddToLibrary != null)
          const PopupMenuItem(
            value: 'add',
            child: Text('Add Track to Library'),
          ),
        if (onOpenAlbum != null)
          const PopupMenuItem(value: 'album', child: Text('Go to Album')),
        if (onOpenArtist != null)
          const PopupMenuItem(value: 'artist', child: Text('Go to Artist')),
      ],
    );
  }
}
