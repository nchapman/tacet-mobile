import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import '../ui/ui.dart';
import 'album_art.dart';
import 'prefetch_intent_region.dart';

class AlbumCard extends ConsumerWidget {
  const AlbumCard({
    super.key,
    required this.album,
    required this.onTap,
    this.showInLibraryBadge = false,
  });

  final Album album;
  final VoidCallback onTap;
  final bool showInLibraryBadge;

  bool get _isDsd => (album.maxSampleRate ?? 0) >= 2822400;

  bool get _isHiRes =>
      _isDsd ||
      (album.maxBitDepth ?? 0) > 16 ||
      (album.maxSampleRate ?? 0) > 48000;

  static final _pressable = BoxStyler()
      .borderRadius(.all(TacetTokens.radiusLg()))
      .onPressed(.scale(0.97))
      .animate(.easeOut(const Duration(milliseconds: 130)));

  static const _titleTextStyle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    color: TacetColors.foreground,
  );

  static const _artistTextStyle = TextStyle(
    fontSize: 12,
    color: TacetColors.mutedForeground,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PrefetchIntentRegion(
      onIntent: () => ref.read(prefetcherProvider)?.prefetchAlbum(album),
      child: PressableBox(
        style: _pressable,
        onPress: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AlbumArt(
                  artworkUrl: album.artworkUrl,
                  borderRadius: TacetRadius.md,
                ),
                if (showInLibraryBadge && album.inLibrary == true)
                  const Positioned(
                    left: 7,
                    top: 7,
                    child: TacetBadge.local(label: 'Library'),
                  ),
                if ((album.versionCount ?? 0) > 1)
                  Positioned(
                    left: 7,
                    bottom: 7,
                    child: TacetBadge.muted(
                      label: '${album.versionCount} versions',
                    ),
                  ),
                if (_isHiRes)
                  Positioned(
                    right: 7,
                    bottom: 7,
                    child: TacetBadge.hiRes(label: _isDsd ? 'DSD' : 'HI-RES'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _titleTextStyle,
            ),
            const SizedBox(height: 2),
            Text(
              album.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _artistTextStyle,
            ),
          ],
        ),
      ),
    );
  }
}
