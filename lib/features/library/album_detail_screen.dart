import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import '../../shared/widgets/section_header.dart';

class _AlbumDetailData {
  const _AlbumDetailData({required this.album, required this.similar});

  final Album? album;
  final List<Album> similar;
}

final _albumDetailProvider = FutureProvider.family<_AlbumDetailData, String>((
  ref,
  albumId,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) return const _AlbumDetailData(album: null, similar: []);

  Future<Album?> fetchAlbum() async {
    try {
      return await client.getLibraryAlbum(albumId);
    } on TacetApiException catch (e) {
      if (e.status == 404 && albumId.startsWith('qobuz:')) {
        return client.qobuzAlbum(albumId.substring('qobuz:'.length));
      }
      rethrow;
    }
  }

  final results = await Future.wait([
    fetchAlbum(),
    client
        .getSimilarAlbums(albumId, limit: 10)
        .catchError((_) => const <Album>[]),
  ]);

  return _AlbumDetailData(
    album: results[0] as Album?,
    similar: results[1] as List<Album>,
  );
});

class AlbumDetailScreen extends ConsumerStatefulWidget {
  const AlbumDetailScreen({super.key, required this.albumId});

  final String albumId;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen> {
  bool _togglingLibrary = false;

  Future<void> _toggleRemoteLibrary(Album album) async {
    final client = ref.read(tacetClientProvider);
    if (client == null || _togglingLibrary) return;
    setState(() => _togglingLibrary = true);
    try {
      if (album.inLibrary == true) {
        await client.removeRemoteAlbum(album.id);
      } else if (album.provider != null && album.externalId != null) {
        await client.addRemoteAlbum(album.provider!, album.externalId!);
      }
      ref.invalidate(_albumDetailProvider(widget.albumId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not update library: $e')));
      }
    } finally {
      if (mounted) setState(() => _togglingLibrary = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(_albumDetailProvider(widget.albumId));
    final currentTrackId = ref.watch(
      tacetSessionProvider.select((s) => s.activeZone?.currentTrack?.id),
    );
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isWideHeader = width >= 680;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final heroArtwork = asyncData.maybeWhen(
      data: (d) => d.album?.artworkUrl,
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
                title: Text('Album'),
              ),
              asyncData.when(
                loading: () => const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => SliverFillRemaining(
                  child: Center(
                    child: Text(
                      'Could not load album: $err',
                      style: const TextStyle(
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ),
                ),
                data: (data) {
                  final album = data.album;
                  if (album == null) {
                    return const SliverFillRemaining(
                      child: Center(
                        child: Text(
                          'Album not found',
                          style: TextStyle(color: TacetColors.mutedForeground),
                        ),
                      ),
                    );
                  }

                  final tracks = album.tracks ?? const <Track>[];
                  final discNumbers = tracks
                      .map((t) => t.discNumber ?? 1)
                      .toSet();
                  final isMultiDisc = discNumbers.length > 1;
                  final qualityBadge = formatAudioQualityBadge(
                    format: album.primaryFormat,
                    bitDepth: album.maxBitDepth,
                    sampleRate: album.maxSampleRate,
                  );
                  final isRemote =
                      album.sourceType == 'remote' || album.source == 'qobuz';

                  final metadataColumn = Column(
                    crossAxisAlignment: isWideHeader
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Text(
                        album.title,
                        textAlign: isWideHeader
                            ? TextAlign.left
                            : TextAlign.center,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: TacetColors.foreground,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () => context.push(
                          '/artists/${Uri.encodeComponent(album.artist)}',
                        ),
                        borderRadius: BorderRadius.circular(TacetRadius.sm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Text(
                            album.artist,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: TacetColors.mutedForeground,
                              decoration: TextDecoration.underline,
                              decorationColor: Color(0x40FFFFFF),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: isWideHeader
                            ? WrapAlignment.start
                            : WrapAlignment.center,
                        children: [
                          if (album.year != null) _MetaPill('${album.year}'),
                          _MetaPill('${album.trackCount} tracks'),
                          if (album.durationSec != null &&
                              album.durationSec! > 0)
                            _MetaPill(formatDuration(album.durationSec!)),
                          if (qualityBadge != null) _MetaPill(qualityBadge),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: isWideHeader
                            ? WrapAlignment.start
                            : WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: () =>
                                notifier.playSource(AlbumQueueSource(album.id)),
                            icon: const Icon(LucideIcons.play, size: 16),
                            label: const Text('Play'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => notifier.addSource(
                              AlbumQueueSource(album.id),
                              position: QueuePosition.next,
                            ),
                            icon: const Icon(LucideIcons.listStart, size: 16),
                            label: const Text('Play Next'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => notifier.addSource(
                              AlbumQueueSource(album.id),
                              position: QueuePosition.end,
                            ),
                            icon: const Icon(LucideIcons.listPlus, size: 16),
                            label: const Text('Queue'),
                          ),
                          if (isRemote && album.externalId != null)
                            OutlinedButton.icon(
                              onPressed: _togglingLibrary
                                  ? null
                                  : () => _toggleRemoteLibrary(album),
                              icon: Icon(
                                album.inLibrary == true
                                    ? LucideIcons.check
                                    : LucideIcons.plus,
                                size: 16,
                              ),
                              label: Text(
                                album.inLibrary == true
                                    ? 'In Library'
                                    : 'Add to Library',
                              ),
                            ),
                        ],
                      ),
                    ],
                  );

                  final trackWidgets = <Widget>[];
                  int? lastDisc;
                  for (var i = 0; i < tracks.length; i++) {
                    final track = tracks[i];
                    final disc = track.discNumber ?? 1;
                    if (isMultiDisc && disc != lastDisc) {
                      lastDisc = disc;
                      trackWidgets.add(
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                          child: Text(
                            'DISC $disc',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.9,
                              color: TacetColors.subtleForeground,
                            ),
                          ),
                        ),
                      );
                    }
                    final isCurrent = track.id == currentTrackId;
                    trackWidgets.add(
                      ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 6,
                          right: 0,
                        ),
                        selected: isCurrent,
                        selectedTileColor: TacetColors.navActive,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(TacetRadius.md),
                        ),
                        leading: SizedBox(
                          width: 28,
                          child: isCurrent
                              ? const Icon(
                                  LucideIcons.volume2,
                                  size: 16,
                                  color: TacetColors.primary,
                                )
                              : Text(
                                  '${track.trackNumber ?? (i + 1)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: TacetColors.subtleForeground,
                                  ),
                                ),
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isCurrent
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: isCurrent
                                ? TacetColors.primary
                                : TacetColors.foreground,
                          ),
                        ),
                        subtitle: track.artist != album.artist
                            ? Text(
                                track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: TacetColors.mutedForeground,
                                ),
                              )
                            : null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              formatDuration(track.durationSec),
                              style: const TextStyle(
                                fontSize: 12.5,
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
                                switch (action) {
                                  case 'play':
                                    notifier.playSource(
                                      AlbumQueueSource(album.id),
                                      startIndex: i,
                                    );
                                  case 'next':
                                    notifier.addSource(
                                      TracksQueueSource([track.id]),
                                      position: QueuePosition.next,
                                    );
                                  case 'end':
                                    notifier.addSource(
                                      TracksQueueSource([track.id]),
                                      position: QueuePosition.end,
                                    );
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'play',
                                  child: Text('Play from here'),
                                ),
                                PopupMenuItem(
                                  value: 'next',
                                  child: Text('Play Next'),
                                ),
                                PopupMenuItem(
                                  value: 'end',
                                  child: Text('Add to Queue'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        onTap: () => notifier.playSource(
                          AlbumQueueSource(album.id),
                          startIndex: i,
                        ),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 40),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (isWideHeader)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              _HeroArtwork(artworkUrl: album.artworkUrl),
                              const SizedBox(width: 24),
                              Expanded(child: metadataColumn),
                            ],
                          )
                        else
                          Column(
                            children: [
                              _HeroArtwork(artworkUrl: album.artworkUrl),
                              const SizedBox(height: 20),
                              metadataColumn,
                            ],
                          ),
                        if (album.versions != null &&
                            album.versions!.length > 1) ...[
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final v in album.versions!)
                                ChoiceChip(
                                  label: Text(
                                    '${v.provider.toUpperCase()}'
                                    '${v.primaryFormat != null ? ' · ${v.primaryFormat!.toUpperCase()}' : ''}',
                                  ),
                                  selected: v.id == album.id,
                                  onSelected: v.id == album.id
                                      ? null
                                      : (_) => context.pushReplacement(
                                          '/albums/${Uri.encodeComponent(v.id)}',
                                        ),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 24),
                        const Divider(height: 1),
                        ...trackWidgets,
                        if (album.label != null ||
                            album.description != null) ...[
                          const SizedBox(height: 28),
                          const Divider(height: 1),
                          const SizedBox(height: 16),
                          if (album.description != null &&
                              album.description!.isNotEmpty)
                            Text(
                              album.description!,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.5,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          if (album.label != null &&
                              album.label!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Label: ${album.label}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.subtleForeground,
                              ),
                            ),
                          ],
                        ],
                        if (data.similar.isNotEmpty) ...[
                          const SizedBox(height: 32),
                          const SectionHeader(title: 'Similar Albums'),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 214,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: data.similar.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final sim = data.similar[index];
                                return SizedBox(
                                  width: 154,
                                  child: AlbumCard(
                                    album: sim,
                                    onTap: () => context.push(
                                      '/albums/${Uri.encodeComponent(sim.id)}',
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

class _HeroArtwork extends StatelessWidget {
  const _HeroArtwork({required this.artworkUrl});

  final String? artworkUrl;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TacetRadius.xl),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73000000),
            blurRadius: 32,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: AlbumArt(
        artworkUrl: artworkUrl,
        size: 216,
        borderRadius: TacetRadius.xl,
        highRes: true,
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(TacetRadius.sm),
        border: Border.all(color: TacetColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          color: TacetColors.mutedForeground,
        ),
      ),
    );
  }
}
