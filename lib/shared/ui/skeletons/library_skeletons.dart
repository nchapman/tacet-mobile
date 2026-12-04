import 'package:flutter/widgets.dart';

import '../../../core/layout/breakpoints.dart';
import '../../../core/theme/tacet_theme.dart';
import '../tacet_skeleton.dart';

/// Skeleton matching [AlbumCard]'s exact aspect ratio and text-line rhythm
/// (`AspectRatio(1)` + 8dp + title + 4dp + subtitle) for zero layout shift.
class AlbumCardSkeleton extends StatelessWidget {
  const AlbumCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    // The cover may only use the height the grid cell leaves after the two
    // text bars, so a narrow cell never overflows: the square just shrinks.
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: TacetSkeletonBox(borderRadius: TacetRadius.lg),
          ),
        ),
        SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.78,
          child: TacetSkeletonBox(height: 13, borderRadius: 4),
        ),
        SizedBox(height: 6),
        FractionallySizedBox(
          widthFactor: 0.52,
          child: TacetSkeletonBox(height: 11, borderRadius: 4),
        ),
      ],
    );
  }
}

/// Sliver album grid skeleton matching `AlbumsScreen` & `DiscoverShelfScreen`.
class SliverAlbumGridSkeleton extends StatelessWidget {
  const SliverAlbumGridSkeleton({
    super.key,
    required this.crossAxisCount,
    required this.horizontalPadding,
    this.itemCount = 12,
    this.bottomPadding = 104,
  });

  final int crossAxisCount;
  final double horizontalPadding;
  final int itemCount;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: TacetShimmerScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            16,
            horizontalPadding,
            bottomPadding,
          ),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 18,
              crossAxisSpacing: 14,
              childAspectRatio: 0.74,
            ),
            itemCount: itemCount,
            itemBuilder: (_, _) => const AlbumCardSkeleton(),
          ),
        ),
      ),
    );
  }
}

/// Scrollable album grid skeleton for screens using a non-sliver body
/// (e.g., [HeavyRotationScreen], [DiscoverShelfScreen]).
class AlbumGridSkeleton extends StatelessWidget {
  const AlbumGridSkeleton({
    super.key,
    required this.crossAxisCount,
    required this.horizontalPadding,
    this.itemCount = 12,
    this.bottomPadding = 104,
  });

  final int crossAxisCount;
  final double horizontalPadding;
  final int itemCount;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return TacetShimmerScope(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          16,
          horizontalPadding,
          bottomPadding,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 18,
          crossAxisSpacing: 14,
          childAspectRatio: 0.74,
        ),
        itemCount: itemCount,
        itemBuilder: (_, _) => const AlbumCardSkeleton(),
      ),
    );
  }
}

/// Skeleton matching [HomeScreen]'s section headers and album card grids.
class HomeScreenSkeleton extends StatelessWidget {
  const HomeScreenSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final cols = TacetBreakpoints.albumGridColumns(contentWidth);
    final sectionItems = cols >= 4 ? cols : cols * 2;

    return TacetShimmerScope(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, isTablet ? 36 : 104),
        children: [
          for (var section = 0; section < 2; section++) ...[
            if (section > 0) const SizedBox(height: 28),
            const Row(
              children: [
                TacetSkeletonBox(width: 18, height: 18, borderRadius: 5),
                SizedBox(width: 8),
                TacetSkeletonBox(width: 140, height: 18, borderRadius: 5),
                Spacer(),
                TacetSkeletonBox(width: 52, height: 14, borderRadius: 4),
              ],
            ),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 18,
                crossAxisSpacing: 14,
                childAspectRatio: 0.74,
              ),
              itemCount: sectionItems,
              itemBuilder: (_, _) => const AlbumCardSkeleton(),
            ),
          ],
        ],
      ),
    );
  }
}

/// Skeleton matching [ArtistsScreen]'s avatar + name + album-count rows.
class ArtistListSkeleton extends StatelessWidget {
  const ArtistListSkeleton({
    super.key,
    required this.horizontalPadding,
    this.itemCount = 12,
  });

  final double horizontalPadding;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return TacetShimmerScope(
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          12,
          horizontalPadding,
          104,
        ),
        itemCount: itemCount,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const TacetSkeletonBox(
                width: 48,
                height: 48,
                shape: BoxShape.circle,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TacetSkeletonBox(
                      width: 120 + (i % 4) * 28,
                      height: 14,
                      borderRadius: 4,
                    ),
                    const SizedBox(height: 6),
                    const TacetSkeletonBox(
                      width: 72,
                      height: 11,
                      borderRadius: 4,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sliver skeleton matching [SongsScreen]'s track rows.
class SliverSongListSkeleton extends StatelessWidget {
  const SliverSongListSkeleton({
    super.key,
    required this.horizontalPadding,
    this.itemCount = 14,
  });

  final double horizontalPadding;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: TacetShimmerScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            104,
          ),
          child: Column(
            children: [
              for (var i = 0; i < itemCount; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const TacetSkeletonBox(
                        width: 42,
                        height: 42,
                        borderRadius: TacetRadius.sm,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TacetSkeletonBox(
                              width: 140 + (i % 4) * 32,
                              height: 13.5,
                              borderRadius: 4,
                            ),
                            const SizedBox(height: 6),
                            TacetSkeletonBox(
                              width: 96 + (i % 3) * 24,
                              height: 11.5,
                              borderRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const TacetSkeletonBox(
                        width: 34,
                        height: 11,
                        borderRadius: 4,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
