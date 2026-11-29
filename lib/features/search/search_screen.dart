import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import '../../shared/widgets/album_card.dart';
import '../../shared/widgets/section_header.dart';
import 'search_dedup.dart';
import 'widgets/search_result_widgets.dart';

export 'search_dedup.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _libDebounce;
  Timer? _qobuzDebounce;
  Timer? _topPrefetchDebounce;
  String _query = '';
  LibrarySearchResult? _libraryResult;
  QobuzSearchResult? _qobuzResult;
  bool _loadingLibrary = false;
  bool _loadingQobuz = false;
  String? _libraryError;
  String? _qobuzError;

  @override
  void dispose() {
    _libDebounce?.cancel();
    _qobuzDebounce?.cancel();
    _topPrefetchDebounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _libDebounce?.cancel();
    _qobuzDebounce?.cancel();
    _topPrefetchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _query = '';
        _libraryResult = null;
        _qobuzResult = null;
        _loadingLibrary = false;
        _loadingQobuz = false;
        _libraryError = null;
        _qobuzError = null;
      });
      return;
    }

    setState(() {
      _query = trimmed;
      _qobuzResult = null;
    });

    // Tier 1: instant library search (60ms debounce)
    _libDebounce = Timer(const Duration(milliseconds: 60), () {
      _runLibrarySearch(trimmed);
    });

    // Tier 2: Qobuz catalog search (280ms debounce, only when authenticated)
    final qobuzAuthed =
        ref.read(tacetSessionProvider).qobuzStatus?.authenticated ?? false;
    if (qobuzAuthed) {
      _qobuzDebounce = Timer(const Duration(milliseconds: 280), () {
        _runQobuzSearch(trimmed);
      });
    } else {
      setState(() {
        _qobuzResult = null;
        _loadingQobuz = false;
      });
    }
  }

  Future<void> _runLibrarySearch(String query) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    setState(() {
      _loadingLibrary = true;
      _libraryError = null;
    });
    try {
      final result = await client.searchLibrary(query, limit: 8);
      if (!mounted || _query != query) return;
      setState(() {
        _libraryResult = result;
        _loadingLibrary = false;
      });
      final top = result.topResult;
      if (top != null) {
        _topPrefetchDebounce?.cancel();
        _topPrefetchDebounce = Timer(const Duration(milliseconds: 350), () {
          if (!mounted || _query != query) return;
          final prefetcher = ref.read(prefetcherProvider);
          if (prefetcher == null) return;
          if (top.album != null) {
            prefetcher.prefetchAlbum(top.album!, highPriority: false);
          } else if (top.artist != null) {
            prefetcher.prefetchArtist(top.artist!.name, highPriority: false);
          }
        });
      }
    } catch (e) {
      if (!mounted || _query != query) return;
      setState(() {
        _libraryError = '$e';
        _loadingLibrary = false;
      });
    }
  }

  Future<void> _runQobuzSearch(String query) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    setState(() => _loadingQobuz = true);
    try {
      final result = await client.qobuzSearch(query, limit: 12);
      if (!mounted || _query != query) return;
      setState(() {
        _qobuzResult = result;
        _qobuzError = null;
        _loadingQobuz = false;
      });
    } catch (_) {
      if (!mounted || _query != query) return;
      setState(() {
        _qobuzResult = null;
        _qobuzError = 'Qobuz search unavailable';
        _loadingQobuz = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final qobuzAuthed = ref.watch(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final gridCols = TacetBreakpoints.albumGridColumns(contentWidth);

    final lib = _libraryResult;
    final hasLibraryMatches =
        lib != null &&
        (lib.topResult != null ||
            lib.artists.isNotEmpty ||
            lib.albums.isNotEmpty ||
            lib.tracks.isNotEmpty);

    // Deduplicate Qobuz results against library matches using normalized keys.
    final qobuzArtists = deduplicateQobuzArtists(
      _qobuzResult?.artists ?? const <QobuzArtist>[],
      lib?.artists ?? const <ArtistSummary>[],
    );
    final qobuzAlbums = deduplicateQobuzAlbums(
      _qobuzResult?.albums ?? const <Album>[],
      lib?.albums ?? const <Album>[],
    );
    final qobuzTracks = deduplicateQobuzTracks(
      _qobuzResult?.tracks ?? const <Track>[],
      lib?.tracks ?? const <Track>[],
    );
    final hasQobuzMatches =
        qobuzArtists.isNotEmpty ||
        qobuzAlbums.isNotEmpty ||
        qobuzTracks.isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
            child: TacetTextField(
              controller: _controller,
              onChanged: _onChanged,
              hintText: 'What do you want to listen to?',
              leading: const Icon(
                LucideIcons.search,
                size: 18,
                color: TacetColors.mutedForeground,
              ),
              trailing: _controller.text.isNotEmpty
                  ? TacetIconButton.ghost(
                      icon: LucideIcons.x,
                      semanticLabel: 'Clear search',
                      size: 26,
                      iconSize: 15,
                      iconColor: TacetColors.mutedForeground,
                      onPressed: () {
                        _controller.clear();
                        _onChanged('');
                      },
                    )
                  : null,
            ),
          ),
          const TacetDivider(),
          Expanded(
            child: _query.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        36,
                        0,
                        36,
                        isTablet ? 40 : 88,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: TacetColors.border),
                            ),
                            child: const Icon(
                              LucideIcons.search,
                              size: 24,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Find anything in your music',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: TacetColors.foreground,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            qobuzAuthed
                                ? 'Search by artist, album, or song. Results from your library appear instantly on top, followed by Qobuz catalog results below.'
                                : 'Search by artist, album, or song. Results from your library appear instantly.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          16,
                          hPad,
                          isTablet ? 40 : 104,
                        ),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Tier 1: In Your Library
                                  const Text(
                                    'IN YOUR LIBRARY',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.1,
                                      color: TacetColors.subtleForeground,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  if (_loadingLibrary && lib == null)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 20,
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
                                    )
                                  else if (_libraryError != null)
                                    Text(
                                      _libraryError!,
                                      style: const TextStyle(
                                        color: TacetColors.mutedForeground,
                                      ),
                                    )
                                  else if (!hasLibraryMatches)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        'No matches in your library for "$_query".',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      ),
                                    )
                                  else ...[
                                    if (lib.topResult != null) ...[
                                      const SectionHeader(title: 'Top Result'),
                                      const SizedBox(height: 10),
                                      TopResultCard(result: lib.topResult!),
                                      const SizedBox(height: 24),
                                    ],
                                    if (lib.tracks.isNotEmpty) ...[
                                      const SectionHeader(title: 'Songs'),
                                      const SizedBox(height: 8),
                                      for (final track in lib.tracks.take(5))
                                        SearchTrackRow(track: track),
                                      const SizedBox(height: 24),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                            if (lib != null &&
                                _libraryError == null &&
                                hasLibraryMatches &&
                                lib.albums.isNotEmpty) ...[
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: 12),
                                  child: SectionHeader(title: 'Albums'),
                                ),
                              ),
                              SliverGrid.builder(
                                itemCount: lib.albums.take(6).length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: gridCols,
                                      mainAxisSpacing: 16,
                                      crossAxisSpacing: 14,
                                      childAspectRatio: 0.74,
                                    ),
                                itemBuilder: (context, index) {
                                  final album = lib.albums[index];
                                  return AlbumCard(
                                    album: album,
                                    onTap: () => context.push(
                                      albumDetailPath(album.id, from: 'Search'),
                                    ),
                                  );
                                },
                              ),
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 24),
                              ),
                            ],
                            if (lib != null &&
                                _libraryError == null &&
                                hasLibraryMatches &&
                                lib.artists.isNotEmpty)
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SectionHeader(title: 'Artists'),
                                    const SizedBox(height: 8),
                                    for (final artist in lib.artists)
                                      TacetListRow(
                                        horizontalPadding: 6,
                                        verticalPadding: 8,
                                        leading: AlbumArt(
                                          artworkUrl: artist.artworkUrl,
                                          size: 44,
                                          borderRadius: 22,
                                          placeholderIcon: LucideIcons.user,
                                        ),
                                        onTap: () => context.push(
                                          artistDetailPath(
                                            artist.name,
                                            from: 'Search',
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              artist.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                                color: TacetColors.foreground,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color:
                                                    TacetColors.mutedForeground,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 20),
                                  ],
                                ),
                              ),
                            // Tier 2: On Qobuz
                            if (qobuzAuthed) ...[
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Divider(height: 1),
                                    ),
                                    Row(
                                      children: [
                                        const Text(
                                          'ON QOBUZ',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1.1,
                                            color: TacetColors.sky,
                                          ),
                                        ),
                                        if (_loadingQobuz) ...[
                                          const SizedBox(width: 10),
                                          const SizedBox(
                                            width: 12,
                                            height: 12,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 1.5,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          const Text(
                                            'Searching Qobuz…',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color:
                                                  TacetColors.mutedForeground,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (!_loadingQobuz && _qobuzError != null)
                                      Text(
                                        _qobuzError!,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: Color(0xFFF87171),
                                        ),
                                      )
                                    else if (!_loadingQobuz && !hasQobuzMatches)
                                      Text(
                                        'No additional matches on Qobuz for "$_query".',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      )
                                    else if (qobuzArtists.isNotEmpty) ...[
                                      const SectionHeader(title: 'Artists'),
                                      const SizedBox(height: 8),
                                      for (final artist in qobuzArtists)
                                        TacetListRow(
                                          horizontalPadding: 6,
                                          verticalPadding: 8,
                                          leading: AlbumArt(
                                            artworkUrl: artist.artworkUrl,
                                            size: 44,
                                            borderRadius: 22,
                                            placeholderIcon: LucideIcons.user,
                                          ),
                                          onTap: () => context.push(
                                            artistDetailPath(
                                              artist.name,
                                              qobuzId: artist.id,
                                              from: 'Search',
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                artist.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
                                                  color: TacetColors.foreground,
                                                ),
                                              ),
                                              if (artist.albumsCount !=
                                                  null) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${artist.albumsCount} releases',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: TacetColors
                                                        .mutedForeground,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      const SizedBox(height: 20),
                                    ],
                                  ],
                                ),
                              ),
                              if (hasQobuzMatches &&
                                  qobuzAlbums.isNotEmpty) ...[
                                const SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.only(bottom: 12),
                                    child: SectionHeader(title: 'Albums'),
                                  ),
                                ),
                                SliverGrid.builder(
                                  itemCount: qobuzAlbums.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: gridCols,
                                        mainAxisSpacing: 16,
                                        crossAxisSpacing: 14,
                                        childAspectRatio: 0.74,
                                      ),
                                  itemBuilder: (context, index) {
                                    final album = qobuzAlbums[index];
                                    return AlbumCard(
                                      album: album,
                                      onTap: () => context.push(
                                        albumDetailPath(
                                          album.id,
                                          from: 'Search',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                const SliverToBoxAdapter(
                                  child: SizedBox(height: 24),
                                ),
                              ],
                              if (hasQobuzMatches && qobuzTracks.isNotEmpty)
                                SliverToBoxAdapter(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const SectionHeader(title: 'Songs'),
                                      const SizedBox(height: 8),
                                      for (final track in qobuzTracks)
                                        SearchTrackRow(track: track),
                                    ],
                                  ),
                                ),
                            ],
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
