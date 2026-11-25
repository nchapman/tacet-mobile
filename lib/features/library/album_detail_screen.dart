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
  const AlbumDetailScreen({super.key, required this.albumId, this.backLabel});

  final String albumId;
  final String? backLabel;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen> {
  bool _togglingLibrary = false;
  bool _savingPrimary = false;
  bool _descriptionExpanded = false;

  Future<void> _makePrimary(Album album) async {
    final client = ref.read(tacetClientProvider);
    if (client == null || _savingPrimary) return;
    setState(() => _savingPrimary = true);
    try {
      await client.setPrimaryVersion(album.id);
      ref.invalidate(_albumDetailProvider(widget.albumId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not set primary version: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPrimary = false);
    }
  }

  Future<void> _addRemoteTrack(Track track) async {
    final client = ref.read(tacetClientProvider);
    if (client == null || track.provider == null || track.externalId == null) {
      return;
    }
    try {
      await client.addRemoteTrack(track.provider!, track.externalId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added "${track.title}" to library')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not add track: $e')));
      }
    }
  }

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
    final activeZone = ref.watch(
      tacetSessionProvider.select((s) => s.activeZone),
    );
    final currentTrackId = activeZone?.currentTrack?.id;
    final isPlayingNow = activeZone?.state == PlaybackState.playing;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final gridCols = TacetBreakpoints.albumGridColumns(contentWidth);
    final isWideHeader = width >= 680;
    final notifier = ref.read(tacetSessionProvider.notifier);

    final loadedAlbum = asyncData.maybeWhen(
      data: (d) => d.album,
      orElse: () => null,
    );
    final heroArtwork = loadedAlbum?.artworkUrl;
    final topQualityBadge = loadedAlbum == null
        ? null
        : formatAudioQualityBadge(
            format: loadedAlbum.primaryFormat,
            bitDepth: loadedAlbum.maxBitDepth,
            sampleRate: loadedAlbum.maxSampleRate,
          );
    final isTopQobuz =
        loadedAlbum != null &&
        (loadedAlbum.source == 'qobuz' || loadedAlbum.provider == 'qobuz');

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
                            : context.go('/albums'),
                        icon: const Icon(LucideIcons.arrowLeft, size: 17),
                        label: Text(
                          widget.backLabel ?? 'Albums',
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
                      const Spacer(),
                      if (loadedAlbum != null && topQualityBadge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: TacetColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isTopQobuz ? 'Qobuz' : 'Local',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isTopQobuz
                                      ? TacetColors.sky
                                      : TacetColors.emerald,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: Text(
                                  '|',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                              ),
                              Text(
                                topQualityBadge,
                                style: TextStyle(
                                  fontFamily: TacetTheme.monoFontFamily,
                                  fontSize: 11,
                                  color: TacetColors.mutedForeground,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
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
                                  style: TextStyle(
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                              ),
                            );
                          }

                          final tracks = album.tracks ?? const <Track>[];
                          final isAlbumActive =
                              currentTrackId != null &&
                              tracks.any((t) => t.id == currentTrackId);
                          final isAlbumPlaying = isAlbumActive && isPlayingNow;
                          final discNumbers = tracks
                              .map((t) => t.discNumber ?? 1)
                              .toSet();
                          final isMultiDisc = discNumbers.length > 1;
                          final isRemote =
                              album.sourceType == 'remote' ||
                              album.source == 'qobuz';
                          final totalMins = album.durationSec != null
                              ? (album.durationSec! / 60).round()
                              : null;
                          final description = _stripHtml(album.description);
                          final similarAlbums = data.similar
                              .where((s) => s.id != album.id)
                              .take(6)
                              .toList(growable: false);

                          final metadataColumn = Column(
                            crossAxisAlignment: isWideHeader
                                ? CrossAxisAlignment.start
                                : CrossAxisAlignment.center,
                            children: [
                              if (album.genre != null &&
                                  album.genre!.trim().isNotEmpty) ...[
                                Text(
                                  album.genre!.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.4,
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                album.title,
                                textAlign: isWideHeader
                                    ? TextAlign.left
                                    : TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                  color: TacetColors.foreground,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                alignment: isWideHeader
                                    ? WrapAlignment.start
                                    : WrapAlignment.center,
                                children: [
                                  InkWell(
                                    onTap: () => context.push(
                                      artistDetailPath(
                                        album.artist,
                                        from: album.title,
                                      ),
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Text(
                                      album.artist,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: TacetColors.foreground,
                                      ),
                                    ),
                                  ),
                                  if (album.year != null)
                                    Text(
                                      '· ${album.year}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: TacetColors.mutedForeground,
                                      ),
                                    ),
                                  Text(
                                    '· ${album.trackCount} ${album.trackCount == 1 ? 'track' : 'tracks'}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                  if (totalMins != null && totalMins > 0)
                                    Text(
                                      '· $totalMins min',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: TacetColors.mutedForeground,
                                      ),
                                    ),
                                ],
                              ),
                              if ((album.label != null &&
                                      album.label!.isNotEmpty) ||
                                  (album.playCount != null &&
                                      album.playCount! > 0)) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  alignment: isWideHeader
                                      ? WrapAlignment.start
                                      : WrapAlignment.center,
                                  children: [
                                    if (album.label != null &&
                                        album.label!.isNotEmpty)
                                      Text(
                                        '· ${album.label}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      ),
                                    if (album.playCount != null &&
                                        album.playCount! > 0)
                                      Text(
                                        '· ${album.playCount} ${album.playCount == 1 ? 'play' : 'plays'}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 20),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: isWideHeader
                                    ? WrapAlignment.start
                                    : WrapAlignment.center,
                                children: [
                                  FilledButton.icon(
                                    onPressed: () {
                                      if (isAlbumActive) {
                                        notifier.transport(
                                          isAlbumPlaying
                                              ? TransportAction.pause
                                              : TransportAction.play,
                                        );
                                      } else {
                                        notifier.playSource(
                                          AlbumQueueSource(album.id),
                                        );
                                      }
                                    },
                                    style: FilledButton.styleFrom(
                                      shape: const StadiumBorder(),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 22,
                                        vertical: 12,
                                      ),
                                    ),
                                    icon: Icon(
                                      isAlbumPlaying
                                          ? LucideIcons.pause
                                          : LucideIcons.play,
                                      size: 15,
                                    ),
                                    label: Text(
                                      isAlbumPlaying ? 'Pause' : 'Play',
                                    ),
                                  ),
                                  _GlassPillButton(
                                    icon: LucideIcons.listStart,
                                    label: 'Play Next',
                                    onTap: () => notifier.addSource(
                                      AlbumQueueSource(album.id),
                                      position: QueuePosition.next,
                                    ),
                                  ),
                                  _GlassPillButton(
                                    icon: LucideIcons.listPlus,
                                    label: 'Queue',
                                    onTap: () => notifier.addSource(
                                      AlbumQueueSource(album.id),
                                      position: QueuePosition.end,
                                    ),
                                  ),
                                ],
                              ),
                              if (isRemote && album.externalId != null) ...[
                                const SizedBox(height: 12),
                                _GlassPillButton(
                                  icon: album.inLibrary == true
                                      ? LucideIcons.check
                                      : LucideIcons.plus,
                                  label: album.inLibrary == true
                                      ? 'In Library'
                                      : 'Add to Library',
                                  tintColor: album.inLibrary == true
                                      ? TacetColors.emerald
                                      : null,
                                  onTap: _togglingLibrary
                                      ? null
                                      : () => _toggleRemoteLibrary(album),
                                ),
                              ],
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
                                  padding: const EdgeInsets.fromLTRB(
                                    6,
                                    16,
                                    6,
                                    6,
                                  ),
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
                                  borderRadius: BorderRadius.circular(
                                    TacetRadius.md,
                                  ),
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
                                    ? GestureDetector(
                                        onTap: () => context.push(
                                          artistDetailPath(
                                            track.artist,
                                            from: album.title,
                                          ),
                                        ),
                                        child: Text(
                                          track.artist,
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
                                          case 'add':
                                            _addRemoteTrack(track);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(
                                          value: 'play',
                                          child: Text('Play from here'),
                                        ),
                                        const PopupMenuItem(
                                          value: 'next',
                                          child: Text('Play Next'),
                                        ),
                                        const PopupMenuItem(
                                          value: 'end',
                                          child: Text('Append to Queue'),
                                        ),
                                        if (isRemote &&
                                            track.externalId != null)
                                          const PopupMenuItem(
                                            value: 'add',
                                            child: Text('Add Track to Library'),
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
                            padding: EdgeInsets.fromLTRB(
                              hPad,
                              20,
                              hPad,
                              isTablet ? 40 : 104,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildListDelegate([
                                if (isWideHeader)
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      _HeroArtwork(
                                        artworkUrl: album.artworkUrl,
                                      ),
                                      const SizedBox(width: 24),
                                      Expanded(child: metadataColumn),
                                    ],
                                  )
                                else
                                  Column(
                                    children: [
                                      _HeroArtwork(
                                        artworkUrl: album.artworkUrl,
                                      ),
                                      const SizedBox(height: 18),
                                      metadataColumn,
                                    ],
                                  ),
                                if (description != null) ...[
                                  const SizedBox(height: 20),
                                  Text(
                                    description,
                                    maxLines: _descriptionExpanded ? null : 5,
                                    overflow: _descriptionExpanded
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      height: 1.55,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                  if (description.length > 220) ...[
                                    const SizedBox(height: 4),
                                    GestureDetector(
                                      onTap: () => setState(
                                        () => _descriptionExpanded =
                                            !_descriptionExpanded,
                                      ),
                                      child: Text(
                                        _descriptionExpanded
                                            ? 'Show less'
                                            : 'Read more',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: TacetColors.foreground,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                                if (album.versions != null &&
                                    album.versions!.length > 1) ...[
                                  const SizedBox(height: 20),
                                  Row(
                                    children: [
                                      Text(
                                        'Versions (${album.versions!.length})',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (album.versions!.any(
                                        (v) => v.id == album.id && !v.isPrimary,
                                      ))
                                        TextButton(
                                          onPressed: _savingPrimary
                                              ? null
                                              : () => _makePrimary(album),
                                          child: Text(
                                            _savingPrimary
                                                ? 'Saving…'
                                                : 'Make Primary',
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final v in album.versions!)
                                        ChoiceChip(
                                          label: Text(
                                            '${v.provider == 'qobuz' ? 'Qobuz' : 'Local'}'
                                            '${v.primaryFormat != null ? ' · ${v.primaryFormat!.toUpperCase()}' : ''}'
                                            ' · ${v.trackCount}t'
                                            '${v.isPrimary ? ' · Primary' : ''}',
                                          ),
                                          selected: v.id == album.id,
                                          onSelected: v.id == album.id
                                              ? null
                                              : (_) => context.pushReplacement(
                                                  albumDetailPath(
                                                    v.id,
                                                    from: widget.backLabel,
                                                  ),
                                                ),
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 20),
                                const Divider(height: 1),
                                ...trackWidgets,
                                if (similarAlbums.isNotEmpty) ...[
                                  const SizedBox(height: 32),
                                  const SectionHeader(title: 'More Like This'),
                                  const SizedBox(height: 14),
                                  GridView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: similarAlbums.length,
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: gridCols,
                                          mainAxisSpacing: 16,
                                          crossAxisSpacing: 14,
                                          childAspectRatio: 0.74,
                                        ),
                                    itemBuilder: (context, index) {
                                      final sim = similarAlbums[index];
                                      return AlbumCard(
                                        album: sim,
                                        onTap: () => context.push(
                                          albumDetailPath(
                                            sim.id,
                                            from: album.title,
                                          ),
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
        size: 208,
        borderRadius: TacetRadius.xl,
        highRes: true,
      ),
    );
  }
}

class _GlassPillButton extends StatelessWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tintColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final fg = tintColor ?? TacetColors.foreground;
    final bg = tintColor != null
        ? tintColor!.withValues(alpha: 0.12)
        : Colors.white.withValues(alpha: 0.06);
    final border = tintColor != null
        ? tintColor!.withValues(alpha: 0.35)
        : Colors.white.withValues(alpha: 0.12);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
