import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_card.dart';

final _heavyRotationFullProvider = FutureProvider<List<Album>>((ref) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) return const [];
  return client.getHeavyRotation(days: 30, limit: 60);
});

final _discoverShelfProvider =
    FutureProvider.family<DiscoverShelfPage?, String>((ref, slug) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null) return null;
      return client.getDiscoverShelf(slug, limit: 60);
    });

class HeavyRotationScreen extends ConsumerWidget {
  const HeavyRotationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncAlbums = ref.watch(_heavyRotationFullProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final cols = TacetBreakpoints.albumGridColumns(contentWidth);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Heavy Rotation')),
      body: asyncAlbums.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Could not load Heavy Rotation: $err',
            style: const TextStyle(color: TacetColors.mutedForeground),
          ),
        ),
        data: (albums) => GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad - 6, 12, hPad - 6, 36),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 8,
            childAspectRatio: 0.76,
          ),
          itemCount: albums.length,
          itemBuilder: (context, index) {
            final album = albums[index];
            return AlbumCard(
              album: album,
              onTap: () =>
                  context.push('/albums/${Uri.encodeComponent(album.id)}'),
            );
          },
        ),
      ),
    );
  }
}

class DiscoverShelfScreen extends ConsumerWidget {
  const DiscoverShelfScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncPage = ref.watch(_discoverShelfProvider(slug));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final cols = TacetBreakpoints.albumGridColumns(contentWidth);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          asyncPage.maybeWhen(
            data: (p) => p?.title ?? 'Discover',
            orElse: () => 'Discover',
          ),
        ),
      ),
      body: asyncPage.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Could not load shelf: $err',
            style: const TextStyle(color: TacetColors.mutedForeground),
          ),
        ),
        data: (page) {
          final items = page?.items ?? const <Album>[];
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(hPad - 6, 12, hPad - 6, 36),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 12,
              crossAxisSpacing: 8,
              childAspectRatio: 0.76,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final album = items[index];
              return AlbumCard(
                album: album,
                onTap: () =>
                    context.push('/albums/${Uri.encodeComponent(album.id)}'),
              );
            },
          );
        },
      ),
    );
  }
}
