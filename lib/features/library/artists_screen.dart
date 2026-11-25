import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/page_header.dart';

final _artistsProvider =
    FutureProvider.autoDispose<PagedResponse<ArtistSummary>>((ref) async {
      final client = ref.watch(tacetClientProvider);
      ref.watch(tacetSessionProvider.select((s) => s.libraryStatus?.etag));
      if (client == null) {
        return const PagedResponse(items: [], total: 0, limit: 0, offset: 0);
      }
      return client.listLibraryArtists(limit: 500);
    });

class ArtistsScreen extends ConsumerWidget {
  const ArtistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncArtists = ref.watch(_artistsProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);

    final totalCount = asyncArtists.maybeWhen(
      data: (page) => page.total > 0 ? '${page.total}' : null,
      orElse: () => null,
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageHeader(
            title: 'Artists',
            trailing: totalCount != null
                ? Text(
                    totalCount,
                    style: TextStyle(
                      fontFamily: TacetTheme.monoFontFamily,
                      fontSize: 13,
                      color: TacetColors.mutedForeground.withValues(alpha: 0.8),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () {
                ref
                    .read(tacetClientProvider)
                    ?.cache
                    .invalidateByPrefix('/api/v1/library/artists');
                return ref.refresh(_artistsProvider.future);
              },
              child: asyncArtists.when(
                loading: () => ArtistListSkeleton(horizontalPadding: hPad),
                error: (err, _) => Center(
                  child: Text(
                    'Failed to load artists: $err',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
                data: (page) {
                  if (page.items.isEmpty) {
                    return const Center(
                      child: Text(
                        'No artists in library',
                        style: TextStyle(color: TacetColors.mutedForeground),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      8,
                      hPad,
                      isTablet ? 36 : 104,
                    ),
                    itemCount: page.items.length,
                    itemBuilder: (context, index) {
                      final artist = page.items[index];
                      final albumLabel = artist.albumCount == 1
                          ? '1 album'
                          : '${artist.albumCount} albums';
                      final trackLabel = artist.trackCount == 1
                          ? '1 track'
                          : '${artist.trackCount} tracks';
                      return InkWell(
                        onTap: () => context.push(
                          artistDetailPath(artist.name, from: 'Artists'),
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              AlbumArt(
                                artworkUrl: artist.artworkUrl,
                                size: 44,
                                borderRadius: 22,
                                placeholderIcon: LucideIcons.user,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      artist.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: TacetColors.foreground,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$albumLabel · $trackLabel',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: TacetColors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                LucideIcons.chevronRight,
                                size: 16,
                                color: TacetColors.subtleForeground,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
