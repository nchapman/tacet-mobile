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
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import '../../shared/widgets/section_header.dart';

final _similarArtistsProvider = FutureProvider.autoDispose
    .family<
      List<UnifiedArtistItem>,
      ({String name, int? qobuzId, SimilarMode mode})
    >((ref, query) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null) return const [];
      try {
        final res = await client.getUnifiedSimilarArtists(
          query.name,
          qobuzId: query.qobuzId,
          mode: query.mode,
          limit: 10,
        );
        return res.items;
      } catch (_) {
        return const [];
      }
    });

class _ArtistDetailData {
  const _ArtistDetailData({
    required this.libraryAlbums,
    this.qobuzDetail,
    this.similarArtists = const [],
  });

  final List<Album> libraryAlbums;
  final QobuzArtistDetail? qobuzDetail;
  final List<UnifiedArtistItem> similarArtists;
}

typedef _ArtistQuery = ({String name, int? qobuzId});

final _artistDetailProvider = FutureProvider.autoDispose
    .family<_ArtistDetailData, _ArtistQuery>((ref, query) async {
      final client = ref.watch(tacetClientProvider);
      ref.watch(tacetSessionProvider.select((s) => s.libraryStatus?.etag));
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
        client
            .getUnifiedSimilarArtists(
              query.name,
              qobuzId: query.qobuzId,
              limit: 10,
            )
            .then((r) => r.items)
            .catchError((_) => const <UnifiedArtistItem>[]),
      ]);

      return _ArtistDetailData(
        libraryAlbums: results[0] as List<Album>,
        qobuzDetail: results[1] as QobuzArtistDetail?,
        similarArtists: results[2] as List<UnifiedArtistItem>,
      );
    });

class ArtistDetailScreen extends ConsumerStatefulWidget {
  const ArtistDetailScreen({
    super.key,
    required this.artistName,
    this.qobuzArtistId,
    this.backLabel,
  });

  final String artistName;
  final int? qobuzArtistId;
  final String? backLabel;

  @override
  ConsumerState<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends ConsumerState<ArtistDetailScreen> {
  SimilarMode _similarMode = SimilarMode.personalized;

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(
      _artistDetailProvider((
        name: widget.artistName,
        qobuzId: widget.qobuzArtistId,
      )),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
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
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Container(
                  height: 52,
                  padding: EdgeInsets.symmetric(horizontal: hPad - 4),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: TacetColors.border),
                    ),
                  ),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go('/artists'),
                        icon: const Icon(LucideIcons.arrowLeft, size: 17),
                        label: Text(
                          widget.backLabel ?? 'Artists',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: TacetColors.foreground,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      asyncData.when(
                        loading: () => ArtistDetailSkeleton(
                          horizontalPadding: hPad,
                          gridColumns: gridCols,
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
                          final displayName =
                              qobuz?.artist.name.isNotEmpty == true
                              ? qobuz!.artist.name
                              : widget.artistName;
                          final bio = _stripHtml(qobuz?.artist.biography);

                          final totalLibraryTracks = data.libraryAlbums.fold(
                            0,
                            (sum, a) => sum + a.trackCount,
                          );
                          final heroSubtitle = data.libraryAlbums.isNotEmpty
                              ? '${data.libraryAlbums.length} ${data.libraryAlbums.length == 1 ? 'album' : 'albums'} · '
                                    '$totalLibraryTracks ${totalLibraryTracks == 1 ? 'track' : 'tracks'} in library'
                              : 'Qobuz Artist${qobuz != null && qobuz.albums.isNotEmpty ? ' · ${qobuz.albums.length} releases' : ''}';

                          // Deduplicate Qobuz releases against library albums.
                          final libIds = data.libraryAlbums
                              .map((a) => a.id)
                              .toSet();
                          final libTitles = data.libraryAlbums
                              .map((a) => _normTitle(a.title))
                              .toSet();
                          final remoteOnlyAlbums =
                              (qobuz?.albums ?? const <Album>[])
                                  .where(
                                    (a) =>
                                        a.inLibrary != true &&
                                        !libIds.contains(a.id) &&
                                        !libTitles.contains(
                                          _normTitle(a.title),
                                        ),
                                  )
                                  .toList(growable: false);
                          final popularTracks =
                              (qobuz?.tracks ?? const <Track>[])
                                  .take(8)
                                  .toList(growable: false);

                          return SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              hPad,
                              18,
                              hPad,
                              isTablet ? 40 : 104,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildListDelegate([
                                Row(
                                  children: [
                                    AlbumArt(
                                      artworkUrl: heroArtwork,
                                      size: isTablet ? 104 : 80,
                                      borderRadius: isTablet ? 52 : 40,
                                      placeholderIcon: LucideIcons.user,
                                      highRes: true,
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            displayName,
                                            style: const TextStyle(
                                              fontSize: 24,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.5,
                                              color: TacetColors.foreground,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            heroSubtitle,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color:
                                                  TacetColors.mutedForeground,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          TacetRadioButton(
                                            kind: RadioSeedKind.artist,
                                            seedId:
                                                qobuz != null &&
                                                    qobuz.artist.id > 0
                                                ? 'qobuz:${qobuz.artist.id}'
                                                : displayName,
                                            fallbackLabel: displayName,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (bio != null) ...[
                                  const SizedBox(height: 18),
                                  EditorialNote(
                                    text: bio,
                                    title: 'About $displayName',
                                  ),
                                ],
                                if (popularTracks.isNotEmpty) ...[
                                  const SizedBox(height: 28),
                                  const SectionHeader(title: 'Popular'),
                                  const SizedBox(height: 10),
                                  for (var i = 0; i < popularTracks.length; i++)
                                    _PopularTrackRow(
                                      track: popularTracks[i],
                                      onPlay: () => notifier.playSource(
                                        TracksQueueSource([
                                          popularTracks[i].id,
                                        ]),
                                      ),
                                      onRadio: () => triggerRadioStation(
                                        ref,
                                        kind: RadioSeedKind.track,
                                        id: popularTracks[i].id,
                                        fallbackLabel: popularTracks[i].title,
                                      ),
                                      onPlayNext: () => notifier.addSource(
                                        TracksQueueSource([
                                          popularTracks[i].id,
                                        ]),
                                        position: QueuePosition.next,
                                      ),
                                      onAddToQueue: () => notifier.addSource(
                                        TracksQueueSource([
                                          popularTracks[i].id,
                                        ]),
                                        position: QueuePosition.end,
                                      ),
                                      onOpenAlbum:
                                          popularTracks[i].albumId != null
                                          ? () => context.push(
                                              albumDetailPath(
                                                popularTracks[i].albumId!,
                                                from: displayName,
                                              ),
                                            )
                                          : null,
                                    ),
                                ],
                                if (data.libraryAlbums.isNotEmpty) ...[
                                  const SizedBox(height: 28),
                                  const SectionHeader(title: 'In Your Library'),
                                  const SizedBox(height: 12),
                                  for (final album in data.libraryAlbums) ...[
                                    _StackedLibraryAlbumRow(
                                      album: album,
                                      onOpen: () => context.push(
                                        albumDetailPath(
                                          album.id,
                                          from: displayName,
                                        ),
                                      ),
                                      onPlay: () => notifier.playSource(
                                        AlbumQueueSource(album.id),
                                      ),
                                      onQueue: () => notifier.addSource(
                                        AlbumQueueSource(album.id),
                                        position: QueuePosition.end,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                ],
                                if (remoteOnlyAlbums.isNotEmpty) ...[
                                  const SizedBox(height: 24),
                                  SectionHeader(
                                    title: data.libraryAlbums.isNotEmpty
                                        ? 'More on Qobuz'
                                        : 'On Qobuz',
                                  ),
                                  const SizedBox(height: 12),
                                  _AlbumGrid(
                                    albums: remoteOnlyAlbums,
                                    crossAxisCount: gridCols,
                                    backLabel: displayName,
                                  ),
                                ],
                                if (data.similarArtists.isNotEmpty ||
                                    (qobuz != null &&
                                        qobuz.similarArtists.isNotEmpty) ||
                                    _similarMode !=
                                        SimilarMode.personalized) ...[
                                  const SizedBox(height: 28),
                                  SectionHeader(
                                    title: 'Similar Artists',
                                    trailing: SimilarModeSelect(
                                      value: _similarMode,
                                      onChanged: (m) =>
                                          setState(() => _similarMode = m),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Builder(
                                    builder: (context) {
                                      final modeAsync =
                                          _similarMode ==
                                              SimilarMode.personalized
                                          ? null
                                          : ref.watch(
                                              _similarArtistsProvider((
                                                name: widget.artistName,
                                                qobuzId: widget.qobuzArtistId,
                                                mode: _similarMode,
                                              )),
                                            );
                                      if (modeAsync?.isLoading == true) {
                                        return const Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 24,
                                          ),
                                          child: Center(
                                            child: SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                      final items =
                                          _similarMode !=
                                              SimilarMode.personalized
                                          ? (modeAsync?.value ??
                                                const <UnifiedArtistItem>[])
                                          : data.similarArtists.isNotEmpty
                                          ? data.similarArtists
                                          : qobuz!.similarArtists
                                                .map(
                                                  (a) => UnifiedArtistItem(
                                                    name: a.name,
                                                    qobuzId: a.id,
                                                    artworkUrl: a.artworkUrl,
                                                    inLibrary: false,
                                                    albumCount:
                                                        a.albumsCount ?? 0,
                                                    trackCount: 0,
                                                    score: 0,
                                                  ),
                                                )
                                                .toList(growable: false);
                                      if (items.isEmpty) {
                                        return const Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 16,
                                          ),
                                          child: Text(
                                            'No similar artists for this source.',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color:
                                                  TacetColors.mutedForeground,
                                            ),
                                          ),
                                        );
                                      }
                                      return SizedBox(
                                        height: 124,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: items.length,
                                          separatorBuilder: (_, _) =>
                                              const SizedBox(width: 14),
                                          itemBuilder: (context, index) {
                                            final sim = items[index];
                                            return InkWell(
                                              onTap: () => context.push(
                                                artistDetailPath(
                                                  sim.name,
                                                  qobuzId: sim.qobuzId,
                                                  from: displayName,
                                                ),
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    TacetRadius.md,
                                                  ),
                                              child: SizedBox(
                                                width: 86,
                                                child: Column(
                                                  children: [
                                                    AlbumArt(
                                                      artworkUrl:
                                                          sim.artworkUrl,
                                                      size: 72,
                                                      borderRadius: 36,
                                                      placeholderIcon:
                                                          LucideIcons.user,
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Text(
                                                      sim.name,
                                                      maxLines: 2,
                                                      textAlign:
                                                          TextAlign.center,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: TacetColors
                                                            .foreground,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ]),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PopularTrackRow extends StatelessWidget {
  const _PopularTrackRow({
    required this.track,
    required this.onPlay,
    required this.onRadio,
    required this.onPlayNext,
    required this.onAddToQueue,
    this.onOpenAlbum,
  });

  final Track track;
  final VoidCallback onPlay;
  final VoidCallback onRadio;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;
  final VoidCallback? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 2),
      leading: AlbumArt(
        artworkUrl: track.artworkUrl,
        size: 42,
        borderRadius: TacetRadius.sm,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: TacetColors.foreground,
              ),
            ),
          ),
          if (track.explicit == true) ...[
            const SizedBox(width: 6),
            const ExplicitBadge(),
          ],
        ],
      ),
      subtitle: track.album.isNotEmpty
          ? GestureDetector(
              onTap: onOpenAlbum,
              child: Text(
                track.album,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatDuration(track.durationSec),
            style: TextStyle(
              fontFamily: TacetTheme.monoFontFamily,
              fontSize: 12,
              color: TacetColors.subtleForeground,
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              LucideIcons.ellipsisVertical,
              size: 16,
              color: TacetColors.mutedForeground,
            ),
            color: TacetColors.popover,
            onSelected: (action) {
              if (action == 'radio') onRadio();
              if (action == 'next') onPlayNext();
              if (action == 'end') onAddToQueue();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'radio', child: Text('Start Track Radio')),
              PopupMenuItem(value: 'next', child: Text('Play Next')),
              PopupMenuItem(value: 'end', child: Text('Append to Queue')),
            ],
          ),
        ],
      ),
      onTap: onPlay,
    );
  }
}

class _StackedLibraryAlbumRow extends StatelessWidget {
  const _StackedLibraryAlbumRow({
    required this.album,
    required this.onOpen,
    required this.onPlay,
    required this.onQueue,
  });

  final Album album;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) {
    final qual = formatAudioQualityBadge(
      format: album.primaryFormat,
      bitDepth: album.maxBitDepth,
      sampleRate: album.maxSampleRate,
    );
    final metaParts = <String>[
      if (album.year != null) '${album.year}',
      '${album.trackCount} ${album.trackCount == 1 ? 'track' : 'tracks'}',
      ?qual,
      if ((album.versionCount ?? 0) > 1) '${album.versionCount} versions',
    ];

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          children: [
            AlbumArt(
              artworkUrl: album.artworkUrl,
              size: 58,
              borderRadius: TacetRadius.md,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: TacetColors.foreground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(LucideIcons.play, size: 17),
              tooltip: 'Play',
              onPressed: onPlay,
            ),
            IconButton(
              icon: const Icon(LucideIcons.listPlus, size: 17),
              tooltip: 'Add to Queue',
              onPressed: onQueue,
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  const _AlbumGrid({
    required this.albums,
    required this.crossAxisCount,
    required this.backLabel,
  });

  final List<Album> albums;
  final int crossAxisCount;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: albums.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 16,
        crossAxisSpacing: 14,
        childAspectRatio: 0.74,
      ),
      itemBuilder: (context, index) {
        final album = albums[index];
        return AlbumCard(
          album: album,
          onTap: () => context.push(albumDetailPath(album.id, from: backLabel)),
        );
      },
    );
  }
}

String _normTitle(String title) =>
    title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

String? _stripHtml(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .trim();
  return cleaned.isEmpty ? null : cleaned;
}
