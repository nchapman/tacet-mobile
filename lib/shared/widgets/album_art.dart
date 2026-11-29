import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cache/image_cache_manager.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import 'ambient_backdrop.dart';

class AlbumArt extends ConsumerWidget {
  const AlbumArt({
    super.key,
    required this.artworkUrl,
    this.size,
    this.borderRadius = TacetRadius.md,
    this.placeholderIcon = LucideIcons.disc3,
    this.highRes = false,
  });

  final String? artworkUrl;
  final double? size;
  final double borderRadius;
  final IconData placeholderIcon;
  final bool highRes;

  /// Canonical RAM decode widths so every widget displaying standard (`?w=400`)
  /// artwork shares the exact same Flutter [ImageCache] entry (Home cards,
  /// Albums grid, Search, Queue, MiniPlayer) instead of fragmenting by widget
  /// pixel size.
  static const int _standardMemCacheWidth = 400;
  static const int _largeMemCacheWidth = 800;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(tacetClientProvider);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final requestLarge = highRes && (size == null || size! * dpr > 450);
    final smallResolved = client != null
        ? resolveArtworkUrl(artworkUrl, client.resolveUrl, large: false)
        : (artworkUrl ?? '');
    final resolved = requestLarge && client != null
        ? resolveArtworkUrl(artworkUrl, client.resolveUrl, large: true)
        : smallResolved;

    final targetPx = requestLarge
        ? _largeMemCacheWidth
        : _standardMemCacheWidth;
    final hasSmallFallback =
        requestLarge && smallResolved.isNotEmpty && smallResolved != resolved;

    final child = resolved.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: resolved,
            cacheManager: TacetImageCacheManager.instance,
            memCacheWidth: targetPx,
            fadeInDuration: const Duration(milliseconds: 60),
            fadeOutDuration: Duration.zero,
            useOldImageOnUrlChange: true,
            fit: BoxFit.cover,
            placeholder: (_, _) => hasSmallFallback
                ? CachedNetworkImage(
                    imageUrl: smallResolved,
                    cacheManager: TacetImageCacheManager.instance,
                    memCacheWidth: _standardMemCacheWidth,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        const ColoredBox(color: TacetColors.card),
                    errorWidget: (_, _, _) =>
                        const ColoredBox(color: TacetColors.card),
                  )
                : const ColoredBox(color: TacetColors.card),
            errorWidget: (_, _, _) => _Placeholder(icon: placeholderIcon),
          )
        : _Placeholder(icon: placeholderIcon);

    final radius = BorderRadius.circular(borderRadius);
    final clipped = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: TacetColors.card, borderRadius: radius),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: TacetColors.border),
        borderRadius: radius,
      ),
      child: child,
    );

    if (size != null) {
      return SizedBox.square(dimension: size, child: clipped);
    }
    return AspectRatio(aspectRatio: 1, child: clipped);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: TacetColors.card,
      alignment: Alignment.center,
      child: Icon(icon, color: TacetColors.subtleForeground, size: 28),
    );
  }
}
