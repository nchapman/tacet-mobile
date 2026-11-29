import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Shared disk image cache for album artwork, artist portraits, and UltraBlur
/// color extraction.
///
/// The default [DefaultCacheManager] caps disk storage at 200 objects, which
/// constantly evicts artwork in medium/large music libraries. This manager
/// retains up to 2,000 covers for 30 days and enforces a minimum 30-day
/// freshness window for immutable artwork URLs (Tacet `/media/art/<hash>` and
/// Qobuz CDN covers) so short upstream `max-age` headers don't trigger daily
/// re-downloads.
class TacetImageCacheManager extends CacheManager with ImageCacheManager {
  TacetImageCacheManager._()
    : super(
        Config(
          key,
          stalePeriod: _minCacheAge,
          maxNrOfCacheObjects: 2000,
          fileService: _LongLivedArtworkFileService(),
        ),
      );

  static const String key = 'tacetArtworkCache';
  static const Duration _minCacheAge = Duration(days: 30);

  static final TacetImageCacheManager instance = TacetImageCacheManager._();

  /// Returns true for content-addressed / immutable artwork URLs whose bytes
  /// never change for a given URL.
  @visibleForTesting
  static bool isImmutableArtworkUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    if (uri.path.contains('/media/art/')) return true;
    final host = uri.host.toLowerCase();
    return host == 'static.qobuz.com' || host.endsWith('.qobuz.com');
  }
}

/// Wraps [HttpFileService] so immutable artwork URLs are retained on disk for
/// at least 30 days even when upstream CDN headers specify a shorter
/// `Cache-Control: max-age`. Non-allowlisted URLs honor upstream freshness.
class _LongLivedArtworkFileService extends FileService {
  _LongLivedArtworkFileService({HttpFileService? inner})
    : _inner = inner ?? HttpFileService();

  final HttpFileService _inner;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await _inner.get(url, headers: headers);
    if (!TacetImageCacheManager.isImmutableArtworkUrl(url)) {
      return response;
    }
    return _LongLivedFileServiceResponse(response);
  }
}

class _LongLivedFileServiceResponse implements FileServiceResponse {
  _LongLivedFileServiceResponse(this._inner);

  final FileServiceResponse _inner;

  @override
  Stream<List<int>> get content => _inner.content;

  @override
  int? get contentLength => _inner.contentLength;

  @override
  int get statusCode => _inner.statusCode;

  @override
  DateTime get validTill {
    final upstream = _inner.validTill;
    if (_inner.statusCode != 200) return upstream;
    final minValid = DateTime.now().add(TacetImageCacheManager._minCacheAge);
    return upstream.isAfter(minValid) ? upstream : minValid;
  }

  @override
  String? get eTag => _inner.eTag;

  @override
  String get fileExtension => _inner.fileExtension;
}
