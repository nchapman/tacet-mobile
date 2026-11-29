import 'package:flutter/widgets.dart';

import '../../../core/theme/tacet_theme.dart';
import '../tacet_skeleton.dart';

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
