// Enrichment, taste profile and recommendation status.
//
// Split out of models.dart; import that barrel for the full set.

import 'enums.dart';

class EnrichmentStatus {
  const EnrichmentStatus({
    required this.enabled,
    required this.running,
    required this.totalAlbums,
    required this.matchedAlbums,
    required this.partialAlbums,
    required this.unmatchedAlbums,
    required this.failedAlbums,
    required this.pendingAlbums,
    this.lastRunAt,
    this.lastError,
  });

  final bool enabled;
  final bool running;
  final int totalAlbums;
  final int matchedAlbums;
  final int partialAlbums;
  final int unmatchedAlbums;
  final int failedAlbums;
  final int pendingAlbums;
  final String? lastRunAt;
  final String? lastError;

  factory EnrichmentStatus.fromJson(Map<String, dynamic> json) {
    return EnrichmentStatus(
      enabled: json['enabled'] as bool? ?? false,
      running: json['running'] as bool? ?? false,
      totalAlbums: (json['totalAlbums'] as num?)?.toInt() ?? 0,
      matchedAlbums: (json['matchedAlbums'] as num?)?.toInt() ?? 0,
      partialAlbums: (json['partialAlbums'] as num?)?.toInt() ?? 0,
      unmatchedAlbums: (json['unmatchedAlbums'] as num?)?.toInt() ?? 0,
      failedAlbums: (json['failedAlbums'] as num?)?.toInt() ?? 0,
      pendingAlbums: (json['pendingAlbums'] as num?)?.toInt() ?? 0,
      lastRunAt: json['lastRunAt'] as String?,
      lastError: json['lastError'] as String?,
    );
  }
}

class RecommendDownloadProgress {
  const RecommendDownloadProgress({
    required this.currentFile,
    required this.completedFiles,
    required this.totalFiles,
    required this.downloadedBytes,
    required this.totalBytes,
  });

  final String currentFile;
  final int completedFiles;
  final int totalFiles;
  final int downloadedBytes;
  final int totalBytes;

  factory RecommendDownloadProgress.fromJson(Map<String, dynamic> json) {
    return RecommendDownloadProgress(
      currentFile: json['currentFile'] as String? ?? '',
      completedFiles: (json['completedFiles'] as num?)?.toInt() ?? 0,
      totalFiles: (json['totalFiles'] as num?)?.toInt() ?? 0,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

class TasteClusterSummary {
  const TasteClusterSummary({
    required this.weight,
    required this.itemCount,
    this.topGenres = const [],
  });

  final double weight;
  final int itemCount;
  final List<String> topGenres;

  factory TasteClusterSummary.fromJson(Map<String, dynamic> json) {
    return TasteClusterSummary(
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      topGenres: ((json['topGenres'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class TasteProfileSummary {
  const TasteProfileSummary({
    required this.itemCount,
    this.clusters = const [],
  });

  final int itemCount;
  final List<TasteClusterSummary> clusters;

  factory TasteProfileSummary.fromJson(Map<String, dynamic> json) {
    return TasteProfileSummary(
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      clusters: ((json['clusters'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TasteClusterSummary.fromJson)
          .toList(growable: false),
    );
  }
}

class RecommendStatus {
  const RecommendStatus({
    required this.enabled,
    required this.variant,
    required this.approxSizeMb,
    required this.bundleReady,
    required this.loaded,
    required this.loading,
    required this.downloading,
    required this.hasVibe,
    required this.hasAcarec,
    this.modelVersion,
    this.downloadProgress,
    this.tasteProfile,
    this.lastError,
  });

  final bool enabled;
  final RecommendBundleVariant variant;
  final int approxSizeMb;
  final bool bundleReady;
  final bool loaded;
  final bool loading;
  final bool downloading;
  final bool hasVibe;
  final bool hasAcarec;
  final String? modelVersion;
  final RecommendDownloadProgress? downloadProgress;
  final TasteProfileSummary? tasteProfile;
  final String? lastError;

  factory RecommendStatus.fromJson(Map<String, dynamic> json) {
    final dlMap = json['downloadProgress'] as Map<String, dynamic>?;
    final tpMap = json['tasteProfile'] as Map<String, dynamic>?;
    return RecommendStatus(
      enabled: json['enabled'] as bool? ?? false,
      variant: RecommendBundleVariant.fromJson(json['variant'] as String?),
      approxSizeMb: (json['approxSizeMb'] as num?)?.toInt() ?? 0,
      bundleReady: json['bundleReady'] as bool? ?? false,
      loaded: json['loaded'] as bool? ?? false,
      loading: json['loading'] as bool? ?? false,
      downloading: json['downloading'] as bool? ?? false,
      hasVibe: json['hasVibe'] as bool? ?? false,
      hasAcarec: json['hasAcarec'] as bool? ?? false,
      modelVersion: json['modelVersion'] as String?,
      downloadProgress: dlMap != null
          ? RecommendDownloadProgress.fromJson(dlMap)
          : null,
      tasteProfile: tpMap != null ? TasteProfileSummary.fromJson(tpMap) : null,
      lastError: json['lastError'] as String?,
    );
  }
}
