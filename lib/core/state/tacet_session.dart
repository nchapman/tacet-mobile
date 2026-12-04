import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' show ClientException;

import '../api/models.dart';
import '../api/sse_client.dart';
import '../api/tacet_client.dart';
import '../player/local_player_controller.dart';
import 'server_connection.dart';

class TacetSessionState {
  const TacetSessionState({
    this.connected = false,
    this.hasSnapshot = false,
    this.libraryRevision = 0,
    this.playlistsRevision = 0,
    this.zones = const [],
    this.selectedZoneId,
    this.settings,
    this.qobuzStatus,
    this.libraryStatus,
    this.enrichmentStatus,
    this.recommendStatus,
    this.startingRadioKey,
    this.lastError,
  });

  final bool connected;

  /// True once the initial SSE `snapshot` has delivered the server's zone list.
  /// Distinguished from [connected] (which flips on SSE `onOpen`) so local
  /// player fallback never mistakes an empty pre-snapshot zone list for an
  /// offline saved remote zone.
  final bool hasSnapshot;

  /// Monotonically incremented only when `libraryStatus.etag` genuinely changes
  /// from one non-null value to another (never on initial `null -> etag` boot).
  final int libraryRevision;

  /// Bumped on every `playlists.updated` SSE event so playlist screens
  /// refetch (and drop deleted playlists) like web's query invalidation.
  final int playlistsRevision;
  final List<ZoneSnapshot> zones;
  final String? selectedZoneId;
  final TacetSettings? settings;
  final QobuzStatus? qobuzStatus;
  final LibraryStatus? libraryStatus;
  final EnrichmentStatus? enrichmentStatus;
  final RecommendStatus? recommendStatus;
  final String? startingRadioKey;
  final String? lastError;

  ZoneSnapshot? get activeZone {
    final targetId = selectedZoneId;
    if (zones.isEmpty || targetId == null) return null;
    for (final z in zones) {
      if (z.zoneId == targetId) return z;
    }
    return null;
  }

  TacetSessionState copyWith({
    bool? connected,
    bool? hasSnapshot,
    int? libraryRevision,
    int? playlistsRevision,
    List<ZoneSnapshot>? zones,
    String? selectedZoneId,
    bool clearSelectedZone = false,
    TacetSettings? settings,
    QobuzStatus? qobuzStatus,
    LibraryStatus? libraryStatus,
    EnrichmentStatus? enrichmentStatus,
    RecommendStatus? recommendStatus,
    String? startingRadioKey,
    bool clearStartingRadio = false,
    String? lastError,
    bool clearError = false,
  }) {
    return TacetSessionState(
      connected: connected ?? this.connected,
      hasSnapshot: hasSnapshot ?? this.hasSnapshot,
      libraryRevision: libraryRevision ?? this.libraryRevision,
      playlistsRevision: playlistsRevision ?? this.playlistsRevision,
      zones: zones ?? this.zones,
      selectedZoneId: clearSelectedZone
          ? null
          : (selectedZoneId ?? this.selectedZoneId),
      settings: settings ?? this.settings,
      qobuzStatus: qobuzStatus ?? this.qobuzStatus,
      libraryStatus: libraryStatus ?? this.libraryStatus,
      enrichmentStatus: enrichmentStatus ?? this.enrichmentStatus,
      recommendStatus: recommendStatus ?? this.recommendStatus,
      startingRadioKey: clearStartingRadio
          ? null
          : (startingRadioKey ?? this.startingRadioKey),
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class TacetSessionNotifier extends Notifier<TacetSessionState> {
  SseConnection? _sse;
  int _selectionRevision = 0;
  String? _requestedZoneId;

  @override
  TacetSessionState build() {
    final client = ref.watch(tacetClientProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    final savedZoneId = prefs.getString(kSelectedZonePrefKey);

    ref.onDispose(() {
      final conn = _sse;
      _sse = null;
      if (conn != null) unawaited(conn.close());
    });

    if (client == null) {
      return const TacetSessionState();
    }

    _startSse(client);
    return TacetSessionState(selectedZoneId: savedZoneId);
  }

  void _startSse(TacetClient client) {
    final existing = _sse;
    if (existing != null) {
      unawaited(existing.close());
    }
    _sse = client.subscribeEvents(
      TacetEventHandlers(
        onOpen: () {
          state = state.copyWith(connected: true, clearError: true);
        },
        onError: (err) {
          state = state.copyWith(connected: false, lastError: err.toString());
        },
        onResync: resync,
        onSnapshot: (snap) {
          final prevEtag = state.libraryStatus?.etag;
          final nextEtag = snap.library.etag;
          final etagChanged = prevEtag != null && prevEtag != nextEtag;
          if (etagChanged) {
            client.cache.markStaleByPrefix('/api/v1/library');
          }
          state = state.copyWith(
            connected: true,
            hasSnapshot: true,
            libraryRevision: etagChanged
                ? state.libraryRevision + 1
                : state.libraryRevision,
            zones: snap.zones,
            settings: snap.settings,
            qobuzStatus: snap.qobuz,
            libraryStatus: snap.library,
            enrichmentStatus: snap.enrichment,
            recommendStatus: snap.recommendations,
            selectedZoneId: resolveSelectedZone(
              snap.zones,
              state.selectedZoneId,
            ),
            clearError: true,
          );
        },
        onPlayback: (ev) {
          _updateZone(
            ev.zoneId,
            (z) => z.copyWith(
              revision: ev.revision,
              state: ev.state,
              positionSec: ev.positionSec,
              positionUpdatedAt: ev.positionUpdatedAt,
              durationSec: ev.durationSec,
              currentIndex: ev.currentIndex,
              currentItemId: ev.currentItemId,
              currentTrack: ev.currentTrack,
              clearCurrentTrack: ev.currentTrack == null,
              audioQuality: ev.audioQuality,
              activeQuality: ev.activeQuality,
              shuffle: ev.shuffle,
              repeat: ev.repeat,
              gaplessArmed: ev.gaplessArmed,
              eventsActive: ev.eventsActive,
            ),
          );
        },
        onVolume: (ev) {
          _updateZone(
            ev.zoneId,
            (z) => z.copyWith(
              revision: ev.revision,
              volume: ev.volume,
              muted: ev.muted,
            ),
          );
        },
        onQueue: (ev) {
          _updateZone(
            ev.zoneId,
            (z) => z.copyWith(
              revision: ev.revision,
              currentIndex: ev.currentIndex,
              currentItemId: ev.currentItemId,
              currentTrack: ev.currentTrack,
              clearCurrentTrack: ev.currentTrack == null,
              queue: ev.items,
            ),
          );
          if (state.startingRadioKey != null &&
              ev.zoneId == state.activeZone?.zoneId) {
            state = state.copyWith(clearStartingRadio: true);
          }
        },
        onZoneError: (ev) {
          if (ev.zoneId == state.activeZone?.zoneId) {
            state = state.copyWith(lastError: ev.message);
          }
        },
        onZonesUpdated: (zones) {
          state = state.copyWith(
            zones: zones,
            selectedZoneId: resolveSelectedZone(zones, state.selectedZoneId),
          );
        },
        onSettingsUpdated: (settings) {
          state = state.copyWith(settings: settings);
        },
        onQobuzStatus: (qobuz) {
          final prev = state.qobuzStatus;
          if (prev != null &&
              (prev.authenticated != qobuz.authenticated ||
                  prev.userName != qobuz.userName)) {
            client.cache.invalidateByPrefix('/api/v1/qobuz');
            client.cache.invalidateByPrefix('/api/v1/discover');
            client.cache.markStaleByPrefix('/api/v1/library');
          }
          state = state.copyWith(qobuzStatus: qobuz);
        },
        onLibraryUpdated: (library) {
          final prevEtag = state.libraryStatus?.etag;
          final etagChanged = prevEtag != null && prevEtag != library.etag;
          if (etagChanged) {
            client.cache.markStaleByPrefix('/api/v1/library');
          }
          state = state.copyWith(
            libraryStatus: library,
            libraryRevision: etagChanged
                ? state.libraryRevision + 1
                : state.libraryRevision,
          );
        },
        onPlaylistsUpdated: (event) {
          // Forget cached list/detail payloads for this playlist so a delete
          // never resurrects from disk and edits show up immediately.
          client.cache.invalidateByPrefix('/api/v1/playlists');
          state = state.copyWith(
            playlistsRevision: state.playlistsRevision + 1,
          );
        },
        onEnrichmentStatus: (enrichment) {
          state = state.copyWith(enrichmentStatus: enrichment);
        },
        onRecommendStatus: (recommend) {
          final prev = state.recommendStatus;
          if (prev != null &&
              (prev.loaded != recommend.loaded ||
                  prev.enabled != recommend.enabled ||
                  prev.variant != recommend.variant ||
                  prev.modelVersion != recommend.modelVersion ||
                  prev.tasteProfile?.itemCount !=
                      recommend.tasteProfile?.itemCount)) {
            client.cache.invalidateByPrefix('/api/v1/discover');
            client.cache.invalidateByPrefix('/api/v1/albums');
            client.cache.invalidateByPrefix('/api/v1/artists');
            client.cache.invalidateByPrefix('/api/v1/tracks');
          }
          state = state.copyWith(recommendStatus: recommend);
        },
      ),
    );
  }

  /// Dismisses the current global playback/zone error banner.
  void clearError() {
    if (state.lastError != null) {
      state = state.copyWith(clearError: true);
    }
  }

  /// Forces a fresh SSE connection to recover from background suspension or
  /// server `resync` events.
  void resync() {
    final sse = _sse;
    if (sse != null) {
      sse.reconnect();
      return;
    }
    final client = ref.read(tacetClientProvider);
    if (client != null) {
      _startSse(client);
    }
  }

  /// Preserves the user's selected zone ID across snapshot/zone updates and
  /// NEVER falls back to an arbitrary network renderer (`zones.first`).
  /// Local on-device playback is auto-selected by [LocalPlayerNotifier] once
  /// registered when no active zone is selected.
  static String? resolveSelectedZone(
    List<ZoneSnapshot> zones,
    String? current,
  ) {
    return current;
  }

  void _updateZone(
    String zoneId,
    ZoneSnapshot Function(ZoneSnapshot) transform,
  ) {
    final idx = state.zones.indexWhere((z) => z.zoneId == zoneId);
    if (idx == -1) return;
    final existing = state.zones[idx];
    final updated = transform(existing);
    if (updated.revision > 0 && updated.revision < existing.revision) return;
    final next = List<ZoneSnapshot>.of(state.zones);
    next[idx] = updated;
    state = state.copyWith(zones: next);
  }

  void _replaceZone(ZoneSnapshot updated) {
    if (!ref.mounted || updated.zoneId.isEmpty) return;
    final idx = state.zones.indexWhere((z) => z.zoneId == updated.zoneId);
    final next = List<ZoneSnapshot>.of(state.zones);
    if (idx == -1) {
      next.add(updated);
    } else {
      final existing = next[idx];
      if (updated.revision > 0 && updated.revision < existing.revision) return;
      next[idx] = updated;
    }
    state = state.copyWith(zones: next);
  }

  /// Runs a zone command and merges the server's zone back into state.
  /// Button callbacks fire these without awaiting, so a failure must not
  /// escape as an unhandled error: it becomes [TacetSessionState.lastError]
  /// for the shell's toast, and the result lets awaiting callers tell whether
  /// the server confirmed. That includes a mistyped server payload (a
  /// `TypeError` from `fromJson`), which the user should see rather than a
  /// silent zone error.
  Future<bool> _command(Future<ZoneSnapshot> Function() run) async {
    try {
      _replaceZone(await run());
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(lastError: describeSessionError(e));
      }
      return false;
    }
  }

  Future<void> selectZone(String zoneId) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final revision = ++_selectionRevision;
    _requestedZoneId = zoneId;
    await prefs.setString(kSelectedZonePrefKey, zoneId);
    if (ref.mounted && revision == _selectionRevision) {
      state = state.copyWith(selectedZoneId: zoneId, clearError: true);
    }
  }

  Future<void> clearSelectedZone() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final revision = ++_selectionRevision;
    _requestedZoneId = null;
    await prefs.remove(kSelectedZonePrefKey);
    if (ref.mounted && revision == _selectionRevision) {
      state = state.copyWith(clearSelectedZone: true);
    }
  }

  /// Returns the currently active zone ID, or automatically ensures & selects
  /// this device's on-device player so playback defaults to the user's phone
  /// rather than failing with "No output zone selected" (and never falling
  /// back to a network speaker in another room).
  Future<String?> _resolvePlayableZoneId() async {
    final active = state.activeZone;
    if (active != null) return active.zoneId;

    if (!state.hasSnapshot && state.selectedZoneId != null) {
      throw const NoZoneSelectedException(
        'Waiting for the saved output. Try again after the outputs load.',
      );
    }

    final revision = _selectionRevision;
    final localZoneId = await ref
        .read(localPlayerProvider.notifier)
        .ensureConnected();
    if (!ref.mounted) return null;
    if (_selectionRevision != revision) {
      // Registration can itself select this phone. Accept that selection, but
      // never replace a different choice made while connecting.
      return _requestedZoneId == localZoneId ? localZoneId : null;
    }
    if (state.activeZone case final active?) return active.zoneId;
    if (localZoneId != null) {
      await selectZone(localZoneId);
      if (!ref.mounted || state.selectedZoneId != localZoneId) return null;
      return localZoneId;
    }
    return null;
  }

  /// Returns whether the server confirmed the command.
  Future<bool> playSource(QueueSource source, {int startIndex = 0}) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return false;
    // Zone selection runs inside the command so a failure there (e.g. the
    // preferences write) is reported the same way as a refused command.
    return _command(() async {
      final zoneId = await _resolvePlayableZoneId();
      if (zoneId == null) {
        throw const NoZoneSelectedException(
          'No output zone selected. Choose a zone before playing.',
        );
      }
      return client.zone(zoneId).play(source, startIndex: startIndex);
    });
  }

  /// Returns whether the server confirmed the command.
  Future<bool> addSource(
    QueueSource source, {
    QueuePosition position = QueuePosition.end,
    bool autoplay = true,
  }) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return false;
    return _command(() async {
      final zoneId = await _resolvePlayableZoneId();
      if (zoneId == null) {
        throw const NoZoneSelectedException(
          'No output zone selected. Choose a zone before queueing.',
        );
      }
      return client
          .zone(zoneId)
          .addItems(source, position: position, autoplay: autoplay);
    });
  }

  /// Returns whether the server confirmed the command.
  Future<bool> transport(TransportAction action) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).transport(action));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> seek(double positionSec) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).seek(positionSec));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> setVolume(int volume) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).setVolume(volume));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> setMute(bool muted) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).setMute(muted));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> setShuffle(bool enabled) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).setShuffle(enabled));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> setRepeat(PlaybackRepeatMode mode) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).setRepeat(mode));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> setZoneQuality(String zoneId, String quality) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return false;
    return _command(() => client.zone(zoneId).setQuality(quality));
  }

  Future<void> removeZone(String zoneId) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final existing = state.zones.where((z) => z.zoneId == zoneId).firstOrNull;
    if (existing != null && existing.renderer.kind?.toLowerCase() == 'player') {
      throw StateError(
        'Player zones are managed via the player session and cannot be removed here.',
      );
    }
    await client.removeZone(zoneId);
    if (!ref.mounted) return;
    final next = state.zones.where((z) => z.zoneId != zoneId).toList();
    if (state.selectedZoneId == zoneId) {
      await clearSelectedZone();
      if (!ref.mounted) return;
      state = state.copyWith(zones: next);
    } else {
      state = state.copyWith(
        zones: next,
        selectedZoneId: resolveSelectedZone(next, state.selectedZoneId),
      );
    }
  }

  /// Starts an infinite radio station seeded from a track, album, or artist.
  /// Returns the [RadioStationSummary] for toast feedback.
  Future<RadioStationSummary?> startRadio({
    required RadioSeedKind kind,
    required String id,
    int? limit,
    RadioScope? scope,
    List<String>? candidateAlbumIds,
    List<String>? candidateArtistIds,
    String? keySuffix,
  }) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return null;
    final zoneId = await _resolvePlayableZoneId();
    if (!ref.mounted || zoneId == null) return null;
    // The suffix lets a shelf-scoped station (e.g. Album Radio from Suggested
    // Albums) spin independently of the plain Album Radio button.
    final seedKey = radioSeedKey(kind, id, keySuffix: keySuffix);
    state = state.copyWith(startingRadioKey: seedKey);
    try {
      final res = await client
          .zone(zoneId)
          .startRadio(
            kind: kind,
            id: id,
            limit: limit,
            scope: scope,
            candidateAlbumIds: candidateAlbumIds,
            candidateArtistIds: candidateArtistIds,
          );
      _replaceZone(res.zone);
      return res.station;
    } finally {
      if (ref.mounted && state.startingRadioKey == seedKey) {
        state = state.copyWith(clearStartingRadio: true);
      }
    }
  }

  Future<void> runEnrichment({bool retryFailed = false}) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final status = await client.runEnrichment(retryFailed: retryFailed);
    if (!ref.mounted) return;
    state = state.copyWith(enrichmentStatus: status);
  }

  /// Applies the new recommendations config and returns the server's
  /// resulting [RecommendStatus] so callers can announce enable/retry state.
  Future<RecommendStatus?> updateRecommendConfig({
    bool? enabled,
    RecommendBundleVariant? variant,
  }) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return null;
    final status = await client.updateRecommendConfig(
      enabled: enabled,
      variant: variant,
    );
    if (!ref.mounted) return status;
    state = state.copyWith(recommendStatus: status);
    return status;
  }

  /// Returns whether the server confirmed the command.
  Future<bool> jumpItem(String itemId) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).jump(itemId));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> removeItem(String itemId) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).removeItem(itemId));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> moveItem(String itemId, int toIndex) async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).moveItem(itemId, toIndex));
  }

  /// Returns whether the server confirmed the command.
  Future<bool> clearQueue() async {
    final client = ref.read(tacetClientProvider);
    final zone = state.activeZone;
    if (client == null || zone == null) return false;
    return _command(() => client.zone(zone.zoneId).clearQueue());
  }

  Future<void> discoverZones() async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final zones = await client.discoverZones();
    if (!ref.mounted) return;
    state = state.copyWith(
      zones: zones,
      selectedZoneId: resolveSelectedZone(zones, state.selectedZoneId),
    );
  }

  Future<void> connectRenderer(String location) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final zone = await client.connectRenderer(location);
    if (!ref.mounted) return;
    _replaceZone(zone);
    await selectZone(zone.zoneId);
  }

  Future<void> rescanLibrary() async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final status = await client.rescanLibrary();
    if (!ref.mounted) return;
    state = state.copyWith(libraryStatus: status);
  }

  Future<void> syncLibrary({String provider = 'all'}) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final status = await client.syncLibrary(provider: provider);
    if (!ref.mounted) return;
    state = state.copyWith(libraryStatus: status);
  }

  Future<void> patchSettings({
    StreamMode? streamMode,
    String? qobuzMaxQuality,
    bool? libraryWatchEnabled,
    int? libraryScanIntervalMin,
  }) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final updated = await client.patchSettings(
      streamMode: streamMode,
      qobuzMaxQuality: qobuzMaxQuality,
      libraryWatchEnabled: libraryWatchEnabled,
      libraryScanIntervalMin: libraryScanIntervalMin,
    );
    if (!ref.mounted) return;
    state = state.copyWith(settings: updated);
  }

  Future<void> qobuzLogout() async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    final updated = await client.qobuzLogout();
    if (!ref.mounted) return;
    state = state.copyWith(qobuzStatus: updated);
  }
}

/// User preference for grouping duplicate local/Qobuz album editions.
/// Defaults to `true` and persists in SharedPreferences, matching web's
/// `tacet.groupVersions` setting.
final groupVersionsProvider = NotifierProvider<GroupVersionsNotifier, bool>(
  GroupVersionsNotifier.new,
);

class GroupVersionsNotifier extends Notifier<bool> {
  static const _prefKey = 'tacet.groupVersions';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(_prefKey) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(sharedPreferencesProvider).setBool(_prefKey, enabled);
  }
}

/// Persisted Qobuz Discovery genre filter IDs configured in Settings and
/// consumed by Home and DiscoverShelfScreen, matching `tacet.discoverGenres`.
final discoverGenreIdsProvider =
    NotifierProvider<DiscoverGenreIdsNotifier, List<int>>(
      DiscoverGenreIdsNotifier.new,
    );

class DiscoverGenreIdsNotifier extends Notifier<List<int>> {
  static const _prefKey = 'tacet.discoverGenres';

  @override
  List<int> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getStringList(_prefKey);
    if (raw == null) return const [];
    return raw.map(int.tryParse).whereType<int>().where((id) => id > 0).toList()
      ..sort();
  }

  Future<void> toggle(int genreId) async {
    final next = Set<int>.from(state);
    if (!next.add(genreId)) {
      next.remove(genreId);
    }
    await setIds(next.toList());
  }

  Future<void> clear() => setIds(const []);

  Future<void> setIds(List<int> ids) async {
    final clean = ids.where((id) => id > 0).toSet().toList()..sort();
    state = clean;
    final prefs = ref.read(sharedPreferencesProvider);
    if (clean.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setStringList(
        _prefKey,
        clean.map((id) => '$id').toList(growable: false),
      );
    }
  }
}

final tacetSessionProvider =
    NotifierProvider<TacetSessionNotifier, TacetSessionState>(
      TacetSessionNotifier.new,
    );

/// A one-line, user-facing description of a failed session command.
String describeSessionError(Object error) {
  switch (error) {
    case TacetApiException():
      return error.message;
    case NotConnectedException():
      return error.message;
    case TimeoutException():
      return error.message ?? 'Timed out';
    case ClientException():
      return error.message;
    case StateError():
      return error.message;
  }
  return error.toString().replaceFirst(
    RegExp(r'^[A-Za-z]*(Exception|Error):\s*'),
    '',
  );
}

/// No output zone is selected and none could be ensured; reported through
/// [TacetSessionState.lastError] like any other refused command.
final class NoZoneSelectedException implements Exception {
  const NoZoneSelectedException(this.message);

  final String message;

  @override
  String toString() => 'NoZoneSelectedException: $message';
}
