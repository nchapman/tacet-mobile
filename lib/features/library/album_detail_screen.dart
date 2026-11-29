import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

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

final _similarAlbumsProvider = FutureProvider.autoDispose
    .family<List<Album>, ({String albumId, SimilarMode mode})>((
      ref,
      query,
    ) async {
      final client = ref.watch(tacetClientProvider);
      if (client == null) return const [];
      try {
        final res = await client.getUnifiedSimilarAlbums(
          query.albumId,
          mode: query.mode,
          limit: 10,
        );
        return res.items;
      } catch (_) {
        if (query.mode == SimilarMode.personalized) {
          return client
              .getSimilarAlbums(query.albumId, limit: 10)
              .catchError((_) => const <Album>[]);
        }
        return const [];
      }
    });

class _AlbumDetailData {
  const _AlbumDetailData({required this.album, required this.similar});

  final Album? album;
  final List<Album> similar;
}

final _albumDetailProvider = FutureProvider.autoDispose
    .family<_AlbumDetailData, String>((ref, albumId) async {
      final client = ref.watch(tacetClientProvider);
      // Re-fetch when a library scan changes the server library ETag.
      ref.watch(tacetSessionProvider.select((s) => s.libraryStatus?.etag));
      if (client == null) {
        return const _AlbumDetailData(album: null, similar: []);
      }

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
  SimilarMode _similarMode = SimilarMode.personalized;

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
    final playback = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          trackId: s.activeZone?.currentTrack?.id,
          isPlaying: s.activeZone?.state == PlaybackState.playing,
        ),
      ),
    );
    final currentTrackId = playback.trackId;
    final isPlayingNow = playback.isPlaying;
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
                        TacetSignalBadge(
                          provider: isTopQobuz ? 'qobuz' : 'local',
                          format: topQualityBadge,
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      asyncData.when(
                        loading: () => AlbumDetailSkeleton(
                          horizontalPadding: hPad,
                          isWideHeader: isWideHeader,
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
                                  TacetButton.primary(
                                    label: isAlbumPlaying ? 'Pause' : 'Play',
                                    leadingIcon: isAlbumPlaying
                                        ? LucideIcons.pause
                                        : LucideIcons.play,
                                    pill: true,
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
                                  ),
                                  TacetButton.secondary(
                                    label: 'Play Next',
                                    leadingIcon: LucideIcons.listStart,
                                    pill: true,
                                    onPressed: () => notifier.addSource(
                                      AlbumQueueSource(album.id),
                                      position: QueuePosition.next,
                                    ),
                                  ),
                                  TacetButton.secondary(
                                    label: 'Queue',
                                    leadingIcon: LucideIcons.listPlus,
                                    pill: true,
                                    onPressed: () => notifier.addSource(
                                      AlbumQueueSource(album.id),
                                      position: QueuePosition.end,
                                    ),
                                  ),
                                  TacetRadioButton(
                                    kind: RadioSeedKind.album,
                                    seedId: album.id,
                                    fallbackLabel: album.title,
                                  ),
                                ],
                              ),
                              if (album.awards != null &&
                                  album.awards!.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: isWideHeader
                                      ? WrapAlignment.start
                                      : WrapAlignment.center,
                                  children: [
                                    for (final award in album.awards!.take(2))
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: TacetColors.sky.withValues(
                                            alpha: 0.1,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: TacetColors.sky.withValues(
                                              alpha: 0.25,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              LucideIcons.award,
                                              size: 12,
                                              color: TacetColors.sky,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              award,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: TacetColors.sky,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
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
                                      ? Center(
                                          child: isPlayingNow
                                              ? const PlayingBars()
                                              : const Icon(
                                                  LucideIcons.volume2,
                                                  size: 15,
                                                  color: TacetColors.emerald,
                                                ),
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
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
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
                                    ),
                                    if (track.explicit == true) ...[
                                      const SizedBox(width: 6),
                                      const ExplicitBadge(),
                                    ],
                                  ],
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
                                          case 'radio':
                                            triggerRadioStation(
                                              ref,
                                              kind: RadioSeedKind.track,
                                              id: track.id,
                                              fallbackLabel: track.title,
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
                                          value: 'radio',
                                          child: Text('Start Track Radio'),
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
                                  EditorialNote(
                                    text: description,
                                    title: album.title,
                                    subtitle: album.artist,
                                  ),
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
                                if ((album.releaseDate != null &&
                                        album.releaseDate!.isNotEmpty) ||
                                    (album.copyright != null &&
                                        album.copyright!.isNotEmpty) ||
                                    (album.bookletUrl != null &&
                                        album.bookletUrl!.isNotEmpty) ||
                                    (album.credits != null &&
                                        album.credits!.isNotEmpty)) ...[
                                  const SizedBox(height: 20),
                                  const Divider(height: 1),
                                  const SizedBox(height: 14),
                                  if (album.releaseDate != null &&
                                      album.releaseDate!.isNotEmpty)
                                    Text(
                                      [
                                        album.releaseDate!,
                                        if (album.label != null &&
                                            album.label!.isNotEmpty)
                                          album.label!,
                                      ].join(' · '),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: TacetColors.mutedForeground,
                                      ),
                                    ),
                                  if (album.copyright != null &&
                                      album.copyright!.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      album.copyright!,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                  ],
                                  if ((album.credits != null &&
                                          album.credits!.isNotEmpty) ||
                                      (album.bookletUrl != null &&
                                          album.bookletUrl!.isNotEmpty)) ...[
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 8,
                                      children: [
                                        if (album.credits != null &&
                                            album.credits!.isNotEmpty)
                                          TacetButton.secondary(
                                            label: 'Credits',
                                            leadingIcon: LucideIcons.users,
                                            pill: true,
                                            onPressed: () => _showCreditsSheet(
                                              context,
                                              album,
                                            ),
                                          ),
                                        if (album.bookletUrl != null &&
                                            album.bookletUrl!.isNotEmpty)
                                          TacetButton.secondary(
                                            label: 'Digital Booklet',
                                            leadingIcon: LucideIcons.fileText,
                                            pill: true,
                                            onPressed: () {
                                              final uri = Uri.tryParse(
                                                album.bookletUrl!,
                                              );
                                              if (uri != null) {
                                                launchUrl(
                                                  uri,
                                                  mode: LaunchMode
                                                      .externalApplication,
                                                );
                                              }
                                            },
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                                Builder(
                                  builder: (context) {
                                    final modeAsync =
                                        _similarMode == SimilarMode.personalized
                                        ? null
                                        : ref.watch(
                                            _similarAlbumsProvider((
                                              albumId: widget.albumId,
                                              mode: _similarMode,
                                            )),
                                          );
                                    final displayedSimilar =
                                        _similarMode == SimilarMode.personalized
                                        ? similarAlbums
                                        : (modeAsync?.value ?? const <Album>[]);
                                    final loadingSimilar =
                                        modeAsync?.isLoading ?? false;
                                    final showSection =
                                        similarAlbums.isNotEmpty ||
                                        _similarMode !=
                                            SimilarMode.personalized;
                                    if (!showSection) {
                                      return const SizedBox.shrink();
                                    }
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 32),
                                        SectionHeader(
                                          title: 'Similar Albums',
                                          trailing: SimilarModeSelect(
                                            value: _similarMode,
                                            onChanged: (m) => setState(
                                              () => _similarMode = m,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        if (loadingSimilar)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 24,
                                            ),
                                            child: Center(
                                              child: SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            ),
                                          )
                                        else if (displayedSimilar.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            child: Text(
                                              'No similar albums for this source.',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color:
                                                    TacetColors.mutedForeground,
                                              ),
                                            ),
                                          )
                                        else
                                          GridView.builder(
                                            shrinkWrap: true,
                                            physics:
                                                const NeverScrollableScrollPhysics(),
                                            itemCount: displayedSimilar.length,
                                            gridDelegate:
                                                SliverGridDelegateWithFixedCrossAxisCount(
                                                  crossAxisCount: gridCols,
                                                  mainAxisSpacing: 16,
                                                  crossAxisSpacing: 14,
                                                  childAspectRatio: 0.74,
                                                ),
                                            itemBuilder: (context, index) {
                                              final sim =
                                                  displayedSimilar[index];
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
                                    );
                                  },
                                ),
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
    final tint = tintColor;
    return TacetButton.secondary(
      label: label,
      leadingIcon: icon,
      pill: true,
      onPressed: onTap,
      style: tint == null
          ? null
          : ButtonStyler()
                .color(tint.withValues(alpha: 0.12))
                .border(.color(tint.withValues(alpha: 0.35)).width(1))
                .labelColor(tint)
                .iconColor(tint),
    );
  }
}

void _showCreditsSheet(BuildContext context, Album album) {
  final credits = album.credits ?? const <AlbumCredit>[];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TacetColors.popover,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.88,
        builder: (ctx, scrollController) {
          return SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Credits',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${album.title} · ${album.artist}',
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
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    itemCount: credits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) {
                      final credit = credits[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              credit.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: TacetColors.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              credit.roles.join(', '),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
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
