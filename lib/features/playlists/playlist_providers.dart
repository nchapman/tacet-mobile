import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/api/tacet_client.dart';
import '../../core/cache/swr_cache.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';

/// Path helpers for the router.
const playlistsRoutePath = '/playlists';

String playlistPath(String playlistId) =>
    '/playlists/${Uri.encodeComponent(playlistId)}';

/// The user's playlists (local + synced Qobuz). Re-fetched whenever a
/// `playlists.updated` SSE event bumps [TacetSessionState.playlistsRevision]
/// (web's `invalidateQueries(playlists.list)`) or a mutation invalidates the
/// `/api/v1/playlists` cache prefix. Served stale-while-revalidate.
final playlistsProvider = StreamProvider.autoDispose<List<PlaylistSummary>>((
  ref,
) {
  final client = ref.watch(tacetClientProvider);
  ref.watch(tacetSessionProvider.select((s) => s.playlistsRevision));
  if (client == null) {
    return Stream.value(const <PlaylistSummary>[]);
  }
  return swrLiveStream<List<PlaylistSummary>>((onRevalidated) async {
    return client
        .listPlaylists(onRevalidated: (fresh) => onRevalidated(fresh.playlists))
        .then((res) => res.playlists);
  });
});

/// Detail query: [forceRefresh] bypasses the SWR cache for pull-to-refresh.
typedef PlaylistDetailQuery = ({String playlistId, bool forceRefresh});

/// One playlist's detail. Restarts on `playlists.updated` or when a local
/// mutation writes through [playlistDetailOverrides], so the screen live-swaps
/// without a loading flash (web's `setQueryData(detail)`).
final playlistDetailProvider = StreamProvider.autoDispose
    .family<PlaylistDetail, PlaylistDetailQuery>((ref, query) {
      final client = ref.watch(tacetClientProvider);
      ref.watch(tacetSessionProvider.select((s) => s.playlistsRevision));
      // A pending optimistic snapshot (mid-reorder, mid-remove) takes
      // precedence over the server copy until the mutation settles.
      final override = ref.watch(
        playlistDetailOverrides.select((o) => o[query.playlistId]),
      );
      if (override != null && override.confirmed) {
        // The server copy of a confirmed snapshot is already in the SWR cache,
        // so once this build has emitted it the override is dropped and the
        // next build streams the cache entry instead.
        Future<void>.microtask(() {
          if (ref.mounted) {
            ref.read(playlistDetailOverrides.notifier).clear(query.playlistId);
          }
        });
      } else if (override != null && !query.forceRefresh) {
        return Stream.value(override.detail);
      }
      if (client == null) {
        return Stream.value(
          override?.detail ??
              PlaylistDetail(
                summary: PlaylistSummary(
                  id: query.playlistId,
                  source: 'local',
                  isReadOnly: false,
                  name: '',
                  trackCount: 0,
                  durationSec: 0,
                  createdAt: '',
                  updatedAt: '',
                ),
                items: const [],
              ),
        );
      }
      return swrLiveStream<PlaylistDetail>(
        (onRevalidated) => client.getPlaylist(
          query.playlistId,
          forceRefresh: query.forceRefresh,
          onRevalidated: onRevalidated,
        ),
      );
    });

/// A detail snapshot standing in for the server copy. [confirmed] marks one
/// the server just sent back (it is also written to the SWR cache), which the
/// detail provider drops after emitting; an unconfirmed one is mid-flight and
/// stays until the mutation settles.
typedef PlaylistDetailOverride = ({PlaylistDetail detail, bool confirmed});

/// Optimistic detail snapshots keyed by playlist id. Set while a reorder or
/// removal is in flight; replaced by the confirmed server copy (or the previous
/// snapshot on failure) — web's previous/optimistic pair.
final playlistDetailOverrides =
    NotifierProvider<
      PlaylistDetailOverrides,
      Map<String, PlaylistDetailOverride>
    >(PlaylistDetailOverrides.new);

class PlaylistDetailOverrides
    extends Notifier<Map<String, PlaylistDetailOverride>> {
  @override
  Map<String, PlaylistDetailOverride> build() => const {};

  void set(PlaylistDetail detail, {bool confirmed = false}) {
    state = {...state, detail.id: (detail: detail, confirmed: confirmed)};
  }

  void clear(String playlistId) {
    if (!state.containsKey(playlistId)) return;
    state = {...state}..remove(playlistId);
  }
}

/// Query for [playlistSuggestionsProvider]. [exclude] carries the ids already
/// shown so Refresh returns a fresh batch (server caps at 60).
typedef PlaylistSuggestionsQuery = ({
  String playlistId,
  PlaylistSuggestScope scope,
  List<String> exclude,
});

/// Model-assisted "Recommended Songs". Always hits the server (Refresh relies
/// on a changing [exclude]); the stale copy is only a fallback on error.
final playlistSuggestionsProvider = StreamProvider.autoDispose
    .family<PlaylistSuggestionsResponse, PlaylistSuggestionsQuery>((
      ref,
      query,
    ) {
      final client = ref.watch(tacetClientProvider);
      if (client == null) {
        return Stream.value(const PlaylistSuggestionsResponse(tracks: []));
      }
      return swrLiveStream<PlaylistSuggestionsResponse>((onRevalidated) async {
        return client.getPlaylistSuggestions(
          query.playlistId,
          // Web: `limit: 12` (server default 12, max 30).
          limit: 12,
          scope: query.scope,
          exclude: query.exclude,
          forceRefresh: true,
          onRevalidated: onRevalidated,
        );
      });
    });

/// Shared mutation flow for the detail screen and the add-to-playlist sheet.
/// Applies server responses to the detail cache (web's `syncPlaylistCache`),
/// keeps optimistic updates during reorder/remove, and refreshes the list.
class PlaylistMutations {
  PlaylistMutations(this._ref);
  final Ref _ref;

  TacetClient get _client =>
      _ref.read(tacetClientProvider) ??
      (throw const NotConnectedException(
        'Connect to a Tacet server before changing playlists',
      ));

  /// Server-confirmed detail: replace any optimistic snapshot, then drop it
  /// once the provider has re-emitted so later server values flow through.
  /// Cache key for a playlist detail, matching [TacetClient.getPlaylist].
  static String detailCacheKey(String playlistId) =>
      SwrCache.keyFor('/api/v1/playlists/${Uri.encodeComponent(playlistId)}');

  /// Evicts every cached playlist read (list + details). The server's
  /// `playlists.updated` broadcast does the same for other clients.
  void _evictPlaylistCache(TacetClient client) {
    client.cache.invalidateByPrefix('/api/v1/playlists');
  }

  void _invalidateList(TacetClient client) {
    _evictPlaylistCache(client);
    _ref.invalidate(playlistsProvider);
  }

  /// Server-confirmed detail: evict the stale cached copy, write the fresh
  /// one back (web's `setQueryData`), and surface it through the transient
  /// override so the screen live-swaps without a loading flash.
  void _syncDetail(TacetClient client, PlaylistDetail detail) {
    _evictPlaylistCache(client);
    client.cache.put(
      detailCacheKey(detail.id),
      detail,
      staleAfter: SwrTtl.library,
    );
    _ref.read(playlistDetailOverrides.notifier).set(detail, confirmed: true);
    _ref.invalidate(playlistsProvider);
  }

  /// Optimistically reorders [previous] so local and Qobuz drags never snap
  /// back mid-flight; restores it and rethrows on failure.
  Future<PlaylistDetail> moveTrack(
    String playlistId,
    String itemId,
    int toPosition, {
    required PlaylistDetail previous,
  }) async {
    final client = _client;
    final fromIdx = previous.items.indexWhere((i) => i.id == itemId);
    if (fromIdx < 0 || fromIdx == toPosition) return previous;
    final nextItems = [...previous.items]..removeAt(fromIdx);
    nextItems.insert(toPosition, previous.items[fromIdx]);
    final optimistic = previous.copyWith(
      items: [
        for (var i = 0; i < nextItems.length; i++)
          nextItems[i].copyWith(position: i),
      ],
    );
    final overrides = _ref.read(playlistDetailOverrides.notifier);
    overrides.set(optimistic);
    try {
      final updated = await client.movePlaylistTrack(
        playlistId,
        itemId,
        toPosition,
      );
      _syncDetail(client, updated);
      return updated;
    } catch (_) {
      // The server copy never changed; mark the previous snapshot confirmed so
      // the detail provider drops it and streams the cache again.
      overrides.set(previous, confirmed: true);
      rethrow;
    }
  }

  /// Optimistically removes the item and adjusts the summary totals the same
  /// way web's `handleRemoveTrack` does before the server confirms.
  Future<PlaylistDetail> removeTrack(
    String playlistId,
    String itemId, {
    required PlaylistDetail previous,
  }) async {
    final client = _client;
    final target = previous.items.where((i) => i.id == itemId).firstOrNull;
    if (target == null) return previous;
    final remaining = previous.items.where((i) => i.id != itemId).toList();
    final optimistic = PlaylistDetail(
      summary: previous.summary.copyWith(
        trackCount: remaining.length,
        durationSec:
            previous.summary.durationSec - target.track.durationSec.round(),
      ),
      items: [
        for (var i = 0; i < remaining.length; i++)
          remaining[i].copyWith(position: i),
      ],
    );
    final overrides = _ref.read(playlistDetailOverrides.notifier);
    overrides.set(optimistic);
    try {
      final updated = await client.removePlaylistTrack(playlistId, itemId);
      _syncDetail(client, updated);
      return updated;
    } catch (_) {
      overrides.set(previous, confirmed: true);
      rethrow;
    }
  }

  /// Adds tracks; the response carries the updated detail, which is pushed
  /// through the cache (web's `syncPlaylistCache(res.playlist)`).
  Future<PlaylistAddTracksResponse> addTracks(
    String playlistId, {
    List<String>? trackIds,
    List<PlaylistTrackInput>? tracks,
    bool allowDuplicates = false,
  }) async {
    final client = _client;
    final res = await client.addPlaylistTracks(
      playlistId,
      trackIds: trackIds,
      tracks: tracks,
      allowDuplicates: allowDuplicates,
    );
    _syncDetail(client, res.playlist);
    return res;
  }

  Future<PlaylistDetail> createPlaylist({
    required String name,
    String? description,
    bool syncToQobuz = false,
    List<PlaylistTrackInput>? tracks,
  }) async {
    final client = _client;
    final created = await client.createPlaylist(
      name: name,
      description: description,
      syncToQobuz: syncToQobuz,
      tracks: tracks,
    );
    _invalidateList(client);
    return created;
  }

  Future<PlaylistDetail> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
    bool? syncToQobuz,
  }) async {
    final client = _client;
    final updated = await client.updatePlaylist(
      playlistId,
      name: name,
      description: description,
      syncToQobuz: syncToQobuz,
    );
    _syncDetail(client, updated);
    return updated;
  }

  Future<PlaylistDetail> copyPlaylist(
    String playlistId, {
    String? name,
    bool syncToQobuz = false,
  }) async {
    final client = _client;
    final copy = await client.copyPlaylist(
      playlistId,
      name: name,
      syncToQobuz: syncToQobuz,
    );
    _invalidateList(client);
    return copy;
  }

  Future<void> deletePlaylist(String playlistId) async {
    final client = _client;
    await client.deletePlaylist(playlistId);
    _ref.read(playlistDetailOverrides.notifier).clear(playlistId);
    _invalidateList(client);
  }
}

final playlistMutationsProvider = Provider<PlaylistMutations>(
  PlaylistMutations.new,
);
