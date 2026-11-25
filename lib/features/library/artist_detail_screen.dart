import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import '../../shared/widgets/section_header.dart';

class _ArtistDetailData {
  const _ArtistDetailData({required this.libraryAlbums, this.qobuzDetail});

  final List<Album> libraryAlbums;
  final QobuzArtistDetail? qobuzDetail;
}

typedef _ArtistQuery = ({String name, int? qobuzId});

final _artistDetailProvider =
    FutureProvider.family<_ArtistDetailData, _ArtistQuery>((ref, query) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null) {
        return const _ArtistDetailData(libraryAlbums: []);
      }

      final results = await Future.wait([
        client
            .listLibraryAlbums(
              artist: query.name,
              groupVersions: true,
              limit: 80,
            )
            .then((p) => p.items)
            .catchError((_) => const <Album>[]),
        client
            .qobuzArtist(
              id: query.qobuzId,
              name: query.qobuzId == null ? query.name : null,
            )
            .then<QobuzArtistDetail?>((v) => v)
            .catchError((_) => null),
      ]);

      return _ArtistDetailData(
        libraryAlbums: results[0] as List<Album>,
        qobuzDetail: results[1] as QobuzArtistDetail?,
      );
    });

class ArtistDetailScreen extends ConsumerWidget {
  const ArtistDetailScreen({
    super.key,
    required this.artistName,
    this.qobuzArtistId,
  });

  final String artistName;
  final int? qobuzArtistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(
      _artistDetailProvider((name: artistName, qobuzId: qobuzArtistId)),
    );
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final gridCols = TacetBreakpoints.albumGridColumns(contentWidth);

    final heroArtwork = asyncData.maybeWhen(
      data: (d) =>
          d.qobuzDetail?.artist.artworkUrl ??
          (d.libraryAlbums.isNotEmpty
              ? d.libraryAlbums.first.artworkUrl
              : null),
      orElse: () => null,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AmbientBackdrop(
            artworkUrl: heroArtwork,
            intensity: AmbientIntensity.hero,
          ),
          CustomScrollView(
            slivers: [
              const SliverAppBar(
                pinned: false,
                backgroundColor: Colors.transparent,
                title: Text('Artist'),
              ),
              asyncData.when(
                loading: () => const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => SliverFillRemaining(
                  child: Center(
                    child: Text(
                      'Could not load artist: $err',
                      style: const TextStyle(
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ),
                ),
                data: (data) {
                  final qobuz = data.qobuzDetail;
                  final displayName = qobuz?.artist.name.isNotEmpty == true
                      ? qobuz!.artist.name
                      : artistName;
                  final bio = _stripHtml(qobuz?.artist.biography);

                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 40),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        Row(
                          children: [
                            AlbumArt(
                              artworkUrl: heroArtwork,
                              size: isTablet ? 112 : 84,
                              borderRadius: isTablet ? 56 : 42,
                              placeholderIcon: LucideIcons.user,
                              highRes: true,
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: TextStyle(
                                      fontSize: isTablet ? 32 : 24,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6,
                                      color: TacetColors.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${data.libraryAlbums.length} in library'
                                    '${qobuz != null && qobuz.albums.isNotEmpty ? ' · ${qobuz.albums.length} on Qobuz' : ''}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (bio != null && bio.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            bio,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.5,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        ],
                        if (data.libraryAlbums.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          const SectionHeader(title: 'In Your Library'),
                          const SizedBox(height: 12),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: gridCols,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 0.76,
                                ),
                            itemCount: data.libraryAlbums.length,
                            itemBuilder: (context, index) {
                              final album = data.libraryAlbums[index];
                              return AlbumCard(
                                album: album,
                                onTap: () => context.push(
                                  '/albums/${Uri.encodeComponent(album.id)}',
                                ),
                              );
                            },
                          ),
                        ],
                        if (qobuz != null && qobuz.albums.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          const SectionHeader(
                            title: 'Discography',
                            subtitle: 'From Qobuz',
                          ),
                          const SizedBox(height: 12),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: gridCols,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 0.76,
                                ),
                            itemCount: qobuz.albums.length,
                            itemBuilder: (context, index) {
                              final album = qobuz.albums[index];
                              return AlbumCard(
                                album: album,
                                onTap: () => context.push(
                                  '/albums/${Uri.encodeComponent(album.id)}',
                                ),
                              );
                            },
                          ),
                        ],
                        if (qobuz != null &&
                            qobuz.similarArtists.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          const SectionHeader(title: 'Similar Artists'),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 120,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: qobuz.similarArtists.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 14),
                              itemBuilder: (context, index) {
                                final sim = qobuz.similarArtists[index];
                                return InkWell(
                                  onTap: () => context.push(
                                    '/artists/${Uri.encodeComponent(sim.name)}?qobuzId=${sim.id}',
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    TacetRadius.lg,
                                  ),
                                  child: SizedBox(
                                    width: 86,
                                    child: Column(
                                      children: [
                                        AlbumArt(
                                          artworkUrl: sim.artworkUrl,
                                          size: 76,
                                          borderRadius: 38,
                                          placeholderIcon: LucideIcons.user,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          sim.name,
                                          maxLines: 2,
                                          textAlign: TextAlign.center,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: TacetColors.foreground,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ]),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String? _stripHtml(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  return raw
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
