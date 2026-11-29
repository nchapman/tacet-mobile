import 'package:flutter/widgets.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import '../ui/ui.dart';
import 'album_art.dart';

class AlbumCard extends StatelessWidget {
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

  static final _titleStyle = TextStyler()
      .fontSize(13.5)
      .fontWeight(.w500)
      .color(TacetTokens.foreground())
      .maxLines(1)
      .overflow(.ellipsis);

  static final _artistStyle = TextStyler()
      .fontSize(12)
      .color(TacetTokens.mutedForeground())
      .maxLines(1)
      .overflow(.ellipsis);

  @override
  Widget build(BuildContext context) {
    return PressableBox(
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
          _titleStyle(album.title),
          const SizedBox(height: 2),
          _artistStyle(album.artist),
        ],
      ),
    );
  }
}
