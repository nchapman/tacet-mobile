import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/swr_cache.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../ui/ui.dart';
import 'playlist_artwork.dart';

/// Opens the Add-to-Playlist dialog, mirroring
/// `web/src/components/playlists/AddToPlaylistContext.tsx`: pick an existing
/// editable playlist, or type a new name (optionally synced to Qobuz) and
/// create it with the tracks in one step. Returns the chosen playlist id.
Future<String?> showAddToPlaylistDialog(
  BuildContext context, {
  required List<PlaylistTrackInput> tracks,

  /// Dialog heading; defaults to web's "Add to Playlist".
  String? title,

  /// Prefill for the new-playlist name (web's `defaultName`, e.g. an album).
  String? defaultName,
  void Function(String playlistId)? onDone,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => AddToPlaylistDialog(
      tracks: tracks,
      title: title,
      defaultName: defaultName,
      onDone: onDone,
    ),
  );
}

class AddToPlaylistDialog extends ConsumerStatefulWidget {
  const AddToPlaylistDialog({
    super.key,
    required this.tracks,
    this.title,
    this.defaultName,
    this.onDone,
  });

  final List<PlaylistTrackInput> tracks;
  final String? title;
  final String? defaultName;
  final void Function(String playlistId)? onDone;

  @override
  ConsumerState<AddToPlaylistDialog> createState() =>
      _AddToPlaylistDialogState();
}

class _AddToPlaylistDialogState extends ConsumerState<AddToPlaylistDialog> {
  late final _nameController = TextEditingController(text: widget.defaultName);
  bool _syncToQobuz = false;
  String? _busyId;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _canCreate =>
      _nameController.text.trim().isNotEmpty && _busyId == null;

  void _toast(String title, [String? detail]) {
    ref.read(tacetToastProvider.notifier).show(title, detail: detail);
  }

  /// Web: `invalidateQueries({ queryKey: queryKeys.playlists.all })` after a
  /// create/add so the picker and the Playlists screen pick up the change.
  void _invalidateCaches() {
    ref
        .read(tacetClientProvider)
        ?.cache
        .invalidateByPrefix('/api/v1/playlists');
    ref.invalidate(dialogPlaylistsProvider);
  }

  Future<void> _create() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _busyId != null) return;
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final qobuzConnected = ref.read(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    setState(() {
      _busyId = '__new__';
      _error = null;
    });
    try {
      final created = await client.createPlaylist(
        name: name,
        syncToQobuz: qobuzConnected && _syncToQobuz,
        tracks: widget.tracks,
      );
      if (!mounted) return;
      _invalidateCaches();
      if (widget.tracks.isNotEmpty) {
        _toast(
          'Saved to Playlist',
          '${formatCount(widget.tracks.length)} '
              '${widget.tracks.length == 1 ? 'track' : 'tracks'} · ${created.name}',
        );
      } else {
        _toast('Playlist Created', created.name);
      }
      Navigator.of(context).pop(created.id);
      widget.onDone?.call(created.id);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = _message(err);
        _busyId = null;
      });
    }
  }

  Future<void> _addToExisting(PlaylistSummary playlist) async {
    if (widget.tracks.isEmpty || _busyId != null) return;
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    setState(() {
      _busyId = playlist.id;
      _error = null;
    });
    try {
      final res = await client.addPlaylistTracks(
        playlist.id,
        tracks: widget.tracks,
        allowDuplicates: false,
      );
      if (!mounted) return;
      _invalidateCaches();
      final localOnly = res.localOnly ?? 0;
      if (res.added == 0) {
        _toast('Already in Playlist', playlist.name);
      } else if (res.skipped > 0 || localOnly > 0) {
        final notes = [
          if (res.skipped > 0) '${res.skipped} already there',
          if (localOnly > 0) '$localOnly local only',
        ];
        _toast(
          'Added to Playlist',
          '${res.added} added to ${playlist.name} (${notes.join(', ')})',
        );
      } else {
        _toast(
          'Added to Playlist',
          widget.tracks.length == 1
              ? playlist.name
              : '${res.added} tracks · ${playlist.name}',
        );
      }
      Navigator.of(context).pop(playlist.id);
      widget.onDone?.call(playlist.id);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = _message(err);
        _busyId = null;
      });
    }
  }

  /// User-facing message: prefer the server's message on [TacetApiException].
  static String _message(Object err) => switch (err) {
    TacetApiException(:final message) when message.isNotEmpty => message,
    _ => err.toString().replaceFirst(RegExp(r'^\w+\(.*?\): '), ''),
  };

  @override
  Widget build(BuildContext context) {
    final qobuzConnected = ref.watch(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    final playlistsAsync = ref.watch(dialogPlaylistsProvider);
    final playlists = playlistsAsync.value ?? const [];
    final editable = playlists
        .where((p) => !p.isReadOnly)
        .toList(growable: false);
    final trackCount = widget.tracks.length;

    // Block scrim/back dismissal while a create/add is in flight so a
    // mutation can't be orphaned mid-request.
    return PopScope(
      canPop: _busyId == null,
      child: TacetDialog(
        // Web: `req?.title ?? "Add to Playlist"`.
        title: widget.title ?? 'Add to Playlist',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                // Web's DialogDescription.
                trackCount > 0
                    ? '$trackCount ${trackCount == 1 ? 'track' : 'tracks'} selected'
                    : 'Create a new playlist',
                style: const TextStyle(
                  fontSize: 12,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ),
            if (editable.isNotEmpty) ...[
              const Text(
                'Existing Playlists',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: TacetColors.mutedForeground,
                ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: editable.length,
                  itemBuilder: (context, i) {
                    final pl = editable[i];
                    final busy = _busyId == pl.id;
                    return TacetListRow(
                      leading: SizedBox(
                        width: 40,
                        height: 40,
                        child: PlaylistArtwork(playlist: pl, borderRadius: 8),
                      ),
                      trailing: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              '${pl.trackCount}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                      onTap: trackCount > 0 && _busyId == null
                          ? () => _addToExisting(pl)
                          : null,
                      child: Text(
                        pl.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    );
                  },
                ),
              ),
            ] else if (playlistsAsync.isLoading)
              const Text(
                'Loading playlists…',
                style: TextStyle(
                  fontSize: 13,
                  color: TacetColors.mutedForeground,
                ),
              )
            else
              const Text(
                'No playlists yet — name one above to create it.',
                style: TextStyle(
                  fontSize: 13,
                  color: TacetColors.mutedForeground,
                ),
              ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TacetTextField(
                    controller: _nameController,
                    autofocus: editable.isEmpty,
                    hintText: 'New playlist name…',
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _create(),
                  ),
                ),
                const SizedBox(width: 8),
                TacetButton.primary(
                  label: 'Create',
                  compact: true,
                  onPressed: _canCreate ? _create : null,
                ),
              ],
            ),
            if (qobuzConnected) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    LucideIcons.cloud,
                    size: 14,
                    color: TacetColors.mutedForeground,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Sync to Qobuz',
                      style: TextStyle(
                        fontSize: 12,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ),
                  TacetSwitch(
                    value: _syncToQobuz,
                    semanticLabel: 'Sync to Qobuz',
                    onChanged: (v) => setState(() => _syncToQobuz = v),
                  ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12,
                  color: TacetColors.destructive,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TacetButton.ghost(
            label: 'Cancel',
            compact: true,
            onPressed: _busyId == null
                ? () => Navigator.of(context).pop()
                : null,
          ),
        ],
      ),
    );
  }
}

/// Playlists for the dialog's picker. Lives here so this shared widget needs
/// only `core/`; it shares the SWR cache entry with the Playlists screen and
/// restarts on `playlists.updated` like every other playlist reader.
final dialogPlaylistsProvider =
    StreamProvider.autoDispose<List<PlaylistSummary>>((ref) {
      final client = ref.watch(tacetClientProvider);
      ref.watch(tacetSessionProvider.select((s) => s.playlistsRevision));
      if (client == null) return Stream.value(const <PlaylistSummary>[]);
      return swrLiveStream<List<PlaylistSummary>>((onRevalidated) async {
        final res = await client.listPlaylists(
          onRevalidated: (fresh) => onRevalidated(fresh.playlists),
        );
        return res.playlists;
      });
    });
