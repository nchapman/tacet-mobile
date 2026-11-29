import 'package:flutter/widgets.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/tacet_theme.dart';

/// Provides a single shared pulsing shimmer [Animation] for all descendant
/// [TacetSkeletonBox] widgets, avoiding per-box [AnimationController] tickers
/// and redundant per-box [RepaintBoundary] GPU layers.
class TacetShimmerScope extends StatefulWidget {
  const TacetShimmerScope({super.key, required this.child});

  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_TacetShimmerInherited>()
        ?.notifier;
  }

  @override
  State<TacetShimmerScope> createState() => _TacetShimmerScopeState();
}

class _TacetShimmerScopeState extends State<TacetShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _TacetShimmerInherited(notifier: _controller, child: widget.child),
    );
  }
}

class _TacetShimmerInherited extends InheritedNotifier<Animation<double>> {
  const _TacetShimmerInherited({required super.notifier, required super.child});
}

/// Subtle dark-mode pulsing shimmer placeholder matching Tacet's surface
/// tokens (`white/[0.04]` → `white/[0.085]`). Shares the ancestor
/// [TacetShimmerScope] ticker when present, or renders a quiet static dark
/// surface when used standalone (e.g., inside scrolling cover placeholders).
class TacetSkeletonBox extends StatelessWidget {
  const TacetSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = TacetRadius.md,
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double? height;
  final double borderRadius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final animation = TacetShimmerScope.maybeOf(context);
    final alpha = animation == null
        ? 0.055
        : 0.04 + 0.045 * Curves.easeInOut.transform(animation.value);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Color.fromRGBO(255, 255, 255, alpha),
        shape: shape,
        borderRadius: shape == BoxShape.circle
            ? null
            : BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Skeleton matching [AlbumCard]'s exact aspect ratio and text-line rhythm
/// (`AspectRatio(1)` + 8dp + title + 4dp + subtitle) for zero layout shift.
class AlbumCardSkeleton extends StatelessWidget {
  const AlbumCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: TacetSkeletonBox(borderRadius: TacetRadius.lg),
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

/// Skeleton matching [AlbumDetailScreen]'s hero cover, metadata, actions,
/// and tracklist so opening an album feels smooth with minimal layout shift.
class AlbumDetailSkeleton extends StatelessWidget {
  const AlbumDetailSkeleton({
    super.key,
    required this.horizontalPadding,
    required this.isWideHeader,
  });

  final double horizontalPadding;
  final bool isWideHeader;

  @override
  Widget build(BuildContext context) {
    final cover = TacetSkeletonBox(
      width: isWideHeader ? 220 : 210,
      height: isWideHeader ? 220 : 210,
      borderRadius: TacetRadius.xl,
    );

    final meta = Column(
      crossAxisAlignment: isWideHeader
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        const TacetSkeletonBox(width: 84, height: 11, borderRadius: 4),
        const SizedBox(height: 10),
        const TacetSkeletonBox(width: 220, height: 24, borderRadius: 6),
        const SizedBox(height: 10),
        const TacetSkeletonBox(width: 164, height: 14, borderRadius: 4),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: isWideHeader ? WrapAlignment.start : WrapAlignment.center,
          children: const [
            TacetSkeletonBox(width: 96, height: 38, borderRadius: 999),
            TacetSkeletonBox(width: 112, height: 38, borderRadius: 999),
            TacetSkeletonBox(width: 92, height: 38, borderRadius: 999),
          ],
        ),
      ],
    );

    return SliverToBoxAdapter(
      child: TacetShimmerScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            12,
            horizontalPadding,
            104,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWideHeader)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    cover,
                    const SizedBox(width: 24),
                    Expanded(child: meta),
                  ],
                )
              else ...[
                Center(child: cover),
                const SizedBox(height: 20),
                meta,
              ],
              const SizedBox(height: 28),
              for (var i = 0; i < 8; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      const TacetSkeletonBox(
                        width: 20,
                        height: 12,
                        borderRadius: 4,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TacetSkeletonBox(
                              width: 130 + (i % 4) * 34,
                              height: 14,
                              borderRadius: 4,
                            ),
                            const SizedBox(height: 6),
                            const TacetSkeletonBox(
                              width: 88,
                              height: 11,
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

/// Skeleton matching [ArtistDetailScreen]'s hero avatar, name, and discography.
class ArtistDetailSkeleton extends StatelessWidget {
  const ArtistDetailSkeleton({
    super.key,
    required this.horizontalPadding,
    required this.gridColumns,
  });

  final double horizontalPadding;
  final int gridColumns;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: TacetShimmerScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            16,
            horizontalPadding,
            104,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  TacetSkeletonBox(
                    width: 84,
                    height: 84,
                    shape: BoxShape.circle,
                  ),
                  SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TacetSkeletonBox(
                          width: 180,
                          height: 24,
                          borderRadius: 6,
                        ),
                        SizedBox(height: 10),
                        TacetSkeletonBox(
                          width: 110,
                          height: 13,
                          borderRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const TacetSkeletonBox(width: 120, height: 16, borderRadius: 4),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridColumns,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.74,
                ),
                itemCount: gridColumns * 2,
                itemBuilder: (_, _) => const AlbumCardSkeleton(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
