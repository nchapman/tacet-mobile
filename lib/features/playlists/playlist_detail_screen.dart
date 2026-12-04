import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/playlist_artwork.dart';
import '../../shared/widgets/scroll_settle_listener.dart';
import '../../shared/widgets/track_overflow_menu.dart';
import 'playlist_providers.dart';

/// Single playlist, porting `web/src/components/PlaylistView.tsx`: hero with
/// Play / Play Next / Add to queue / Duplicate / Qobuz-sync toggle / Edit /
/// Delete, an editable name + description, reorderable track list with
/// not-synced and Qobuz badges, and a "Recommended Songs" section with
/// All/Local/Qobuz scope and Refresh.
class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

enum _SyncConfirm { enable, disable }

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  bool _editing = false;
  bool _saving = false;
  bool _confirmDelete = false;
  _SyncConfirm? _confirmSync;
  String? _busyItemId;
  String? _addingTrackId;

  late final TextEditingController _nameController;
  late final TextEditingController _descController;

  /// `null` = follow web's default (local playlists → `local`, Qobuz →
  /// `qobuz`); otherwise the user's explicit All/Local/Qobuz choice.
  PlaylistSuggestScope? _scope;
  List<String> _refreshExclude = const [];
  int _refreshNonce = 0;
  // Last batch rendered by the Recommended Songs section; Refresh excludes
  // exactly these ids (web reads `suggestionsData` at click time).
  List<Track> _lastShownSuggestions = const [];
  Set<String> _dismissedSuggestions = {};

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _descController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _toast(String title, [String? detail]) {
    ref.read(tacetToastProvider.notifier).show(title, detail: detail);
  }

  /// User-facing message: `TacetApiException` carries the server's message;
  /// anything else is stripped of its Dart `Type(...)` wrapper.
  static String _message(Object err) => switch (err) {
    TacetApiException(:final message) when message.isNotEmpty => message,
    _ => err.toString().replaceFirst(RegExp(r'^\w+\(.*?\): '), ''),
  };

  PlaylistMutations get _mutations => ref.read(playlistMutationsProvider);

  bool get _qobuzConnected => ref.read(
    tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
  );

  // --- Meta (name / description) -------------------------------------------

  void _beginEdit(PlaylistDetail pl) {
    _nameController.text = pl.summary.name;
    _descController.text = pl.summary.description ?? '';
    setState(() => _editing = true);
  }

  Future<void> _saveMeta(PlaylistDetail pl) async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await _mutations.updatePlaylist(
        pl.id,
        name: name,
        description: _descController.text.trim(),
      );
      if (!mounted) return;
      _toast('Playlist Updated', updated.name);
      setState(() => _editing = false);
    } catch (err) {
      if (!mounted) return;
      _toast('Update Failed', _message(err));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- Qobuz sync ------------------------------------------------------------

  Future<void> _toggleQobuzSync(PlaylistDetail pl, bool enable) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _mutations.updatePlaylist(pl.id, syncToQobuz: enable);
      if (!mounted) return;
      _toast(
        enable ? 'Synced to Qobuz' : 'Qobuz Sync Turned Off',
        enable ? pl.name : '${pl.name} kept locally',
      );
      setState(() => _confirmSync = null);
    } catch (err) {
      if (!mounted) return;
      _toast('Update Failed', _message(err));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- Duplicate -------------------------------------------------------------

  Future<void> _openDuplicate(PlaylistDetail pl) async {
    final result = await showDialog<({String name, bool sync})>(
      context: context,
      builder: (_) =>
          _DuplicateDialog(playlist: pl, qobuzConnected: _qobuzConnected),
    );
    if (result == null || !mounted) return;
    final (:name, :sync) = result;
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final copy = await _mutations.copyPlaylist(
        pl.id,
        name: name,
        syncToQobuz: _qobuzConnected && sync,
      );
      _toast(
        copy.summary.source == 'qobuz'
            ? 'Duplicated to Qobuz'
            : 'Playlist Duplicated',
        copy.name,
      );
      if (!mounted) return;
      context.pushReplacement(playlistPath(copy.id));
    } catch (err) {
      if (!mounted) return;
      _toast('Duplicate Failed', _message(err));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  // --- Delete ----------------------------------------------------------------

  Future<void> _delete(PlaylistDetail pl) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _mutations.deletePlaylist(pl.id);
      if (!mounted) return;
      _toast('Playlist Deleted', pl.name);
      context.pop();
    } catch (err) {
      if (!mounted) return;
      _toast('Delete Failed', _message(err));
      setState(() => _saving = false);
    }
  }

  // --- Tracks ----------------------------------------------------------------

  Future<void> _move(
    PlaylistDetail pl,
    PlaylistItem item,
    int toPosition,
  ) async {
    if (_busyItemId != null) return;
    setState(() => _busyItemId = item.id);
    try {
      await _mutations.moveTrack(pl.id, item.id, toPosition, previous: pl);
    } catch (err) {
      if (!mounted) return;
      _toast('Reorder Failed', _message(err));
    } finally {
      if (mounted) setState(() => _busyItemId = null);
    }
  }

  Future<void> _remove(PlaylistDetail pl, PlaylistItem item) async {
    if (_busyItemId != null) return;
    setState(() => _busyItemId = item.id);
    try {
      await _mutations.removeTrack(pl.id, item.id, previous: pl);
      if (!mounted) return;
      _toast('Removed from Playlist', item.track.title);
    } catch (err) {
      if (!mounted) return;
      _toast('Remove Failed', _message(err));
    } finally {
      if (mounted) setState(() => _busyItemId = null);
    }
  }

  // --- Recommended Songs -------------------------------------------------------

  /// Web's `handleRefreshSuggestions`: exclude the ids just shown (capped at
  /// 60) so Refresh surfaces a new batch; when the pool is exhausted cycle
  /// back to fresh recommendations.
  void _refreshSuggestions(List<Track> shown) {
    final shownIds = shown.map((t) => t.id).toList(growable: false);
    setState(() {
      _dismissedSuggestions = {};
      if (shownIds.isEmpty && _refreshExclude.isNotEmpty) {
        _refreshExclude = const [];
      } else if (shownIds.isNotEmpty) {
        final merged = {
          ..._refreshExclude,
          ...shownIds,
        }.toList(growable: false);
        // Server caps `exclude` at 60 ids; keep the most recent.
        _refreshExclude = merged.length > 60
            ? merged.sublist(merged.length - 60)
            : merged;
      }
      _refreshNonce++;
    });
  }

  Future<void> _addSuggested(PlaylistDetail pl, Track track) async {
    if (_addingTrackId != null || _busyItemId != null || _saving) return;
    setState(() => _addingTrackId = track.id);
    try {
      final res = await _mutations.addTracks(
        pl.id,
        tracks: [PlaylistTrackInput.fromTrack(track)],
        allowDuplicates: false,
      );
      if (!mounted) return;
      setState(
        () => _dismissedSuggestions = {..._dismissedSuggestions, track.id},
      );
      if (res.added > 0) {
        _toast(
          'Added to Playlist',
          res.localOnly != null && res.localOnly! > 0
              ? '${track.title} (local only)'
              : track.title,
        );
      }
    } catch (err) {
      if (!mounted) return;
      _toast('Add Failed', _message(err));
    } finally {
      if (mounted) setState(() => _addingTrackId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final qobuzConnected = ref.watch(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    final detailAsync = ref.watch(
      playlistDetailProvider((
        playlistId: widget.playlistId,
        forceRefresh: false,
      )),
    );
    final pl = detailAsync.value;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _DetailHeader(
            title: pl?.name ?? 'Playlist',
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(playlistsRoutePath),
          ),
          Expanded(
            child: pl == null
                ? (detailAsync.hasError
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Failed to load playlist: ${detailAsync.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: TacetColors.destructive,
                              ),
                            ),
                          ),
                        )
                      : const Center(child: CircularProgressIndicator()))
                : RefreshIndicator(
                    onRefresh: () async {
                      // Evict the cached copy, then re-read the instance this
                      // screen watches so the spinner closes on real data.
                      ref
                          .read(tacetClientProvider)
                          ?.cache
                          .invalidateByPrefix('/api/v1/playlists');
                      final key = playlistDetailProvider((
                        playlistId: pl.id,
                        forceRefresh: false,
                      ));
                      ref.invalidate(key);
                      // A failed re-read surfaces through the provider's
                      // error state above; don't let it escape the refresh.
                      try {
                        await ref.read(key.future);
                      } catch (_) {}
                    },
                    child: ScrollSettleListener(
                      onSettled: (_) {},
                      child: CustomScrollView(
                        // Pull-to-refresh must work on a short playlist too.
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
                            sliver: SliverMainAxisGroup(
                              slivers: [
                                SliverToBoxAdapter(
                                  child: _Hero(
                                    pl: pl,
                                    qobuzConnected: qobuzConnected,
                                    editing: _editing,
                                    saving: _saving,
                                    confirmSync: _confirmSync,
                                    confirmDelete: _confirmDelete,
                                    nameController: _nameController,
                                    descController: _descController,
                                    onPlay: () => ref
                                        .read(tacetSessionProvider.notifier)
                                        .playSource(PlaylistQueueSource(pl.id)),
                                    onPlayNext: () => ref
                                        .read(tacetSessionProvider.notifier)
                                        .addSource(
                                          PlaylistQueueSource(pl.id),
                                          position: QueuePosition.next,
                                        ),
                                    onAddToQueue: () => ref
                                        .read(tacetSessionProvider.notifier)
                                        .addSource(PlaylistQueueSource(pl.id)),
                                    onDuplicate: () => _openDuplicate(pl),
                                    onRequestSync: (enable) => setState(
                                      () => _confirmSync = enable
                                          ? _SyncConfirm.enable
                                          : _SyncConfirm.disable,
                                    ),
                                    onCancelSync: () =>
                                        setState(() => _confirmSync = null),
                                    onConfirmSync: () => _toggleQobuzSync(
                                      pl,
                                      _confirmSync == _SyncConfirm.enable,
                                    ),
                                    onEdit: () => _beginEdit(pl),
                                    onSave: () => _saveMeta(pl),
                                    onCancelEdit: () =>
                                        setState(() => _editing = false),
                                    onRequestDelete: () =>
                                        setState(() => _confirmDelete = true),
                                    onCancelDelete: () =>
                                        setState(() => _confirmDelete = false),
                                    onConfirmDelete: () => _delete(pl),
                                  ),
                                ),
                                const SliverToBoxAdapter(
                                  child: SizedBox(height: 22),
                                ),
                                ..._trackSlivers(
                                  pl: pl,
                                  busyItemId: _busyItemId,
                                  onMove: (item, to) => _move(pl, item, to),
                                  onRemove: (item) => _remove(pl, item),
                                ),
                                if (!pl.isReadOnly && pl.items.isNotEmpty) ...[
                                  const SliverToBoxAdapter(
                                    child: SizedBox(height: 26),
                                  ),
                                  SliverToBoxAdapter(
                                    child: _RecommendedSongs(
                                      pl: pl,
                                      qobuzConnected: qobuzConnected,
                                      scope: _scope,
                                      exclude: _refreshExclude,
                                      nonce: _refreshNonce,
                                      dismissed: _dismissedSuggestions,
                                      addingTrackId: _addingTrackId,
                                      busy: _busyItemId != null || _saving,
                                      onScope: (s) => setState(() {
                                        _scope = s;
                                        // Scope change resets the batch (web's
                                        // useEffect on effectiveSuggestScope).
                                        _dismissedSuggestions = {};
                                        _refreshExclude = const [];
                                        _refreshNonce = 0;
                                      }),
                                      onShownChanged: (tracks) =>
                                          _lastShownSuggestions = tracks,
                                      onRefresh: () => _refreshSuggestions(
                                        _lastShownSuggestions,
                                      ),
                                      onAdd: (t) => _addSuggested(pl, t),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Hero
// -----------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  const _Hero({
    required this.pl,
    required this.qobuzConnected,
    required this.editing,
    required this.saving,
    required this.confirmSync,
    required this.confirmDelete,
    required this.nameController,
    required this.descController,
    required this.onPlay,
    required this.onPlayNext,
    required this.onAddToQueue,
    required this.onDuplicate,
    required this.onRequestSync,
    required this.onCancelSync,
    required this.onConfirmSync,
    required this.onEdit,
    required this.onSave,
    required this.onCancelEdit,
    required this.onRequestDelete,
    required this.onCancelDelete,
    required this.onConfirmDelete,
  });

  final PlaylistDetail pl;
  final bool qobuzConnected;
  final bool editing;
  final bool saving;
  final _SyncConfirm? confirmSync;
  final bool confirmDelete;
  final TextEditingController nameController;
  final TextEditingController descController;
  final VoidCallback onPlay;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;
  final VoidCallback onDuplicate;
  final void Function(bool enable) onRequestSync;
  final VoidCallback onCancelSync;
  final VoidCallback onConfirmSync;
  final VoidCallback onEdit;
  final VoidCallback onSave;
  final VoidCallback onCancelEdit;
  final VoidCallback onRequestDelete;
  final VoidCallback onCancelDelete;
  final VoidCallback onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final s = pl.summary;
    final durationLabel = s.durationSec > 0
        ? formatTotalDuration(s.durationSec)
        : null;
    final meta = StringBuffer(
      '${formatCount(s.trackCount)} ${s.trackCount == 1 ? 'track' : 'tracks'}',
    );
    if (durationLabel != null) meta.write(' · $durationLabel');
    // Web gates Play / Play Next / Add to queue on `playableCount`.
    final playableCount = pl.items.where((i) => i.available).length;
    final busy = saving || playableCount == 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 160,
              height: 160,
              child: PlaylistArtwork(playlist: s, iconSize: 44),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (editing)
                    _MetaForm(
                      nameController: nameController,
                      descController: descController,
                      saving: saving,
                      onSave: onSave,
                      onCancel: onCancelEdit,
                    )
                  else ...[
                    Text(
                      s.isQobuz
                          ? (s.isReadOnly
                                ? 'Qobuz Playlist · Read-only'
                                : 'Qobuz Playlist')
                          : 'Playlist',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.toString(),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                    if (s.description?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 6),
                      Text(
                        s.description!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: TacetColors.mutedForeground,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
        if (!editing) ...[
          const SizedBox(height: 16),
          // Web (`PlaylistView.tsx`): Play is the only labelled pill; Play
          // Next → Add to Queue → Duplicate → Sync → Edit → Delete are
          // 36px circles, with inline confirms replacing the circle.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TacetButton.primary(
                label: 'Play',
                leadingIcon: LucideIcons.play,
                pill: true,
                enabled: !busy,
                onPressed: onPlay,
              ),
              TacetIconButton.subtle(
                icon: LucideIcons.skipForward,
                semanticLabel: 'Play next',
                enabled: !busy,
                onPressed: onPlayNext,
              ),
              TacetIconButton.subtle(
                icon: LucideIcons.listPlus,
                semanticLabel: 'Add to queue',
                enabled: !busy,
                onPressed: onAddToQueue,
              ),
              TacetIconButton.subtle(
                icon: LucideIcons.copy,
                semanticLabel: 'Duplicate playlist',
                enabled: !saving,
                onPressed: onDuplicate,
              ),
              if (s.isReadOnly && s.isQobuz)
                const _StatusCircle(
                  icon: LucideIcons.cloud,
                  semanticLabel: 'Synced from Qobuz (read-only)',
                ),
              if (!s.isReadOnly && qobuzConnected)
                if (confirmSync != null)
                  _InlineConfirm(
                    message: confirmSync == _SyncConfirm.enable
                        ? 'Sync this playlist to Qobuz?'
                        : 'Remove from Qobuz & keep locally?',
                    confirmLabel: confirmSync == _SyncConfirm.enable
                        ? 'Sync'
                        : 'Yes',
                    confirmSemanticLabel: 'Confirm',
                    cancelSemanticLabel: confirmSync == _SyncConfirm.enable
                        ? 'Cancel syncing to Qobuz'
                        : 'Cancel turning off Qobuz sync',
                    onConfirm: onConfirmSync,
                    onCancel: onCancelSync,
                  )
                else
                  TacetIconButton.subtle(
                    // Web: Cloud when synced, CloudOff (muted) when local.
                    icon: s.isQobuz ? LucideIcons.cloud : LucideIcons.cloudOff,
                    semanticLabel: 'Sync to Qobuz',
                    iconColor: s.isQobuz ? null : TacetColors.mutedForeground,
                    loading: saving,
                    onPressed: () => onRequestSync(!s.isQobuz),
                  ),
              if (confirmDelete)
                _InlineConfirm(
                  message: 'Delete?',
                  confirmLabel: 'Yes',
                  confirmSemanticLabel: 'Delete playlist',
                  cancelSemanticLabel: 'Cancel delete',
                  destructive: true,
                  onConfirm: onConfirmDelete,
                  onCancel: onCancelDelete,
                )
              else if (!s.isReadOnly) ...[
                TacetIconButton.subtle(
                  icon: LucideIcons.pencil,
                  semanticLabel: 'Edit playlist',
                  enabled: !saving,
                  onPressed: onEdit,
                ),
                TacetIconButton.subtle(
                  icon: LucideIcons.trash2,
                  semanticLabel: 'Delete playlist',
                  onPressed: onRequestDelete,
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _MetaForm extends StatelessWidget {
  const _MetaForm({
    required this.nameController,
    required this.descController,
    required this.saving,
    required this.onSave,
    required this.onCancel,
  });

  final TextEditingController nameController;
  final TextEditingController descController;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TacetTextField(
          controller: nameController,
          autofocus: true,
          hintText: 'Playlist name',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onSave(),
        ),
        const SizedBox(height: 8),
        TacetTextField(
          controller: descController,
          hintText: 'Add an optional description…',
          maxLines: 3,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            TacetButton.primary(
              label: 'Save',
              compact: true,
              loading: saving,
              onPressed: onSave,
            ),
            const SizedBox(width: 8),
            TacetButton.ghost(
              label: 'Cancel',
              compact: true,
              onPressed: onCancel,
            ),
          ],
        ),
      ],
    );
  }
}

class _InlineConfirm extends StatelessWidget {
  const _InlineConfirm({
    required this.message,
    required this.confirmLabel,
    required this.confirmSemanticLabel,
    required this.cancelSemanticLabel,
    required this.onConfirm,
    required this.onCancel,
    this.destructive = false,
  });

  final String message;
  final String confirmLabel;
  final String confirmSemanticLabel;
  final String cancelSemanticLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: destructive
            ? TacetColors.destructive.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: TextStyle(
              fontSize: 12,
              color: destructive
                  ? const Color(0xFFFECACA)
                  : TacetColors.foreground,
            ),
          ),
          const SizedBox(width: 8),
          // Clean labelled node (web's aria-label on the confirm button);
          // the button's own "Sync"/"Delete" text is excluded so screen
          // readers hear the full action.
          Semantics(
            container: true,
            button: true,
            label: confirmSemanticLabel,
            excludeSemantics: true,
            child: TacetButton.primary(
              label: confirmLabel,
              compact: true,
              onPressed: onConfirm,
            ),
          ),
          const SizedBox(width: 4),
          TacetIconButton.ghost(
            icon: LucideIcons.x,
            semanticLabel: cancelSemanticLabel,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Track list
// -----------------------------------------------------------------------------

/// The playlist's tracks as lazily built slivers: a 1,000-track playlist
/// should not lay out every row up front. Keys follow item ids so a reorder
/// keeps each row's state (see `findChildIndexCallback`).
List<Widget> _trackSlivers({
  required PlaylistDetail pl,
  required String? busyItemId,
  required void Function(PlaylistItem item, int toPosition) onMove,
  required void Function(PlaylistItem item) onRemove,
}) {
  if (pl.items.isEmpty) {
    return const [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Center(
            child: Text(
              'This playlist is empty',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: TacetColors.mutedForeground,
              ),
            ),
          ),
        ),
      ),
    ];
  }
  final items = pl.items;
  return [
    SliverList.builder(
      itemCount: items.length,
      // Null tells the sliver a keyed row is gone (a removal), so its element
      // is dropped instead of being re-bound to a neighbour.
      findChildIndexCallback: (key) {
        final index = items.indexWhere(
          (item) => item.id == (key as ValueKey<String>).value,
        );
        return index == -1 ? null : index;
      },
      itemBuilder: (context, i) => _PlaylistTrackRow(
        key: ValueKey(items[i].id),
        pl: pl,
        item: items[i],
        index: i,
        count: items.length,
        busy: busyItemId != null,
        isBusyItem: busyItemId == items[i].id,
        onMove: onMove,
        onRemove: onRemove,
      ),
    ),
  ];
}

class _PlaylistTrackRow extends ConsumerWidget {
  const _PlaylistTrackRow({
    super.key,
    required this.pl,
    required this.item,
    required this.index,
    required this.count,
    required this.busy,
    required this.isBusyItem,
    required this.onMove,
    required this.onRemove,
  });

  final PlaylistDetail pl;
  final PlaylistItem item;
  final int index;
  final int count;
  final bool busy;
  final bool isBusyItem;
  final void Function(PlaylistItem item, int toPosition) onMove;
  final void Function(PlaylistItem item) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowState = ref.watch(
      tacetSessionProvider.select((s) {
        final isCurrent = s.activeZone?.currentTrack?.id == item.track.id;
        return (
          isCurrent: isCurrent,
          isPlaying: isCurrent && s.activeZone?.state == PlaybackState.playing,
        );
      }),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
    final track = item.track;

    return TacetListRow(
      selected: rowState.isCurrent,
      horizontalPadding: 10,
      // Web: unavailable rows are dimmed and do not play.
      onTap: item.available
          ? () => notifier.playSource(
              PlaylistQueueSource(pl.id),
              startIndex: index,
            )
          : null,
      leading: SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AlbumArt(artworkUrl: track.artworkUrl, borderRadius: 6),
            if (rowState.isCurrent)
              ColoredBox(
                color: Colors.black.withValues(alpha: 0.45),
                child: Center(
                  child: rowState.isPlaying
                      ? const PlayingBars(height: 12)
                      : const Icon(
                          LucideIcons.play,
                          size: 14,
                          color: TacetColors.emerald,
                        ),
                ),
              ),
          ],
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatDuration(track.durationSec),
            style: const TextStyle(
              fontSize: 12,
              color: TacetColors.subtleForeground,
            ),
          ),
          // Web's TrackRowActions (Play Next / Add to Queue / Song Radio /
          // Add to Playlist / Go to…) stay available on every row; editable
          // rows additionally get move/remove.
          if (item.available) ...[
            const SizedBox(width: 4),
            TrackOverflowMenu(
              track: track,
              onPlay: () => notifier.playSource(
                PlaylistQueueSource(pl.id),
                startIndex: index,
              ),
              playLabel: 'Play',
              onOpenAlbum: (track.albumId ?? '').isNotEmpty
                  ? () => context.push(
                      albumDetailPath(track.albumId!, from: pl.name),
                    )
                  : null,
              onOpenArtist: track.artist.isNotEmpty
                  ? () => context.push(
                      artistDetailPath(track.artist, from: pl.name),
                    )
                  : null,
            ),
          ],
          if (!pl.isReadOnly) ...[
            const SizedBox(width: 2),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TacetIconButton.ghost(
                  icon: LucideIcons.chevronUp,
                  size: 26,
                  iconSize: 13,
                  semanticLabel: 'Move ${track.title} up',
                  enabled: !busy && index > 0,
                  onPressed: () => onMove(item, index - 1),
                ),
                TacetIconButton.ghost(
                  icon: LucideIcons.chevronDown,
                  size: 26,
                  iconSize: 13,
                  semanticLabel: 'Move ${track.title} down',
                  enabled: !busy && index < count - 1,
                  onPressed: () => onMove(item, index + 1),
                ),
              ],
            ),
            TacetIconButton.ghost(
              icon: LucideIcons.x,
              size: 30,
              iconSize: 14,
              semanticLabel: 'Remove ${track.title} from playlist',
              enabled: !busy,
              onPressed: () => onRemove(item),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: rowState.isCurrent
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: !item.available
                        ? TacetColors.mutedForeground
                        : (rowState.isCurrent
                              ? TacetColors.emerald
                              : TacetColors.foreground),
                  ),
                ),
              ),
              if (!item.available) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Unavailable',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ),
              ],
              if (item.notSynced) ...[
                const SizedBox(width: 6),
                Semantics(
                  label: 'Local only, not synced to Qobuz',
                  container: true,
                  child: const Icon(
                    LucideIcons.cloudOff,
                    size: 13,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ] else if (track.source == 'qobuz') ...[
                const SizedBox(width: 6),
                Semantics(
                  label: 'Qobuz track',
                  container: true,
                  child: const Icon(
                    LucideIcons.cloud,
                    size: 13,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${track.artist} · ${track.album}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: TacetColors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Recommended Songs
// -----------------------------------------------------------------------------

class _RecommendedSongs extends ConsumerWidget {
  const _RecommendedSongs({
    required this.pl,
    required this.qobuzConnected,
    required this.scope,
    required this.exclude,
    required this.nonce,
    required this.dismissed,
    required this.addingTrackId,
    required this.busy,
    required this.onScope,
    required this.onShownChanged,
    required this.onRefresh,
    required this.onAdd,
  });

  final PlaylistDetail pl;
  final bool qobuzConnected;
  final PlaylistSuggestScope? scope;
  final List<String> exclude;
  final int nonce;
  final Set<String> dismissed;
  final String? addingTrackId;
  final bool busy;
  final ValueChanged<PlaylistSuggestScope> onScope;
  final ValueChanged<List<Track>> onShownChanged;
  final void Function() onRefresh;
  final void Function(Track track) onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Default scope mirrors web: local playlists → local, Qobuz → qobuz,
    // with All one tap away.
    // Web: `qobuzConnected ? (override ?? default-by-source) : 'local'`.
    final effectiveScope = qobuzConnected
        ? (scope ??
              (pl.summary.isQobuz
                  ? PlaylistSuggestScope.qobuz
                  : PlaylistSuggestScope.local))
        : PlaylistSuggestScope.local;
    // `nonce` is only a rebuild trigger; the exclude list is the real key.
    ref.watch(_nonceProvider(nonce));
    final existing = pl.items.map((i) => i.trackId).toSet();
    final key = (playlistId: pl.id, scope: effectiveScope, exclude: exclude);
    // Track the latest *loaded* batch (skipping in-flight refresh frames so a
    // tap during revalidation still excludes what the user sees).
    ref.listen<AsyncValue<PlaylistSuggestionsResponse>>(
      playlistSuggestionsProvider(key),
      (prev, next) {
        if (next.hasValue) onShownChanged(next.value!.tracks);
      },
    );
    final async = ref.watch(playlistSuggestionsProvider(key));
    if (async.hasValue) onShownChanged(async.value!.tracks);
    final shown = async.value?.tracks ?? const <Track>[];
    final visible = shown
        .where((t) => !existing.contains(t.id) && !dismissed.contains(t.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recommended Songs',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: TacetColors.foreground,
                ),
              ),
            ),
            if (qobuzConnected)
              _ScopePill(value: effectiveScope, onChanged: onScope),
            const SizedBox(width: 6),
            TacetIconButton.ghost(
              icon: LucideIcons.refreshCw,
              semanticLabel: 'Refresh recommended songs',
              enabled: !busy,
              // Read the batch shown *at tap time* (not a stale build value)
              // so Refresh excludes exactly what the user is looking at.
              onPressed: () {
                // Web's Refresh is react-query's `refetch()`: it re-requests
                // even when the exclude list (the family key) would stay the
                // same — retrying a failed load, or an empty batch with
                // nothing to exclude. A key change fetches on its own.
                if (shown.isEmpty && exclude.isEmpty) {
                  ref.invalidate(playlistSuggestionsProvider(key));
                }
                onRefresh();
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              async.isLoading
                  ? 'Finding songs that fit…'
                  : async.hasError
                  ? "Couldn't load recommendations — click Refresh to try again."
                  : effectiveScope == PlaylistSuggestScope.local &&
                        qobuzConnected
                  ? 'No more local matches — click Refresh or switch to All or Qobuz.'
                  : effectiveScope == PlaylistSuggestScope.qobuz
                  ? 'No more Qobuz matches — click Refresh or switch to All or Local.'
                  : 'No more recommendations in this batch — click Refresh for more.',
              style: const TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
              ),
            ),
          )
        else
          for (final tr in visible)
            _SuggestedRow(
              key: ValueKey(tr.id),
              track: tr,
              adding: addingTrackId == tr.id,
              enabled: !busy && addingTrackId == null,
              onAdd: () => onAdd(tr),
            ),
      ],
    );
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({required this.value, required this.onChanged});

  final PlaylistSuggestScope value;
  final ValueChanged<PlaylistSuggestScope> onChanged;

  static const _labels = <(PlaylistSuggestScope, String)>[
    (PlaylistSuggestScope.all, 'All'),
    (PlaylistSuggestScope.local, 'Local'),
    (PlaylistSuggestScope.qobuz, 'Qobuz'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (s, label) in _labels)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(s),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: s == value
                        ? TacetColors.foreground
                        : TacetColors.mutedForeground,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestedRow extends StatelessWidget {
  const _SuggestedRow({
    super.key,
    required this.track,
    required this.adding,
    required this.enabled,
    required this.onAdd,
  });

  final Track track;
  final bool adding;
  final bool enabled;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return TacetListRow(
      horizontalPadding: 10,
      leading: SizedBox(
        width: 36,
        height: 36,
        child: AlbumArt(artworkUrl: track.artworkUrl, borderRadius: 5),
      ),
      trailing: adding
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : TacetIconButton.ghost(
              icon: LucideIcons.plus,
              semanticLabel: 'Add ${track.title} to playlist',
              enabled: enabled,
              onPressed: onAdd,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            '${track.artist} · ${track.album}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: TacetColors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Small chrome helpers
// -----------------------------------------------------------------------------

/// Compact detail header: back button + title. The shell's page chrome owns
/// the outer padding on tablet; this just mirrors the web back-arrow title.
class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 20, 8),
      child: Row(
        children: [
          TacetIconButton.ghost(
            icon: LucideIcons.chevronLeft,
            semanticLabel: 'Back',
            onPressed: onBack,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: TacetColors.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tappable status pill (web's `<button className="rounded-full border …">`).
/// Read-only status circle (web's icon-only "Synced from Qobuz (read-only)"
/// span): same 36px circle as the subtle icon buttons, but not a button.
class _StatusCircle extends StatelessWidget {
  const _StatusCircle({required this.icon, required this.semanticLabel});
  final IconData icon;
  final String semanticLabel;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Icon(icon, size: 16, color: TacetColors.mutedForeground),
        ),
      ),
    );
  }
}

/// "Duplicate Playlist" dialog (web's `<Dialog>` with a name field and an
/// optional "Sync to Qobuz" switch).
class _DuplicateDialog extends ConsumerStatefulWidget {
  const _DuplicateDialog({
    required this.playlist,
    required this.qobuzConnected,
  });

  final PlaylistDetail playlist;
  final bool qobuzConnected;

  @override
  ConsumerState<_DuplicateDialog> createState() => _DuplicateDialogState();
}

class _DuplicateDialogState extends ConsumerState<_DuplicateDialog> {
  // Web: `name.slice(0, max(1, 160 - " (Copy)".length)) + " (Copy)"`.
  static const _suffix = ' (Copy)';
  late final TextEditingController _controller = TextEditingController(
    text:
        '${widget.playlist.name.substring(0, (widget.playlist.name.length).clamp(0, 160 - _suffix.length))}$_suffix',
  );
  // Web: `qobuzConnected && (source === "qobuz" || defaultSyncToQobuz)`.
  late bool _sync =
      widget.qobuzConnected && widget.playlist.summary.source == 'qobuz';

  bool get _canSubmit => _controller.text.trim().isNotEmpty;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.playlist.summary.trackCount;
    return TacetDialog(
      title: 'Duplicate Playlist',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${formatCount(count)} ${count == 1 ? 'track' : 'tracks'}',
              style: const TextStyle(
                fontSize: 12,
                color: TacetColors.mutedForeground,
              ),
            ),
          ),
          TacetTextField(
            controller: _controller,
            autofocus: true,
            hintText: 'Playlist name…',
            onChanged: (_) => setState(() {}),
            maxLength: 160,
            textInputAction: TextInputAction.done,
          ),
          if (widget.qobuzConnected) ...[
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
                Semantics(
                  label: 'Sync duplicate to Qobuz',
                  child: TacetSwitch(
                    value: _sync,
                    onChanged: (v) => setState(() => _sync = v),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TacetButton.ghost(
          label: 'Cancel',
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
        TacetButton.primary(
          label: 'Duplicate',
          compact: true,
          enabled: _canSubmit,
          onPressed: _canSubmit
              ? () =>
                    Navigator.of(context)
                        .pop((name: _controller.text.trim(), sync: _sync))
              : null,
        ),
      ],
    );
  }
}

/// Rebuild trigger for "Recommended Songs" Refresh (web's `refreshNonce`).
final _nonceProvider = Provider.autoDispose.family<int, int>((_, n) => n);
