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
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/ambient_backdrop.dart';
import '../../shared/widgets/section_header.dart';
import 'widgets/artist_detail_sections.dart';

/// Web's `useSimilarQuery` for the Suggested Artists shelf: one query per
/// mode, kept separate from the artist detail so switching modes (and the
/// default mode changing when the model loads) never reloads the page.
final _similarArtistsProvider = StreamProvider.autoDispose
    .family<
      UnifiedArtistsResponse,
      ({String name, int? qobuzId, SimilarMode mode})
    >((ref, query) {
      final client = ref.watch(tacetClientProvider);
      if (client == null) {
        return Stream.value(const UnifiedArtistsResponse(items: []));
      }
      return swrLiveStream<UnifiedArtistsResponse>((onRevalidated) async {
        try {
          return await client.getUnifiedSimilarArtists(
            query.name,
            qobuzId: query.qobuzId,
            mode: query.mode,
            limit: 10,
            onRevalidated: onRevalidated,
          );
        } catch (_) {
          return const UnifiedArtistsResponse(items: []);
        }
      });
    });

class _ArtistDetailData {
  const _ArtistDetailData({required this.libraryAlbums, this.qobuzDetail});

  final List<Album> libraryAlbums;
  final QobuzArtistDetail? qobuzDetail;

  _ArtistDetailData copyWith({
    List<Album>? libraryAlbums,
    QobuzArtistDetail? qobuzDetail,
  }) {
    return _ArtistDetailData(
      libraryAlbums: libraryAlbums ?? this.libraryAlbums,
      qobuzDetail: qobuzDetail ?? this.qobuzDetail,
    );
  }
}

typedef _ArtistQuery = ({String name, int? qobuzId});

final _artistDetailProvider = StreamProvider.autoDispose
    .family<_ArtistDetailData, _ArtistQuery>((ref, query) {
      final client = ref.watch(tacetClientProvider);
      ref.watch(tacetSessionProvider.select((s) => s.libraryRevision));
      if (client == null) {
        return Stream.value(const _ArtistDetailData(libraryAlbums: []));
      }

      final controller = StreamController<_ArtistDetailData>();
      ref.onDispose(controller.close);

      var initialEmitted = false;
      var current = const _ArtistDetailData(libraryAlbums: []);
      List<Album>? pendingLibrary;
      QobuzArtistDetail? pendingQobuz;

      void emitLive(_ArtistDetailData next) {
        current = next;
        if (initialEmitted && !controller.isClosed) {
          controller.add(current);
        }
      }

      Future.wait([
        client
            .listLibraryAlbums(
              artist: query.name,
              groupVersions: true,
              limit: 80,
              onRevalidated: (fresh) {
                if (!initialEmitted) {
                  pendingLibrary = fresh.items;
                } else {
                  emitLive(current.copyWith(libraryAlbums: fresh.items));
                }
              },
            )
            .then((p) => p.items)
            .catchError((_) => const <Album>[]),
        client
            .qobuzArtist(
              id: query.qobuzId,
              name: query.qobuzId == null ? query.name : null,
              onRevalidated: (fresh) {
                if (!initialEmitted) {
                  pendingQobuz = fresh;
                } else {
                  emitLive(current.copyWith(qobuzDetail: fresh));
                }
              },
            )
            .then<QobuzArtistDetail?>((v) => v)
            .catchError((_) => null),
      ]).then(
        (results) {
          if (controller.isClosed) return;
          current = _ArtistDetailData(
            libraryAlbums: pendingLibrary ?? results[0] as List<Album>,
            qobuzDetail: pendingQobuz ?? results[1] as QobuzArtistDetail?,
          );
          initialEmitted = true;
          controller.add(current);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        },
      );

      return controller.stream;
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

class _ArtistDetailScreenState extends ConsumerState<ArtistDetailScreen>
    with AmbientArtworkClaim {
  /// Developer-mode override (web's `userSelection`); null → default mode.
  /// Only honored while Developer Mode is on (web's `hasUserOverride`).
  SimilarMode? _similarModeOverride;

  /// Server clamp remembered against the default it was derived from (web's
  /// `clampedSelection`), so the selection survives rebuilds without
  /// oscillating between the requested and the advertised mode.
  ({SimilarMode base, SimilarMode mode})? _similarModeClamp;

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
    syncAmbientArtwork(heroArtwork);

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
                    children: [
                      Flexible(
                        child: TacetButton.ghost(
                          leadingIcon: LucideIcons.arrowLeft,
                          label: widget.backLabel ?? 'Artists',
                          compact: true,
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/artists'),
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
                          final bio = stripHtml(qobuz?.artist.biography);

                          // Resolve the Suggested Artists once, up front, so the
                          // section header can seed "Artist Radio from Suggested
                          // Artists" from the same list the grid renders.
                          // Web's useSimilarQuery: the selection is the user
                          // override (Developer Mode only), else a remembered
                          // clamp, else the default mode; the request runs
                          // under the selection and the server-reported modes
                          // clamp what is shown/used.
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
                          // Web's readyForUnifiedSimilar: with Qobuz connected,
                          // wait for the artist id (or the remote lookup to
                          // finish) before the unified query.
                          final qobuzConnected = ref.watch(
                            tacetSessionProvider.select(
                              (s) => s.qobuzStatus?.authenticated ?? false,
                            ),
                          );
                          final similarArtistId =
                              widget.qobuzArtistId ?? qobuz?.artist.id;
                          final readyForUnifiedSimilar =
                              !qobuzConnected ||
                              widget.qobuzArtistId != null ||
                              asyncData.hasValue;
                          final modeAsync = readyForUnifiedSimilar
                              ? ref.watch(
                                  _similarArtistsProvider((
                                    name: widget.artistName,
                                    qobuzId: similarArtistId,
                                    mode: selectedMode,
                                  )),
                                )
                              : null;
                          final availableSimilarModes =
                              modeAsync?.value?.availableModes ??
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
                          final isBlendedMode =
                              similarMode == SimilarMode.personalized ||
                              similarMode == SimilarMode.smart;
                          final qobuzSimilar =
                              qobuz?.similarArtists ?? const <QobuzArtist>[];
                          final unified =
                              modeAsync?.value?.items ??
                              const <UnifiedArtistItem>[];
                          final loadingSimilar = modeAsync?.isLoading ?? false;
                          // Web: unified results win; while they warm up in a
                          // blended mode the inline Qobuz similar artists show.
                          final suggestedArtists = unified.isNotEmpty
                              ? unified
                              : isBlendedMode
                              ? qobuzSimilar
                                    .where((a) => a.id != similarArtistId)
                                    .map(
                                      (a) => UnifiedArtistItem(
                                        name: a.name,
                                        qobuzId: a.id,
                                        artworkUrl: a.artworkUrl,
                                        inLibrary: false,
                                        albumCount: a.albumsCount ?? 0,
                                        trackCount: 0,
                                        score: 0,
                                      ),
                                    )
                                    .toList(growable: false)
                              : const <UnifiedArtistItem>[];
                          // Web hides the shelf when a blended mode has nothing
                          // to show and is not loading; Qobuz mode always shows.
                          final showSimilarArtists =
                              suggestedArtists.isNotEmpty ||
                              loadingSimilar ||
                              !isBlendedMode;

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
                            sliver: SliverMainAxisGroup(
                              slivers: [
                                SliverToBoxAdapter(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          AlbumArt(
                                            artworkUrl: heroArtwork,
                                            size: isTablet ? 104 : 80,
                                            borderRadius: isTablet ? 52 : 40,
                                            placeholderIcon: LucideIcons.user,
                                            highRes: false,
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                // Web's ArtistHero labels
                                                // the hero with a small
                                                // uppercase eyebrow.
                                                const Text(
                                                  'Artist',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 1.2,
                                                    color: TacetColors
                                                        .mutedForeground,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  displayName,
                                                  style: const TextStyle(
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.5,
                                                    color:
                                                        TacetColors.foreground,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                // Web: the artist hero's
                                                // only action is a radio
                                                // circle at the end of the
                                                // row, beside the subtitle.
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        heroSubtitle,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          color: TacetColors
                                                              .mutedForeground,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    TacetRadioButton.circle(
                                                      kind:
                                                          RadioSeedKind.artist,
                                                      seedId:
                                                          qobuz != null &&
                                                              qobuz.artist.id >
                                                                  0
                                                          ? 'qobuz:${qobuz.artist.id}'
                                                          : displayName,
                                                      fallbackLabel:
                                                          displayName,
                                                    ),
                                                  ],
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
                                        for (
                                          var i = 0;
                                          i < popularTracks.length;
                                          i++
                                        )
                                          ArtistPopularTrackRow(
                                            track: popularTracks[i],
                                            onPlay: () => notifier.playSource(
                                              TracksQueueSource([
                                                popularTracks[i].id,
                                              ]),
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
                                    ],
                                  ),
                                ),
                                if (data.libraryAlbums.isNotEmpty) ...[
                                  const SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        top: 28,
                                        bottom: 12,
                                      ),
                                      child: SectionHeader(
                                        title: 'In Your Library',
                                      ),
                                    ),
                                  ),
                                  SliverList.builder(
                                    itemCount: data.libraryAlbums.length,
                                    itemBuilder: (context, index) {
                                      final album = data.libraryAlbums[index];
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        child: StackedLibraryAlbumRow(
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
                                      );
                                    },
                                  ),
                                ],
                                if (remoteOnlyAlbums.isNotEmpty) ...[
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: 24,
                                        bottom: 12,
                                      ),
                                      child: SectionHeader(
                                        title: data.libraryAlbums.isNotEmpty
                                            ? 'More on Qobuz'
                                            : 'On Qobuz',
                                      ),
                                    ),
                                  ),
                                  SliverGrid.builder(
                                    itemCount: remoteOnlyAlbums.length,
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: gridCols,
                                          mainAxisSpacing: 18,
                                          crossAxisSpacing: 14,
                                          childAspectRatio: 0.74,
                                        ),
                                    itemBuilder: (context, index) {
                                      final album = remoteOnlyAlbums[index];
                                      return AlbumCard(
                                        album: album,
                                        onTap: () => context.push(
                                          albumDetailPath(
                                            album.id,
                                            from: displayName,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                                if (showSimilarArtists)
                                  SliverToBoxAdapter(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        const SizedBox(height: 28),
                                        SectionHeader(
                                          title: 'Suggested Artists',
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (suggestedArtists.isNotEmpty)
                                                TacetRadioIconButton(
                                                  kind: RadioSeedKind.artist,
                                                  // Server accepts a numeric Qobuz
                                                  // ID, `qobuz:<id>`, or a name.
                                                  seedId:
                                                      widget.qobuzArtistId !=
                                                          null
                                                      ? 'qobuz:${widget.qobuzArtistId}'
                                                      : displayName,
                                                  tooltip: 'Start Artist Radio from Suggested Artists',
                                                  options: RadioStartOptions(
                                                    candidateArtistIds:
                                                        suggestedArtists
                                                            .map(
                                                              (a) =>
                                                                  a.qobuzId !=
                                                                      null
                                                                  ? 'qobuz:${a.qobuzId}'
                                                                  : a.name,
                                                            )
                                                            .toList(
                                                              growable: false,
                                                            ),
                                                    keySuffix: 'suggested',
                                                  ),
                                                ),
                                              if (debugMode &&
                                                  availableSimilarModes.length >
                                                      1)
                                                SimilarModeSelect(
                                                  value: similarMode,
                                                  availableModes:
                                                      availableSimilarModes,
                                                  onChanged: (m) => setState(
                                                    () {
                                                      _similarModeOverride = m;
                                                      _similarModeClamp = null;
                                                    },
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Builder(
                                          builder: (context) {
                                            if (modeAsync?.isLoading == true) {
                                              return const Padding(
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
                                              );
                                            }
                                            final items = suggestedArtists;
                                            if (items.isEmpty) {
                                              return const Padding(
                                                padding: EdgeInsets.symmetric(
                                                  vertical: 16,
                                                ),
                                                child: Text(
                                                  'No suggested artists found for this source.',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: TacetColors
                                                        .mutedForeground,
                                                  ),
                                                ),
                                              );
                                            }
                                            return SizedBox(
                                              height: 124,
                                              child: ListView.separated(
                                                scrollDirection:
                                                    Axis.horizontal,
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
                                                                LucideIcons
                                                                    .user,
                                                          ),
                                                          const SizedBox(
                                                            height: 8,
                                                          ),
                                                          Text(
                                                            sim.name,
                                                            maxLines: 2,
                                                            textAlign: TextAlign
                                                                .center,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: const TextStyle(
                                                              fontSize: 12,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w500,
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
                                    ),
                                  ),
                              ],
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

final _normTitleRe = RegExp(r'[^a-z0-9]+');

String _normTitle(String title) =>
    title.toLowerCase().replaceAll(_normTitleRe, '');
