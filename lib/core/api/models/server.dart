// Server-level settings and status shapes.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';

class TacetApiException implements Exception {
  const TacetApiException({
    required this.status,
    required this.code,
    required this.message,
    this.retryable = false,
    this.details,
  });

  final int status;
  final String code;
  final String message;
  final bool retryable;
  final Map<String, dynamic>? details;

  @override
  String toString() => 'TacetApiException($status, $code): $message';
}

class ServerCapabilities {
  const ServerCapabilities({
    required this.localLibrary,
    required this.qobuz,
    required this.gena,
  });

  final bool localLibrary;
  final bool qobuz;
  final bool gena;

  factory ServerCapabilities.fromJson(Map<String, dynamic> json) {
    return ServerCapabilities(
      localLibrary: json['localLibrary'] as bool? ?? false,
      qobuz: json['qobuz'] as bool? ?? false,
      gena: json['gena'] as bool? ?? false,
    );
  }
}

class ServerInfo {
  const ServerInfo({
    required this.name,
    required this.version,
    required this.apiVersion,
    required this.capabilities,
    this.hostname,
    this.serverId,
    this.tailscaleUrl,
  });

  final String name;
  final String version;
  final int apiVersion;
  final ServerCapabilities capabilities;
  final String? hostname;
  final String? serverId;
  final String? tailscaleUrl;

  factory ServerInfo.fromJson(Map<String, dynamic> json) {
    final hostname = (json['hostname'] as String?)?.trim();
    final serverId = (json['serverId'] as String?)?.trim();
    final tailscaleUrl = (json['tailscaleUrl'] as String?)?.trim();
    return ServerInfo(
      name: json['name'] as String? ?? '',
      version: json['version'] as String? ?? '',
      apiVersion: (json['apiVersion'] as num?)?.toInt() ?? 0,
      capabilities: ServerCapabilities.fromJson(
        (json['capabilities'] as Map<String, dynamic>?) ?? const {},
      ),
      hostname: hostname != null && hostname.isNotEmpty ? hostname : null,
      serverId: serverId != null && serverId.isNotEmpty ? serverId : null,
      tailscaleUrl: tailscaleUrl != null && tailscaleUrl.isNotEmpty
          ? tailscaleUrl
          : null,
    );
  }
}

class TacetSettings {
  const TacetSettings({
    required this.streamMode,
    required this.qobuzMaxQuality,
    this.transcodeAvailable,
    this.libraryWatchEnabled,
    this.libraryScanIntervalMin,
  });

  final StreamMode streamMode;
  final String qobuzMaxQuality;
  final bool? transcodeAvailable;
  final bool? libraryWatchEnabled;
  final int? libraryScanIntervalMin;

  factory TacetSettings.fromJson(Map<String, dynamic> json) {
    return TacetSettings(
      streamMode: StreamMode.fromJson(json['streamMode'] as String?),
      qobuzMaxQuality: json['qobuzMaxQuality'] as String? ?? 'flac_24_192',
      transcodeAvailable: json['transcodeAvailable'] as bool?,
      libraryWatchEnabled: json['libraryWatchEnabled'] as bool?,
      libraryScanIntervalMin: (json['libraryScanIntervalMin'] as num?)?.toInt(),
    );
  }
}

class ProviderSyncStatus {
  const ProviderSyncStatus({
    required this.provider,
    required this.sourceType,
    required this.connected,
    required this.syncing,
    required this.albums,
    required this.tracks,
    this.lastSyncAt,
    this.lastError,
  });

  final String provider;
  final String sourceType;
  final bool connected;
  final bool syncing;
  final int albums;
  final int tracks;
  final String? lastSyncAt;
  final String? lastError;

  factory ProviderSyncStatus.fromJson(Map<String, dynamic> json) {
    return ProviderSyncStatus(
      provider: json['provider'] as String? ?? '',
      sourceType: json['sourceType'] as String? ?? 'remote',
      connected: json['connected'] as bool? ?? false,
      syncing: json['syncing'] as bool? ?? false,
      albums: (json['albums'] as num?)?.toInt() ?? 0,
      tracks: (json['tracks'] as num?)?.toInt() ?? 0,
      lastSyncAt: json['lastSyncAt'] as String?,
      lastError: json['lastError'] as String?,
    );
  }
}

class LibraryStatus {
  const LibraryStatus({
    required this.configured,
    required this.scanning,
    required this.tracks,
    required this.albums,
    required this.etag,
    this.localTracks,
    this.localAlbums,
    this.remoteTracks,
    this.remoteAlbums,
    this.missingTracks,
    this.missingAlbums,
    this.providers = const [],
  });

  final bool configured;
  final bool scanning;
  final int tracks;
  final int albums;
  final int? localTracks;
  final int? localAlbums;
  final int? remoteTracks;
  final int? remoteAlbums;
  final int? missingTracks;
  final int? missingAlbums;
  final List<ProviderSyncStatus> providers;
  final String etag;

  factory LibraryStatus.fromJson(Map<String, dynamic> json) {
    return LibraryStatus(
      configured: json['configured'] as bool? ?? false,
      scanning: json['scanning'] as bool? ?? false,
      tracks: (json['tracks'] as num?)?.toInt() ?? 0,
      albums: (json['albums'] as num?)?.toInt() ?? 0,
      localTracks: (json['localTracks'] as num?)?.toInt(),
      localAlbums: (json['localAlbums'] as num?)?.toInt(),
      remoteTracks: (json['remoteTracks'] as num?)?.toInt(),
      remoteAlbums: (json['remoteAlbums'] as num?)?.toInt(),
      missingTracks: (json['missingTracks'] as num?)?.toInt(),
      missingAlbums: (json['missingAlbums'] as num?)?.toInt(),
      providers: ((json['providers'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProviderSyncStatus.fromJson)
          .toList(growable: false),
      etag: json['etag'] as String? ?? '',
    );
  }
}
