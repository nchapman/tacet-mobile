import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_art.dart';

final _artistsProvider = FutureProvider<PagedResponse<ArtistSummary>>((
  ref,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) {
    return const PagedResponse(items: [], total: 0, limit: 0, offset: 0);
  }
  return client.listLibraryArtists(limit: 200);
});

class ArtistsScreen extends ConsumerWidget {
  const ArtistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncArtists = ref.watch(_artistsProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(_artistsProvider.future),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 16),
              sliver: const SliverToBoxAdapter(
                child: Text(
                  'Artists',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
            ),
            asyncArtists.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Failed to load artists: $err',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return const SliverFillRemaining(
                    child: Center(
                      child: Text(
                        'No artists in library',
                        style: TextStyle(color: TacetColors.mutedForeground),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 32),
                  sliver: SliverList.separated(
                    itemCount: page.items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final artist = page.items[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        leading: AlbumArt(
                          artworkUrl: artist.artworkUrl,
                          size: 46,
                          borderRadius: 23,
                          placeholderIcon: LucideIcons.user,
                        ),
                        title: Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: TacetColors.foreground,
                          ),
                        ),
                        subtitle: Text(
                          '${artist.albumCount} albums · ${artist.trackCount} tracks',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: TacetColors.mutedForeground,
                          ),
                        ),
                        trailing: const Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: TacetColors.subtleForeground,
                        ),
                        onTap: () => context.push(
                          '/artists/${Uri.encodeComponent(artist.name)}',
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
