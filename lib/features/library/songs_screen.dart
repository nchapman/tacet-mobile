import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';

final _songsProvider = FutureProvider<PagedResponse<Track>>((ref) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) {
    return const PagedResponse(items: [], total: 0, limit: 0, offset: 0);
  }
  return client.listLibraryTracks(sort: 'album', limit: 200);
});

class SongsScreen extends ConsumerWidget {
  const SongsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncSongs = ref.watch(_songsProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(_songsProvider.future),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 16),
              sliver: const SliverToBoxAdapter(
                child: Text(
                  'Songs',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
            ),
            asyncSongs.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                child: Center(
                  child: Text(
                    'Failed to load songs: $err',
                    style: const TextStyle(color: TacetColors.mutedForeground),
                  ),
                ),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return const SliverFillRemaining(
                    child: Center(
                      child: Text(
                        'No songs in library',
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
                      final track = page.items[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
                        leading: AlbumArt(
                          artworkUrl: track.artworkUrl,
                          size: 42,
                          borderRadius: TacetRadius.sm,
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: TacetColors.foreground,
                          ),
                        ),
                        subtitle: Text(
                          '${track.artist} · ${track.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: TacetColors.mutedForeground,
                          ),
                        ),
                        trailing: Text(
                          formatDuration(track.durationSec),
                          style: const TextStyle(
                            fontSize: 12,
                            color: TacetColors.subtleForeground,
                          ),
                        ),
                        onTap: () => ref
                            .read(tacetSessionProvider.notifier)
                            .playSource(TracksQueueSource([track.id])),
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
