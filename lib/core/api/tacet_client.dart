import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../cache/swr_cache.dart';
import 'models.dart';
import 'sse_client.dart';

/// Normalizes and validates a Tacet server URL, mirroring
/// `web/src/lib/serverConnection.ts#normalizeServerUrl`.
///
/// Accepts `http://` or `https://` URLs with no userinfo, query, or fragment
/// and strips trailing slashes. Prepends `http://` if the user omits a scheme
/// for a LAN host/IP (e.g. `192.168.1.10:4320`).
String normalizeServerUrl(String raw) {
  var trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Enter a server URL.');
  }
  if (!trimmed.contains('://')) {
    trimmed = 'http://$trimmed';
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException(
      'Enter a valid http:// or https:// server address.',
    );
  }
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
    throw const FormatException(
      'Server URL must not include credentials, query parameters, or fragments.',
    );
  }

  final cleanedPath = uri.path.replaceFirst(RegExp(r'/+$'), '');
  final portSegment = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${uri.host}$portSegment$cleanedPath';
}

class TacetEventHandlers {
  const TacetEventHandlers({
    this.onSnapshot,
    this.onPlayback,
    this.onVolume,
    this.onQueue,
    this.onZoneError,
    this.onZonesUpdated,
    this.onSettingsUpdated,
    this.onQobuzStatus,
    this.onLibraryUpdated,
    this.onEnrichmentStatus,
    this.onRecommendStatus,
    this.onPlaylistsUpdated,
    this.onResync,
    this.onOpen,
    this.onError,
  });

  final void Function(SnapshotEvent event)? onSnapshot;
  final void Function(PlaybackEvent event)? onPlayback;
  final void Function(VolumeEvent event)? onVolume;
  final void Function(QueueEvent event)? onQueue;
  final void Function(ZoneErrorEvent event)? onZoneError;
  final void Function(List<ZoneSnapshot> zones)? onZonesUpdated;
  final void Function(TacetSettings settings)? onSettingsUpdated;
  final void Function(QobuzStatus status)? onQobuzStatus;
  final void Function(LibraryStatus status)? onLibraryUpdated;
  final void Function(EnrichmentStatus status)? onEnrichmentStatus;
  final void Function(RecommendStatus status)? onRecommendStatus;
  final void Function(PlaylistsUpdatedEvent event)? onPlaylistsUpdated;
  final void Function()? onResync;
  final void Function()? onOpen;
  final void Function(Object error)? onError;
}

class ZoneClient {
  ZoneClient(this._client, this.zoneId);

  final TacetClient _client;
  final String zoneId;

  String _zonePath([String suffix = '']) =>
      '/api/v1/zones/${Uri.encodeComponent(zoneId)}$suffix';

  Future<ZoneSnapshot> get() async {
    final json = await _client.requestJson(_zonePath());
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> play(QueueSource source, {int startIndex = 0}) async {
    final json = await _client.requestJson(
      _zonePath('/queue'),
      method: 'PUT',
      body: {'source': source.toJson(), 'startIndex': startIndex},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> addItems(
    QueueSource source, {
    QueuePosition position = QueuePosition.end,
    bool autoplay = true,
  }) async {
    final json = await _client.requestJson(
      _zonePath('/queue/items'),
      method: 'POST',
      body: {
        'source': source.toJson(),
        'position': position.name,
        'autoplay': autoplay,
      },
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> jump(String itemId) async {
    final json = await _client.requestJson(
      _zonePath('/queue/jump'),
      method: 'POST',
      body: {'itemId': itemId},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> removeItem(String itemId) async {
    final json = await _client.requestJson(
      _zonePath('/queue/items/${Uri.encodeComponent(itemId)}'),
      method: 'DELETE',
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> moveItem(String itemId, int toIndex) async {
    final json = await _client.requestJson(
      _zonePath('/queue/items/${Uri.encodeComponent(itemId)}/move'),
      method: 'POST',
      body: {'toIndex': toIndex},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> clearQueue() async {
    final json = await _client.requestJson(
      _zonePath('/queue'),
      method: 'DELETE',
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> transport(TransportAction action) async {
    final json = await _client.requestJson(
      _zonePath('/transport/${action.name}'),
      method: 'POST',
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> seek(double positionSec) async {
    final clamped = positionSec < 0 ? 0 : positionSec.round();
    final json = await _client.requestJson(
      _zonePath('/transport/seek'),
      method: 'POST',
      body: {'positionSec': clamped},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> setVolume(int volume) async {
    final clamped = volume.clamp(0, 100);
    final json = await _client.requestJson(
      _zonePath('/volume'),
      method: 'PUT',
      body: {'volume': clamped},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> setMute(bool muted) async {
    final json = await _client.requestJson(
      _zonePath('/mute'),
      method: 'PUT',
      body: {'muted': muted},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> setShuffle(bool enabled) async {
    final json = await _client.requestJson(
      _zonePath('/shuffle'),
      method: 'PUT',
      body: {'enabled': enabled},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> setRepeat(PlaybackRepeatMode mode) async {
    final json = await _client.requestJson(
      _zonePath('/repeat'),
      method: 'PUT',
      body: {'mode': mode.name},
    );
    return ZoneSnapshot.fromJson(json);
  }

  Future<ZoneSnapshot> setQuality(String quality) async {
    final json = await _client.requestJson(
      _zonePath('/quality'),
      method: 'PUT',
      body: {'quality': quality},
    );
    return ZoneSnapshot.fromJson(json);
  }

  /// Starts a Radio station. [candidateAlbumIds] / [candidateArtistIds]
  /// (mutually exclusive, max 24 each) restrict candidates to a Suggested
  /// shelf; the server reranks them against the seed + taste profile.
  Future<StartRadioResponse> startRadio({
    required RadioSeedKind kind,
    required String id,
    int? limit,
    RadioScope? scope,
    List<String>? candidateAlbumIds,
    List<String>? candidateArtistIds,
  }) async {
    final json = await _client.requestJson(
      _zonePath('/radio'),
      method: 'POST',
      body: {
        'kind': kind.name,
        'id': id,
        'limit': ?limit,
        if (scope != null) 'scope': scope.name,
        if (candidateAlbumIds != null && candidateAlbumIds.isNotEmpty)
          'candidateAlbumIds': candidateAlbumIds
              .take(24)
              .toList(growable: false),
        if (candidateArtistIds != null && candidateArtistIds.isNotEmpty)
          'candidateArtistIds': candidateArtistIds
              .take(24)
              .toList(growable: false),
      },
    );
    return StartRadioResponse.fromJson(json);
  }

  Future<void> remove() async {
    await _client.requestJson(_zonePath(), method: 'DELETE');
  }
}

/// Thrown when an operation needs a server but none is configured yet —
/// distinct from transport failures, so callers can say "connect first".
class NotConnectedException implements Exception {
  const NotConnectedException([
    this.message = 'Not connected to a Tacet server',
  ]);

  final String message;

  @override
  String toString() => 'NotConnectedException: $message';
}

class TacetClient {
  TacetClient({
    required String baseUrl,
    String? primaryBaseUrl,
    http.Client? httpClient,
    this.defaultTimeout = const Duration(seconds: 15),
    SwrCache? cache,
  }) : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       primaryBaseUrl = (primaryBaseUrl ?? baseUrl).replaceFirst(
         RegExp(r'/+$'),
         '',
       ),
       _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       cache = cache ?? SwrCache();

  final String baseUrl;

  /// Stable identity across a configured server's LAN and Tailscale routes.
  final String primaryBaseUrl;
  final Duration defaultTimeout;
  final http.Client _httpClient;
  final bool _ownsClient;

  /// Stale-While-Revalidate cache (RAM + optional disk store) for read-only
  /// REST endpoints.
  final SwrCache cache;

  ZoneClient zone(String zoneId) => ZoneClient(this, zoneId);

  /// Resolves a server-relative path (e.g. `/media/art/local:...`) against
  /// [baseUrl], leaving absolute `http(s)` URLs untouched.
  String resolveUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    if (baseUrl.isEmpty) return pathOrUrl;
    final normalizedPath = pathOrUrl.startsWith('/')
        ? pathOrUrl
        : '/$pathOrUrl';
    return '$baseUrl$normalizedPath';
  }

  Uri _buildUri(String path, [Map<String, dynamic>? query]) {
    final base = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return base;
    final params = <String, String>{};
    for (final entry in query.entries) {
      final value = entry.value;
      if (value == null) continue;
      final str = value.toString();
      if (str.isEmpty) continue;
      params[entry.key] = str;
    }
    return params.isEmpty ? base : base.replace(queryParameters: params);
  }

  Future<Map<String, dynamic>> requestJson(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Object? body,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path, query);
    final req = http.Request(method, uri);
    if (headers != null) req.headers.addAll(headers);
    if (body != null) {
      req.headers.putIfAbsent('Content-Type', () => 'application/json');
      req.body = jsonEncode(body);
    }

    final effectiveTimeout = timeout ?? defaultTimeout;
    final streamed = await _httpClient.send(req).timeout(effectiveTimeout);
    final response = await http.Response.fromStream(streamed)
        .timeout(effectiveTimeout);
    final text = response.body;

    Object? decoded;
    Object? decodeErr;
    if (text.isNotEmpty) {
      try {
        // Offload large library/discover JSON payloads (>32KB) off the UI
        // isolate to avoid frame drops during scroll or route transitions.
        decoded = text.length > 32768
            ? await Isolate.run(() => jsonDecode(text))
            : jsonDecode(text);
      } catch (err) {
        decodeErr = err;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _parseApiError(response.statusCode, decoded, text);
    }

    if (response.statusCode == 204) {
      return const {};
    }

    if (decodeErr != null || decoded is! Map<String, dynamic>) {
      throw TacetApiException(
        status: response.statusCode,
        code: 'INVALID_RESPONSE',
        message: 'Invalid JSON response from $path',
        retryable: true,
      );
    }
    return decoded;
  }

  // System & Settings
  Future<ServerInfo> info({Duration? timeout}) async {
    final json = await requestJson('/api/v1/info', timeout: timeout);
    return ServerInfo.fromJson(json);
  }

  Future<TacetSettings> getSettings() async {
    final json = await requestJson('/api/v1/settings');
    return TacetSettings.fromJson(json);
  }

  Future<TacetSettings> patchSettings({
    StreamMode? streamMode,
    String? qobuzMaxQuality,
    bool? libraryWatchEnabled,
    int? libraryScanIntervalMin,
  }) async {
    final patch = <String, dynamic>{
      if (streamMode != null) 'streamMode': streamMode.name,
      'qobuzMaxQuality': ?qobuzMaxQuality,
      'libraryWatchEnabled': ?libraryWatchEnabled,
      'libraryScanIntervalMin': ?libraryScanIntervalMin,
    };
    final json = await requestJson(
      '/api/v1/settings',
      method: 'PATCH',
      body: patch,
    );
    return TacetSettings.fromJson(json);
  }

  // Zones
  Future<List<ZoneSnapshot>> listZones() async {
    final json = await requestJson('/api/v1/zones');
    return ((json['zones'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ZoneSnapshot.fromJson)
        .toList(growable: false);
  }

  Future<List<ZoneSnapshot>> discoverZones() async {
    final json = await requestJson('/api/v1/zones/discover', method: 'POST');
    return ((json['zones'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ZoneSnapshot.fromJson)
        .toList(growable: false);
  }

  Future<ZoneSnapshot> connectZone(String url) async {
    final json = await requestJson(
      '/api/v1/zones/connect',
      method: 'POST',
      body: {'url': url},
    );
    return ZoneSnapshot.fromJson(
      (json['zone'] as Map<String, dynamic>?) ?? json,
    );
  }

  Future<void> removeZone(String zoneId) async {
    await requestJson(
      '/api/v1/zones/${Uri.encodeComponent(zoneId)}',
      method: 'DELETE',
    );
  }

  // Library
  Future<LibraryStatus> libraryStatus() async {
    final json = await requestJson('/api/v1/library/status');
    return LibraryStatus.fromJson(json);
  }

  Future<PagedResponse<Album>> listLibraryAlbums({
    String? q,
    String? source,
    String? provider,
    String? artist,
    String? genre,
    String? sort,
    bool? groupVersions,
    int? limit,
    int? offset,
    bool forceRefresh = false,
    void Function(PagedResponse<Album> fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{
      'q': q,
      if (source != null && source != 'all') 'source': source,
      'provider': provider,
      'artist': artist,
      'genre': genre,
      'sort': sort,
      if (groupVersions == true) 'groupVersions': 'true',
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchJson<PagedResponse<Album>>(
      SwrCache.keyFor('/api/v1/library/albums', query),
      () => requestJson('/api/v1/library/albums', query: query),
      (json) => PagedResponse.fromJson(json, Album.fromJson),
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<Album> getLibraryAlbum(
    String id, {
    bool forceRefresh = false,
    void Function(Album fresh)? onRevalidated,
  }) {
    final path = '/api/v1/library/albums/${Uri.encodeComponent(id)}';
    return cache.fetchJson<Album>(
      SwrCache.keyFor(path),
      () => requestJson(path),
      Album.fromJson,
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<PagedResponse<Track>> listLibraryTracks({
    String? q,
    String? source,
    String? provider,
    String? artist,
    String? album,
    String? albumId,
    String? genre,
    String? sort,
    String? dir,
    int? limit,
    int? offset,
    bool forceRefresh = false,
    void Function(PagedResponse<Track> fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{
      'q': q,
      if (source != null && source != 'all') 'source': source,
      'provider': provider,
      'artist': artist,
      'album': album,
      'albumId': albumId,
      'genre': genre,
      'sort': sort,
      'dir': dir,
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchJson<PagedResponse<Track>>(
      SwrCache.keyFor('/api/v1/library/tracks', query),
      () => requestJson('/api/v1/library/tracks', query: query),
      (json) => PagedResponse.fromJson(json, Track.fromJson),
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<PagedResponse<ArtistSummary>> listLibraryArtists({
    String? q,
    String? source,
    String? provider,
    String? genre,
    int? limit,
    int? offset,
    bool forceRefresh = false,
    void Function(PagedResponse<ArtistSummary> fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{
      'q': q,
      if (source != null && source != 'all') 'source': source,
      'provider': provider,
      'genre': genre,
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchJson<PagedResponse<ArtistSummary>>(
      SwrCache.keyFor('/api/v1/library/artists', query),
      () => requestJson('/api/v1/library/artists', query: query),
      (json) => PagedResponse.fromJson(json, ArtistSummary.fromJson),
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<List<Album>> getHeavyRotation({
    int days = 30,
    int limit = 20,
    bool forceRefresh = false,
    void Function(List<Album> fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{'days': days, 'limit': limit};
    return cache.fetchJson<List<Album>>(
      SwrCache.keyFor('/api/v1/library/heavy-rotation', query),
      () => requestJson('/api/v1/library/heavy-rotation', query: query),
      (json) => ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<LibrarySearchResult> searchLibrary(
    String query, {
    int limit = 12,
    bool forceRefresh = false,
    void Function(LibrarySearchResult fresh)? onRevalidated,
  }) {
    final params = <String, Object?>{'q': query, 'limit': limit};
    return cache.fetchJson<LibrarySearchResult>(
      SwrCache.keyFor('/api/v1/library/search', params),
      () => requestJson('/api/v1/library/search', query: params),
      LibrarySearchResult.fromJson,
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<LibraryStatus> rescanLibrary({bool wait = false}) async {
    final json = await requestJson(
      '/api/v1/library/rescan',
      method: 'POST',
      query: wait ? {'wait': 'true'} : null,
    );
    cache.markStaleByPrefix('/api/v1/library');
    return LibraryStatus.fromJson(json);
  }

  // Discover
  Future<DiscoverFeed> getDiscover({
    List<int>? genreIds,
    bool forceRefresh = false,
    void Function(DiscoverFeed fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{
      if (genreIds != null && genreIds.isNotEmpty)
        'genreIds': genreIds.join(','),
    };
    return cache.fetchJson<DiscoverFeed>(
      SwrCache.keyFor('/api/v1/discover', query),
      () => requestJson('/api/v1/discover', query: query),
      DiscoverFeed.fromJson,
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<DiscoverShelfPage> getDiscoverShelf(
    String slug, {
    List<int>? genreIds,
    int? limit,
    int? offset,
    bool forceRefresh = false,
    void Function(DiscoverShelfPage fresh)? onRevalidated,
  }) {
    final path = '/api/v1/discover/shelves/${Uri.encodeComponent(slug)}';
    final query = <String, Object?>{
      if (genreIds != null && genreIds.isNotEmpty)
        'genreIds': genreIds.join(','),
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchJson<DiscoverShelfPage>(
      SwrCache.keyFor(path, query),
      () => requestJson(path, query: query),
      DiscoverShelfPage.fromJson,
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<List<Album>> getSimilarAlbums(
    String albumId, {
    int limit = 12,
    SimilarMode? mode,
    bool forceRefresh = false,
    void Function(List<Album> fresh)? onRevalidated,
  }) async {
    final res = await getUnifiedSimilarAlbums(
      albumId,
      limit: limit,
      mode: mode,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated == null
          ? null
          : (fresh) => onRevalidated(fresh.items),
    );
    return res.items;
  }

  Future<UnifiedAlbumsResponse> getUnifiedSimilarAlbums(
    String albumId, {
    int limit = 12,
    SimilarMode? mode,
    bool forceRefresh = false,
    void Function(UnifiedAlbumsResponse fresh)? onRevalidated,
  }) {
    final path = '/api/v1/albums/${Uri.encodeComponent(albumId)}/similar';
    final query = <String, Object?>{
      'limit': limit,
      if (mode != null && mode != SimilarMode.personalized) 'mode': mode.name,
    };
    return cache.fetchJson<UnifiedAlbumsResponse>(
      SwrCache.keyFor(path, query),
      () => requestJson(path, query: query),
      UnifiedAlbumsResponse.fromJson,
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<UnifiedArtistsResponse> getUnifiedSimilarArtists(
    String name, {
    int? qobuzId,
    int limit = 10,
    SimilarMode? mode,
    bool forceRefresh = false,
    void Function(UnifiedArtistsResponse fresh)? onRevalidated,
  }) {
    const path = '/api/v1/artists/similar';
    final query = <String, Object?>{
      'name': name,
      'qobuzId': qobuzId,
      'limit': limit,
      if (mode != null && mode != SimilarMode.personalized) 'mode': mode.name,
    };
    return cache.fetchJson<UnifiedArtistsResponse>(
      SwrCache.keyFor(path, query),
      () => requestJson(path, query: query),
      UnifiedArtistsResponse.fromJson,
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<UnifiedTracksResponse> getUnifiedSimilarTracks(
    String trackId, {
    int limit = 20,
    SimilarMode? mode,
    bool forceRefresh = false,
    void Function(UnifiedTracksResponse fresh)? onRevalidated,
  }) {
    final path = '/api/v1/tracks/${Uri.encodeComponent(trackId)}/similar';
    final query = <String, Object?>{
      'limit': limit,
      if (mode != null && mode != SimilarMode.personalized) 'mode': mode.name,
    };
    return cache.fetchJson<UnifiedTracksResponse>(
      SwrCache.keyFor(path, query),
      () => requestJson(path, query: query),
      UnifiedTracksResponse.fromJson,
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<RadioPreviewResponse> previewRadio({
    required RadioSeedKind kind,
    required String id,
    int? limit,
    RadioScope? scope,
  }) async {
    final json = await requestJson(
      '/api/v1/radio/preview',
      method: 'POST',
      body: {
        'kind': kind.name,
        'id': id,
        'limit': ?limit,
        if (scope != null) 'scope': scope.name,
      },
    );
    return RadioPreviewResponse.fromJson(json);
  }

  // Playlists

  ///
  /// Served through the SWR cache so the grid shows the last known list
  /// instantly and live-swaps when revalidation finishes; mutations and the
  /// `playlists.updated` SSE event invalidate the `/api/v1/playlists` prefix.
  Future<PlaylistsResponse> listPlaylists({
    bool forceRefresh = false,
    void Function(PlaylistsResponse fresh)? onRevalidated,
  }) async {
    return cache.fetchJson<PlaylistsResponse>(
      SwrCache.keyFor('/api/v1/playlists'),
      () => requestJson('/api/v1/playlists'),
      PlaylistsResponse.fromJson,
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  /// Pulls Qobuz playlists into the library and returns the merged list.
  Future<PlaylistsResponse> syncPlaylists() async {
    final json = await requestJson('/api/v1/playlists/sync', method: 'POST');
    return PlaylistsResponse.fromJson(json);
  }

  Future<PlaylistDetail> getPlaylist(
    String playlistId, {
    bool forceRefresh = false,
    void Function(PlaylistDetail fresh)? onRevalidated,
  }) async {
    final path = '/api/v1/playlists/${Uri.encodeComponent(playlistId)}';
    return cache.fetchJson<PlaylistDetail>(
      SwrCache.keyFor(path),
      () => requestJson(path),
      PlaylistDetail.fromJson,
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<PlaylistDetail> createPlaylist({
    required String name,
    String? description,
    List<String>? trackIds,
    List<PlaylistTrackInput>? tracks,
    bool syncToQobuz = false,
  }) async {
    final json = await requestJson(
      '/api/v1/playlists',
      method: 'POST',
      body: {
        'name': name,
        'description': ?description,
        'trackIds': ?trackIds,
        'tracks': ?tracks?.map((t) => t.toJson()).toList(growable: false),
        if (syncToQobuz) 'syncToQobuz': true,
      },
    );
    return PlaylistDetail.fromJson(json);
  }

  /// Updates name/description and/or the Qobuz sync link atomically.
  Future<PlaylistDetail> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
    bool? syncToQobuz,
  }) async {
    final json = await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}',
      method: 'PATCH',
      body: {
        'name': ?name,
        'description': ?description,
        'syncToQobuz': ?syncToQobuz,
      },
    );
    return PlaylistDetail.fromJson(json);
  }

  Future<void> deletePlaylist(String playlistId) async {
    await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}',
      method: 'DELETE',
    );
  }

  /// Duplicates a playlist ("Copy to Local" for Qobuz mirrors). When
  /// [syncToQobuz] is true the copy is published to Qobuz too.
  Future<PlaylistDetail> copyPlaylist(
    String playlistId, {
    String? name,
    bool syncToQobuz = false,
  }) async {
    final json = await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}/copy',
      method: 'POST',
      body: {'name': ?name, if (syncToQobuz) 'syncToQobuz': true},
    );
    return PlaylistDetail.fromJson(json);
  }

  Future<PlaylistAddTracksResponse> addPlaylistTracks(
    String playlistId, {
    List<String>? trackIds,
    List<PlaylistTrackInput>? tracks,
    bool allowDuplicates = false,
  }) async {
    final json = await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}/tracks',
      method: 'POST',
      body: {
        'trackIds': ?trackIds,
        'tracks': ?tracks?.map((t) => t.toJson()).toList(growable: false),
        'allowDuplicates': allowDuplicates,
      },
    );
    return PlaylistAddTracksResponse.fromJson(json);
  }

  Future<PlaylistDetail> removePlaylistTrack(
    String playlistId,
    String itemId,
  ) async {
    final json = await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}'
      '/tracks/${Uri.encodeComponent(itemId)}',
      method: 'DELETE',
    );
    return PlaylistDetail.fromJson(json);
  }

  /// [toPosition] is a 0-based index into the reordered list (the server
  /// clamps it to `len - 1`), matching web's `idx - 1` / `idx + 1` moves.
  Future<PlaylistDetail> movePlaylistTrack(
    String playlistId,
    String itemId,
    int toPosition,
  ) async {
    final json = await requestJson(
      '/api/v1/playlists/${Uri.encodeComponent(playlistId)}'
      '/tracks/${Uri.encodeComponent(itemId)}/move',
      method: 'POST',
      body: {'toPosition': toPosition},
    );
    return PlaylistDetail.fromJson(json);
  }

  /// Model-assisted continuation suggestions. [exclude] lets Refresh return a
  /// fresh batch; the server caps it at 60 ids.
  Future<PlaylistSuggestionsResponse> getPlaylistSuggestions(
    String playlistId, {
    int? limit,
    PlaylistSuggestScope? scope,
    List<String>? exclude,
    bool forceRefresh = false,
    void Function(PlaylistSuggestionsResponse fresh)? onRevalidated,
  }) async {
    final path =
        '/api/v1/playlists/${Uri.encodeComponent(playlistId)}/suggestions';
    final query = {
      'limit': ?limit,
      if (scope != null) 'scope': scope.name,
      if (exclude != null && exclude.isNotEmpty) 'exclude': exclude.join(','),
    };
    return cache.fetchJson<PlaylistSuggestionsResponse>(
      SwrCache.keyFor(path, query),
      () => requestJson(path, query: query),
      PlaylistSuggestionsResponse.fromJson,
      // Refresh relies on a fresh `exclude` each call; keep it short-lived.
      staleAfter: SwrTtl.discover,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  // Library Intelligence & Recommendations

  Future<EnrichmentStatus> getEnrichmentStatus() async {
    final json = await requestJson('/api/v1/library/enrichment');
    return EnrichmentStatus.fromJson(json);
  }

  Future<EnrichmentStatus> runEnrichment({bool retryFailed = false}) async {
    final json = await requestJson(
      '/api/v1/library/enrichment/run',
      method: 'POST',
      query: retryFailed ? {'retryFailed': 'true'} : null,
    );
    return EnrichmentStatus.fromJson(json);
  }

  Future<RecommendStatus> getRecommendStatus() async {
    final json = await requestJson('/api/v1/recommendations/status');
    return RecommendStatus.fromJson(json);
  }

  Future<RecommendStatus> updateRecommendConfig({
    bool? enabled,
    RecommendBundleVariant? variant,
  }) async {
    final json = await requestJson(
      '/api/v1/recommendations/config',
      method: 'PUT',
      body: {'enabled': ?enabled, if (variant != null) 'variant': variant.name},
    );
    return RecommendStatus.fromJson(json);
  }

  // Qobuz & remote library
  Uri qobuzOAuthStartUri() => _buildUri('/api/v1/qobuz/oauth/start');

  Future<QobuzStatus> qobuzStatus() async {
    final json = await requestJson('/api/v1/qobuz/status');
    return QobuzStatus.fromJson(json);
  }

  Future<QobuzStatus> qobuzLogin({
    String? authToken,
    String? email,
    String? password,
    String? appId,
    String? appSecret,
  }) async {
    final json = await requestJson(
      '/api/v1/qobuz/login',
      method: 'POST',
      body: {
        if (authToken != null && authToken.isNotEmpty) 'authToken': authToken,
        if (email != null && email.isNotEmpty) 'email': email,
        if (password != null && password.isNotEmpty) 'password': password,
        if (appId != null && appId.isNotEmpty) 'appId': appId,
        if (appSecret != null && appSecret.isNotEmpty) 'appSecret': appSecret,
      },
    );
    cache.invalidateByPrefix('/api/v1/qobuz');
    cache.invalidateByPrefix('/api/v1/discover');
    cache.markStaleByPrefix('/api/v1/library');
    return QobuzStatus.fromJson(json);
  }

  Future<QobuzStatus> qobuzLogout() async {
    final json = await requestJson('/api/v1/qobuz/session', method: 'DELETE');
    cache.invalidateByPrefix('/api/v1/qobuz');
    cache.invalidateByPrefix('/api/v1/discover');
    cache.markStaleByPrefix('/api/v1/library');
    return QobuzStatus.fromJson(json);
  }

  Future<LibraryStatus> syncLibrary({
    String provider = 'all',
    bool wait = false,
  }) async {
    final json = await requestJson(
      '/api/v1/library/sync',
      method: 'POST',
      query: {'provider': provider, if (wait) 'wait': 'true'},
    );
    cache.markStaleByPrefix('/api/v1/library');
    return LibraryStatus.fromJson(json);
  }

  Future<QobuzSearchResult> qobuzSearch(
    String query, {
    int limit = 10,
    int offset = 0,
    bool forceRefresh = false,
    void Function(QobuzSearchResult fresh)? onRevalidated,
  }) {
    final params = <String, Object?>{
      'q': query,
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchJson<QobuzSearchResult>(
      SwrCache.keyFor('/api/v1/qobuz/search', params),
      () => requestJson('/api/v1/qobuz/search', query: params),
      QobuzSearchResult.fromJson,
      staleAfter: SwrTtl.qobuz,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<QobuzArtistDetail> qobuzArtist({
    int? id,
    String? name,
    int limit = 40,
    bool forceRefresh = false,
    void Function(QobuzArtistDetail fresh)? onRevalidated,
  }) {
    final params = <String, Object?>{'id': id, 'name': name, 'limit': limit};
    return cache.fetchJson<QobuzArtistDetail>(
      SwrCache.keyFor('/api/v1/qobuz/artist', params),
      () => requestJson('/api/v1/qobuz/artist', query: params),
      QobuzArtistDetail.fromJson,
      staleAfter: SwrTtl.qobuz,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<Album> qobuzAlbum(
    String id, {
    bool forceRefresh = false,
    void Function(Album fresh)? onRevalidated,
  }) {
    final path = '/api/v1/qobuz/albums/${Uri.encodeComponent(id)}';
    return cache.fetchJson<Album>(
      SwrCache.keyFor(path),
      () => requestJson(path),
      Album.fromJson,
      staleAfter: SwrTtl.qobuz,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<Album> addRemoteAlbum(String provider, String externalId) async {
    final json = await requestJson(
      '/api/v1/library/remote/albums',
      method: 'POST',
      body: {'provider': provider, 'externalId': externalId},
    );
    cache.invalidateByPrefix('/api/v1/library');
    cache.invalidateByPrefix('/api/v1/qobuz/album');
    cache.markStaleByPrefix('/api/v1/discover');
    cache.markStaleByPrefix('/api/v1/qobuz/artist');
    return Album.fromJson(json);
  }

  Future<void> removeRemoteAlbum(String id) async {
    await requestJson(
      '/api/v1/library/remote/albums/${Uri.encodeComponent(id)}',
      method: 'DELETE',
    );
    cache.invalidateByPrefix('/api/v1/library');
    cache.invalidateByPrefix('/api/v1/qobuz/album');
    cache.markStaleByPrefix('/api/v1/discover');
    cache.markStaleByPrefix('/api/v1/qobuz/artist');
  }

  Future<Track> addRemoteTrack(String provider, String externalId) async {
    final json = await requestJson(
      '/api/v1/library/remote/tracks',
      method: 'POST',
      body: {'provider': provider, 'externalId': externalId},
    );
    cache.invalidateByPrefix('/api/v1/library');
    return Track.fromJson(json);
  }

  Future<void> removeRemoteTrack(String id) async {
    await requestJson(
      '/api/v1/library/remote/tracks/${Uri.encodeComponent(id)}',
      method: 'DELETE',
    );
    cache.invalidateByPrefix('/api/v1/library');
  }

  Future<void> groupVersions(List<String> albumIds) async {
    await requestJson(
      '/api/v1/library/versions/group',
      method: 'POST',
      body: {'albumIds': albumIds},
    );
    cache.invalidateByPrefix('/api/v1/library');
  }

  Future<void> ungroupVersion(String albumId) async {
    await requestJson(
      '/api/v1/library/albums/${Uri.encodeComponent(albumId)}/version-group',
      method: 'DELETE',
    );
    cache.invalidateByPrefix('/api/v1/library');
  }

  Future<Album> setPrimaryVersion(String albumId) async {
    final json = await requestJson(
      '/api/v1/library/albums/${Uri.encodeComponent(albumId)}/primary',
      method: 'POST',
    );
    cache.invalidateByPrefix('/api/v1/library');
    return Album.fromJson(json);
  }

  Future<List<GenreSummary>> listLibraryGenres({
    String? source,
    String? provider,
    bool forceRefresh = false,
    void Function(List<GenreSummary> fresh)? onRevalidated,
  }) {
    final query = <String, Object?>{
      if (source != null && source != 'all') 'source': source,
      'provider': provider,
    };
    return cache.fetchJson<List<GenreSummary>>(
      SwrCache.keyFor('/api/v1/library/genres', query),
      () => requestJson('/api/v1/library/genres', query: query),
      (json) {
        final items = (json['items'] as List<dynamic>?) ?? const [];
        return items
            .map((raw) {
              if (raw is Map<String, dynamic>) {
                return GenreSummary.fromJson(raw);
              }
              if (raw is String && raw.isNotEmpty) {
                return GenreSummary(name: raw, albumCount: 0, trackCount: 0);
              }
              return null;
            })
            .whereType<GenreSummary>()
            .where((g) => g.name.isNotEmpty)
            .toList(growable: false);
      },
      staleAfter: SwrTtl.library,
      forceRefresh: forceRefresh,
      onRevalidated: onRevalidated,
    );
  }

  Future<ZoneSnapshot> connectRenderer(String url) => connectZone(url);

  // Live SSE events
  SseConnection subscribeEvents(TacetEventHandlers handlers) {
    final connection = SseConnection(
      uri: _buildUri('/api/v1/events'),
      // Share this client's HTTP stack so SSE honors the same custom client
      // (mocks in tests, pinned certs/proxies in production) as REST calls.
      httpClient: _httpClient,
      onOpen: handlers.onOpen,
      onError: handlers.onError,
      onFrame: (frame) {
        if (frame.event == 'resync') {
          handlers.onResync?.call();
          return;
        }
        Map<String, dynamic> data;
        try {
          final parsed = jsonDecode(frame.data);
          if (parsed is! Map<String, dynamic>) {
            handlers.onResync?.call();
            return;
          }
          data = parsed;
        } catch (_) {
          handlers.onResync?.call();
          return;
        }

        switch (frame.event) {
          case 'snapshot':
            handlers.onSnapshot?.call(SnapshotEvent.fromJson(data));
          case 'zone.playback':
            handlers.onPlayback?.call(PlaybackEvent.fromJson(data));
          case 'zone.volume':
            handlers.onVolume?.call(VolumeEvent.fromJson(data));
          case 'zone.queue':
            handlers.onQueue?.call(QueueEvent.fromJson(data));
          case 'zone.error':
            handlers.onZoneError?.call(ZoneErrorEvent.fromJson(data));
          case 'zones.updated':
            final zones = ((data['zones'] as List<dynamic>?) ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(ZoneSnapshot.fromJson)
                .toList(growable: false);
            handlers.onZonesUpdated?.call(zones);
          case 'settings.updated':
            handlers.onSettingsUpdated?.call(TacetSettings.fromJson(data));
          case 'qobuz.status':
            handlers.onQobuzStatus?.call(QobuzStatus.fromJson(data));
          case 'library.updated':
            handlers.onLibraryUpdated?.call(LibraryStatus.fromJson(data));
          case 'enrichment.status':
            handlers.onEnrichmentStatus?.call(EnrichmentStatus.fromJson(data));
          case 'recommendations.status':
            handlers.onRecommendStatus?.call(RecommendStatus.fromJson(data));
          case 'playlists.updated':
            handlers.onPlaylistsUpdated?.call(
              PlaylistsUpdatedEvent.fromJson(data),
            );
        }
      },
    );
    connection.start();
    return connection;
  }

  // -------------------------------------------------------------------------
  // On-device player registration & command stream (/api/v1/players)
  // -------------------------------------------------------------------------

  Future<PlayerRegistration> registerPlayer({
    required String playerId,
    required String name,
    required String model,
    required String manufacturer,
    required List<String> codecs,
    String? existingToken,
    bool hasVolume = true,
    bool supportsSetNext = true,
    bool supportsSeek = true,
    bool preferRelativeMedia = true,
    String qobuzDelivery = 'force',
    int gracePeriodSec = 60,
  }) async {
    final json = await requestJson(
      '/api/v1/players',
      method: 'POST',
      headers: existingToken != null && existingToken.isNotEmpty
          ? {'Authorization': 'Bearer $existingToken'}
          : null,
      body: {
        'playerId': playerId,
        'name': name,
        'model': model,
        'manufacturer': manufacturer,
        'codecs': codecs,
        'hasVolume': hasVolume,
        'supportsSetNext': supportsSetNext,
        'supportsSeek': supportsSeek,
        'preferRelativeMedia': preferRelativeMedia,
        'qobuzDelivery': qobuzDelivery,
        'gracePeriodSec': gracePeriodSec,
      },
    );
    return PlayerRegistration.fromJson(json);
  }

  Future<RendererInfo> updatePlayer(
    String zoneId,
    String token, {
    String? name,
  }) async {
    final json = await requestJson(
      '/api/v1/players/${Uri.encodeComponent(zoneId)}',
      method: 'PATCH',
      headers: {'Authorization': 'Bearer $token'},
      body: {'name': ?name},
    );
    return RendererInfo.fromJson(
      (json['renderer'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> unregisterPlayer(String zoneId, String token) async {
    await requestJson(
      '/api/v1/players/${Uri.encodeComponent(zoneId)}',
      method: 'DELETE',
      headers: {'Authorization': 'Bearer $token'},
    );
  }

  /// Posts a player state report / command ack. The server abandons a
  /// command it cannot ack within ~10 s, so these requests time out well
  /// before the default REST timeout instead of piling up on a dead link.
  Future<void> reportPlayerState(
    String zoneId,
    String token,
    PlayerStateReport report, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    await requestJson(
      '/api/v1/players/${Uri.encodeComponent(zoneId)}/state',
      method: 'POST',
      headers: {'Authorization': 'Bearer $token'},
      body: report.toJson(),
      timeout: timeout,
    );
  }

  SseConnection connectPlayerCommands({
    required String zoneId,
    required String token,
    void Function()? onConnected,
    required void Function(PlayerCommand command) onCommand,
    void Function()? onReplaced,
    void Function(Object error)? onError,
    void Function()? onDone,
  }) {
    final uri = _buildUri(
      '/api/v1/players/${Uri.encodeComponent(zoneId)}/commands',
    );
    final connection = SseConnection(
      uri: uri,
      headers: {'Authorization': 'Bearer $token'},
      autoReconnect: false,
      onError: onError,
      onDone: onDone,
      onFrame: (frame) {
        if (frame.event == 'connected') {
          onConnected?.call();
          return;
        }
        if (frame.event == 'replaced') {
          onReplaced?.call();
          return;
        }
        if (frame.event == 'command') {
          try {
            final decoded = jsonDecode(frame.data);
            if (decoded is Map<String, dynamic>) {
              onCommand(PlayerCommand.fromJson(decoded));
            }
          } catch (_) {
            // Ignore malformed command frames.
          }
        }
      },
    );
    connection.start();
    return connection;
  }

  void close() {
    cache.dispose();
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}

TacetApiException _parseApiError(int status, Object? decoded, String rawText) {
  if (decoded is Map<String, dynamic> && decoded.containsKey('error')) {
    final err = decoded['error'];
    if (err is Map<String, dynamic>) {
      return TacetApiException(
        status: status,
        code: err['code'] as String? ?? 'HTTP_$status',
        message: err['message'] as String? ?? 'HTTP $status',
        retryable: err['retryable'] as bool? ?? false,
        details: err['details'] as Map<String, dynamic>?,
      );
    }
    if (err is String) {
      return TacetApiException(
        status: status,
        code: 'HTTP_$status',
        message: err,
        retryable: status >= 500,
      );
    }
  }
  return TacetApiException(
    status: status,
    code: 'HTTP_$status',
    message: rawText.trim().isNotEmpty ? rawText.trim() : 'HTTP $status',
    retryable: status >= 500,
  );
}
