import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Shared disk image cache for album artwork, artist portraits, and UltraBlur
/// color extraction.
///
/// The default [DefaultCacheManager] caps disk storage at 200 objects, which
/// constantly evicts artwork in medium/large music libraries. This manager
/// retains up to 2,000 covers for 30 days so scrolling and tab switching hit
/// disk immediately instead of re-fetching over the network.
class TacetImageCacheManager extends CacheManager with ImageCacheManager {
  TacetImageCacheManager._()
    : super(
        Config(
          key,
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 2000,
        ),
      );

  static const String key = 'tacetArtworkCache';

  static final TacetImageCacheManager instance = TacetImageCacheManager._();
}
