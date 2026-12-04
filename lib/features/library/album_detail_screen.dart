import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/swr_cache.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/debug_mode.dart';
import '../../core/state/default_similar_mode.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import '../../shared/widgets/section_header.dart';
import 'widgets/album_credits_sheet.dart';
import 'widgets/album_detail_header.dart';
import 'widgets/album_track_row.dart';

final _similarAlbumsProvider = StreamProvider.autoDispose
    .family<UnifiedAlbumsResponse, ({String albumId, SimilarMode mode})>((
      ref,
      query,
    ) {
      final client = ref.watch(tacetClientProvider);
      if (client == null) {
        return Stream.value(const UnifiedAlbumsResponse(items: []));
      }
      return swrLiveStream<UnifiedAlbumsResponse>((onRevalidated) async {
        try {
          return await client.getUnifiedSimilarAlbums(
            query.albumId,
            mode: query.mode,
            limit: 10,
            onRevalidated: onRevalidated,
          );
        } catch (_) {
          if (query.mode == SimilarMode.personalized) {
            final items = await client
                .getSimilarAlbums(
                  query.albumId,
                  limit: 10,
                  onRevalidated: (fresh) =>
                      onRevalidated(UnifiedAlbumsResponse(items: fresh)),
                )
                .catchError((_) => const <Album>[]);
            return UnifiedAlbumsResponse(items: items);
          }
          return const UnifiedAlbumsResponse(items: []);
        }
      });
    });

final _albumDetailProvider = StreamProvider.autoDispose.family<Album?, String>((
  ref,
  albumId,
) {
  final client = ref.watch(tacetClientProvider);
  // Re-fetch only when a library scan changes the server library ETag.
  ref.watch(tacetSessionProvider.select((s) => s.libraryRevision));
  if (client == null) return Stream.value(null);

  final controller = StreamController<Album?>();
  ref.onDispose(controller.close);

  void emit(Album? album) {
    if (!controller.isClosed) controller.add(album);
  }

  Future<void> run() async {
    // For Qobuz album IDs, if we already know this album isn't in the user's
    // library (404 negative cache), go straight to qobuzAlbum with zero wasted
    // 404 round-trips. Otherwise, if the library copy isn't in RAM cache yet,
    // race against a cached Qobuz album so revisits render immediately.
    if (albumId.startsWith('qobuz:')) {
      final extId = albumId.substring('qobuz:'.length);
      final libKey = SwrCache.keyFor(
        '/api/v1/library/albums/${Uri.encodeComponent(albumId)}',
      );
      if (client.cache.isMarkedNotFound(libKey)) {
        try {
          final qobuz = await client.qobuzAlbum(extId, onRevalidated: emit);
          emit(qobuz);
        } catch (err, st) {
          if (!controller.isClosed) controller.addError(err, st);
        }
        return;
      }
      if (client.cache.peek<Album>(libKey) == null) {
        var resolvedFromLibrary = false;
        final libFuture = client
            .getLibraryAlbum(
              albumId,
              onRevalidated: (fresh) {
                resolvedFromLibrary = true;
                emit(fresh);
              },
            )
            .then<Album?>((a) {
              resolvedFromLibrary = true;
              emit(a);
              return a;
            })
            .catchError((Object e) {
              if (e is TacetApiException && e.status == 404) {
                client.cache.markNotFound(libKey);
                return null;
              }
              throw e;
            });

        try {
          final qobuz = await client.qobuzAlbum(
            extId,
            onRevalidated: (fresh) {
              if (!resolvedFromLibrary) emit(fresh);
            },
          );
          if (!resolvedFromLibrary) emit(qobuz);
          await libFuture.catchError((_) => null);
          return;
        } catch (qobuzErr, st) {
          try {
            final lib = await libFuture;
            if (lib != null) return;
            if (!controller.isClosed) controller.addError(qobuzErr, st);
          } catch (libErr, libSt) {
            if (!controller.isClosed) controller.addError(libErr, libSt);
          }
          return;
        }
      }
    }

    try {
      final album = await client.getLibraryAlbum(albumId, onRevalidated: emit);
      emit(album);
    } on TacetApiException catch (e) {
      if (e.status == 404 && albumId.startsWith('qobuz:')) {
        final libKey = SwrCache.keyFor(
          '/api/v1/library/albums/${Uri.encodeComponent(albumId)}',
        );
        client.cache.markNotFound(libKey);
        try {
          final qobuz = await client.qobuzAlbum(
            albumId.substring('qobuz:'.length),
            onRevalidated: emit,
          );
          emit(qobuz);
        } catch (err, st) {
          if (!controller.isClosed) controller.addError(err, st);
        }
        return;
      }
      if (!controller.isClosed) controller.addError(e);
    } catch (err, st) {
      if (!controller.isClosed) controller.addError(err, st);
    }
  }

  unawaited(run());
  return controller.stream;
});

class AlbumDetailScreen extends ConsumerStatefulWidget {
  const AlbumDetailScreen({super.key, required this.albumId, this.backLabel});

  final String albumId;
  final String? backLabel;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen>
    with AmbientArtworkClaim {
  bool _togglingLibrary = false;
  bool _savingPrimary = false;

  /// Developer-mode override (web's `userSelection`); null → default mode.
  /// Only honored while Developer Mode is on (web's `hasUserOverride`).
  SimilarMode? _similarModeOverride;

  /// Server clamp remembered against the default it was derived from (web's
  /// `clampedSelection`), so the selection survives rebuilds without
  /// oscillating between the requested and the advertised mode.
  ({SimilarMode base, SimilarMode mode})? _similarModeClamp;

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
    final asyncAlbum = ref.watch(_albumDetailProvider(widget.albumId));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final gridCols = TacetBreakpoints.albumGridColumns(contentWidth);
    final isWideHeader = width >= 680;

    final loadedAlbum = asyncAlbum.maybeWhen(
      data: (a) => a,
      orElse: () => null,
    );
    final heroArtwork = loadedAlbum?.artworkUrl;
    syncAmbientArtwork(heroArtwork);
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
      backgroundColor: TacetColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AmbientBackdrop(artworkUrl: heroArtwork),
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: TacetButton.ghost(
                          leadingIcon: LucideIcons.arrowLeft,
                          label: widget.backLabel ?? 'Albums',
                          compact: true,
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/albums'),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                    slivers: asyncAlbum.when(
                      loading: () => [
                        AlbumDetailSkeleton(
                          horizontalPadding: hPad,
                          isWideHeader: isWideHeader,
                        ),
                      ],
                      error: (err, _) => [
                        SliverFillRemaining(
                          child: Center(
                            child: Text(
                              'Could not load album: $err',
                              style: const TextStyle(
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      ],
                      data: (album) {
                        if (album == null) {
                          return const [
                            SliverFillRemaining(
                              child: Center(
                                child: Text(
                                  'Album not found',
                                  style: TextStyle(
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                              ),
                            ),
                          ];
                        }

                        final tracks = album.tracks ?? const <Track>[];
                        final trackIds = tracks.map((t) => t.id).toSet();
                        final discNumbers = tracks
                            .map((t) => t.discNumber ?? 1)
                            .toSet();
                        final isMultiDisc = discNumbers.length > 1;
                        final isRemote =
                            album.sourceType == 'remote' ||
                            album.source == 'qobuz';
                        // Web's useSimilarQuery: the selection is the user
                        // override (Developer Mode only), else a remembered
                        // clamp, else the default mode; the request runs under
                        // the selection and the server-reported modes clamp
                        // what is shown/used.
                        final debugMode = ref.watch(debugModeProvider);
                        final defaultMode = ref.watch(
                          defaultSimilarModeProvider,
                        );
                        final hasOverride =
                            debugMode && _similarModeOverride != null;
                        final selectedMode = hasOverride
                            ? _similarModeOverride!
                            : _similarModeClamp?.base == defaultMode
                            ? _similarModeClamp!.mode
                            : defaultMode;
                        final similarAsync = ref.watch(
                          _similarAlbumsProvider((
                            albumId: widget.albumId,
                            mode: selectedMode,
                          )),
                        );
                        final displayedSimilar =
                            (similarAsync.value?.items ?? const <Album>[])
                                .where((s) => s.id != album.id)
                                .take(6)
                                .toList(growable: false);
                        final loadingSimilar = similarAsync.isLoading;
                        final availableSimilarModes =
                            similarAsync.value?.availableModes ??
                            const <SimilarMode>[];
                        final similarMode = clampSimilarMode(
                          selectedMode,
                          availableSimilarModes,
                        );
                        if (similarMode != selectedMode) {
                          // Web's useEffect: rewrite an override to the
                          // clamped mode, or remember the clamp for this default.
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            setState(() {
                              if (hasOverride) {
                                _similarModeOverride = similarMode;
                              } else {
                                _similarModeClamp = (
                                  base: defaultMode,
                                  mode: similarMode,
                                );
                              }
                            });
                          });
                        }
                        final showSimilarSection =
                            displayedSimilar.isNotEmpty ||
                            similarMode != defaultMode;

                        // Flatten multi-disc headers + track indices into a
                        // lightweight entry list so SliverList.builder only
                        // builds visible rows.
                        final rowEntries =
                            <({int? discHeader, int? trackIndex})>[];
                        int? lastDisc;
                        for (var i = 0; i < tracks.length; i++) {
                          final disc = tracks[i].discNumber ?? 1;
                          if (isMultiDisc && disc != lastDisc) {
                            lastDisc = disc;
                            rowEntries.add((
                              discHeader: disc,
                              trackIndex: null,
                            ));
                          }
                          rowEntries.add((discHeader: null, trackIndex: i));
                        }

                        return [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 0),
                            sliver: SliverToBoxAdapter(
                              child: AlbumDetailHeader(
                                album: album,
                                trackIds: trackIds,
                                tracks: tracks,
                                isWideHeader: isWideHeader,
                                isRemote: isRemote,
                                togglingLibrary: _togglingLibrary,
                                savingPrimary: _savingPrimary,
                                backLabel: widget.backLabel,
                                onToggleRemoteLibrary: () =>
                                    _toggleRemoteLibrary(album),
                                onMakePrimary: () => _makePrimary(album),
                              ),
                            ),
                          ),
                          // Lazily build only visible track rows & disc headers.
                          SliverPadding(
                            padding: EdgeInsets.symmetric(horizontal: hPad),
                            sliver: SliverList.builder(
                              itemCount: rowEntries.length,
                              itemBuilder: (context, entryIndex) {
                                final entry = rowEntries[entryIndex];
                                if (entry.discHeader != null) {
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      6,
                                      16,
                                      6,
                                      6,
                                    ),
                                    child: Text(
                                      'DISC ${entry.discHeader}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.9,
                                        color: TacetColors.subtleForeground,
                                      ),
                                    ),
                                  );
                                }
                                final trackIdx = entry.trackIndex!;
                                final track = tracks[trackIdx];
                                return AlbumTrackRow(
                                  album: album,
                                  track: track,
                                  trackIndex: trackIdx,
                                  isRemote: isRemote,
                                  onAddRemoteTrack: _addRemoteTrack,
                                );
                              },
                            ),
                          ),
                          if (AlbumFooterMetadata.hasContent(album))
                            SliverPadding(
                              padding: EdgeInsets.symmetric(horizontal: hPad),
                              sliver: SliverToBoxAdapter(
                                child: AlbumFooterMetadata(album: album),
                              ),
                            ),
                          if (showSimilarSection) ...[
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(hPad, 32, hPad, 14),
                              sliver: SliverToBoxAdapter(
                                child: SectionHeader(
                                  title: 'Suggested Albums',
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (displayedSimilar.isNotEmpty)
                                        TacetRadioIconButton(
                                          kind: RadioSeedKind.album,
                                          seedId: album.id,
                                          tooltip: 'Start Album Radio from Suggested Albums',
                                          options: RadioStartOptions(
                                            candidateAlbumIds: displayedSimilar
                                                .map((a) => a.id)
                                                .toList(growable: false),
                                            keySuffix: 'suggested',
                                          ),
                                        ),
                                      if (debugMode &&
                                          availableSimilarModes.length > 1)
                                        SimilarModeSelect(
                                          value: similarMode,
                                          availableModes: availableSimilarModes,
                                          onChanged: (m) => setState(() {
                                            _similarModeOverride = m;
                                            _similarModeClamp = null;
                                          }),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (loadingSimilar)
                              SliverPadding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: hPad,
                                  vertical: 24,
                                ),
                                sliver: const SliverToBoxAdapter(
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else if (displayedSimilar.isEmpty)
                              SliverPadding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: hPad,
                                  vertical: 16,
                                ),
                                sliver: const SliverToBoxAdapter(
                                  child: Text(
                                    'No similar albums for this source.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: EdgeInsets.symmetric(horizontal: hPad),
                                sliver: SliverGrid(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: gridCols,
                                        mainAxisSpacing: 16,
                                        crossAxisSpacing: 14,
                                        childAspectRatio: 0.74,
                                      ),
                                  delegate: SliverChildBuilderDelegate((
                                    context,
                                    index,
                                  ) {
                                    final sim = displayedSimilar[index];
                                    return AlbumCard(
                                      album: sim,
                                      onTap: () => context.push(
                                        albumDetailPath(
                                          sim.id,
                                          from: album.title,
                                        ),
                                      ),
                                    );
                                  }, childCount: displayedSimilar.length),
                                ),
                              ),
                          ],
                          SliverToBoxAdapter(
                            child: SizedBox(height: isTablet ? 40 : 104),
                          ),
                        ];
                      },
                    ),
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
