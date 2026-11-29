import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import '../ui/ui.dart';
import 'album_art.dart';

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

  void _onPrefetchIntent(BuildContext context, WidgetRef ref) {
    ref.read(prefetcherProvider)?.prefetchAlbum(album);
    final artUrl = album.artworkUrl;
    if (artUrl == null || artUrl.isEmpty) return;
    final client = ref.read(tacetClientProvider);
    final resolved = client != null ? client.resolveUrl(artUrl) : artUrl;
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      unawaited(
        precacheImage(
          CachedNetworkImageProvider(resolved, maxWidth: 600, maxHeight: 600),
          context,
        ).catchError((Object _) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onPrefetchIntent(context, ref),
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
