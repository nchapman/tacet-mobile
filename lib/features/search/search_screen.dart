import 'dart:async';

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
import '../../shared/widgets/section_header.dart';

/// Normalizes a search string for cross-source deduplication (lowercase,
/// collapses non-alphanumeric punctuation to single spaces), matching
/// `web/src/components/SearchView.tsx`.
String normalizeSearchKey(String raw) => raw
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

/// Deduplicates Qobuz artists against library artists using normalized names.
List<QobuzArtist> deduplicateQobuzArtists(
  List<QobuzArtist> qobuzArtists,
  List<ArtistSummary> libraryArtists, {
  int limit = 6,
}) {
  final seen = libraryArtists
      .map((a) => normalizeSearchKey(a.name))
      .where((k) => k.isNotEmpty)
      .toSet();
  return qobuzArtists
      .where((a) {
        final key = normalizeSearchKey(a.name);
        return key.isEmpty || !seen.contains(key);
      })
      .take(limit)
      .toList(growable: false);
}

/// Deduplicates Qobuz albums against library albums by ID, `inLibrary`, and
/// normalized `artist::title` key.
List<Album> deduplicateQobuzAlbums(
  List<Album> qobuzAlbums,
  List<Album> libraryAlbums, {
  int limit = 12,
}) {
  final ids = libraryAlbums.map((a) => a.id).toSet();
  final pairs = <String>{};
  for (final a in libraryAlbums) {
    final artist = normalizeSearchKey(a.artist);
    final title = normalizeSearchKey(a.title);
    if (artist.isNotEmpty && title.isNotEmpty) {
      pairs.add('$artist::$title');
    }
  }
  return qobuzAlbums
      .where((a) {
        if (a.inLibrary == true || ids.contains(a.id)) return false;
        final artist = normalizeSearchKey(a.artist);
        final title = normalizeSearchKey(a.title);
        if (artist.isEmpty || title.isEmpty) return true;
        return !pairs.contains('$artist::$title');
      })
      .take(limit)
      .toList(growable: false);
}

/// Deduplicates Qobuz tracks against library tracks by ID and normalized
/// `artist::title` key.
List<Track> deduplicateQobuzTracks(
  List<Track> qobuzTracks,
  List<Track> libraryTracks, {
  int limit = 6,
}) {
  final ids = libraryTracks.map((t) => t.id).toSet();
  final pairs = <String>{};
  for (final t in libraryTracks) {
    final artist = normalizeSearchKey(t.artist);
    final title = normalizeSearchKey(t.title);
    if (artist.isNotEmpty && title.isNotEmpty) {
      pairs.add('$artist::$title');
    }
  }
  return qobuzTracks
      .where((t) {
        if (ids.contains(t.id)) return false;
        final artist = normalizeSearchKey(t.artist);
        final title = normalizeSearchKey(t.title);
        if (artist.isEmpty || title.isEmpty) return true;
        return !pairs.contains('$artist::$title');
      })
      .take(limit)
      .toList(growable: false);
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _libDebounce;
  Timer? _qobuzDebounce;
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
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _libDebounce?.cancel();
    _qobuzDebounce?.cancel();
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
    final notifier = ref.read(tacetSessionProvider.notifier);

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
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      16,
                      hPad,
                      isTablet ? 40 : 104,
                    ),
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
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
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
                          padding: const EdgeInsets.symmetric(vertical: 8),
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
                          _TopResultCard(result: lib.topResult!),
                          const SizedBox(height: 24),
                        ],
                        if (lib.tracks.isNotEmpty) ...[
                          const SectionHeader(title: 'Songs'),
                          const SizedBox(height: 8),
                          for (final track in lib.tracks.take(5))
                            _SearchTrackRow(
                              track: track,
                              onPlay: () => notifier.playSource(
                                TracksQueueSource([track.id]),
                              ),
                              onPlayNext: () => notifier.addSource(
                                TracksQueueSource([track.id]),
                                position: QueuePosition.next,
                              ),
                              onAddToQueue: () => notifier.addSource(
                                TracksQueueSource([track.id]),
                                position: QueuePosition.end,
                              ),
                            ),
                          const SizedBox(height: 24),
                        ],
                        if (lib.albums.isNotEmpty) ...[
                          const SectionHeader(title: 'Albums'),
                          const SizedBox(height: 12),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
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
                          const SizedBox(height: 24),
                        ],
                        if (lib.artists.isNotEmpty) ...[
                          const SectionHeader(title: 'Artists'),
                          const SizedBox(height: 8),
                          for (final artist in lib.artists)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: AlbumArt(
                                artworkUrl: artist.artworkUrl,
                                size: 44,
                                borderRadius: 22,
                                placeholderIcon: LucideIcons.user,
                              ),
                              title: Text(
                                artist.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: TacetColors.mutedForeground,
                                ),
                              ),
                              onTap: () => context.push(
                                artistDetailPath(artist.name, from: 'Search'),
                              ),
                            ),
                          const SizedBox(height: 20),
                        ],
                      ],
                      // Tier 2: On Qobuz
                      if (qobuzAuthed) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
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
                                  color: TacetColors.mutedForeground,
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
                        else ...[
                          if (qobuzArtists.isNotEmpty) ...[
                            const SectionHeader(title: 'Artists'),
                            const SizedBox(height: 8),
                            for (final artist in qobuzArtists)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: AlbumArt(
                                  artworkUrl: artist.artworkUrl,
                                  size: 44,
                                  borderRadius: 22,
                                  placeholderIcon: LucideIcons.user,
                                ),
                                title: Text(
                                  artist.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: artist.albumsCount != null
                                    ? Text(
                                        '${artist.albumsCount} releases',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: TacetColors.mutedForeground,
                                        ),
                                      )
                                    : null,
                                onTap: () => context.push(
                                  artistDetailPath(
                                    artist.name,
                                    qobuzId: artist.id,
                                    from: 'Search',
                                  ),
                                ),
                              ),
                            const SizedBox(height: 20),
                          ],
                          if (qobuzAlbums.isNotEmpty) ...[
                            const SectionHeader(title: 'Albums'),
                            const SizedBox(height: 12),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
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
                                    albumDetailPath(album.id, from: 'Search'),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 24),
                          ],
                          if (qobuzTracks.isNotEmpty) ...[
                            const SectionHeader(title: 'Songs'),
                            const SizedBox(height: 8),
                            for (final track in qobuzTracks)
                              _SearchTrackRow(
                                track: track,
                                onPlay: () => notifier.playSource(
                                  TracksQueueSource([track.id]),
                                ),
                                onPlayNext: () => notifier.addSource(
                                  TracksQueueSource([track.id]),
                                  position: QueuePosition.next,
                                ),
                                onAddToQueue: () => notifier.addSource(
                                  TracksQueueSource([track.id]),
                                  position: QueuePosition.end,
                                ),
                              ),
                          ],
                        ],
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchTrackRow extends ConsumerWidget {
  const _SearchTrackRow({
    required this.track,
    required this.onPlay,
    required this.onPlayNext,
    required this.onAddToQueue,
  });

  final Track track;
  final VoidCallback onPlay;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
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
            ),
          ),
          if (track.explicit == true) ...[
            const SizedBox(width: 6),
            const ExplicitBadge(),
          ],
        ],
      ),
      subtitle: Text(
        '${track.artist} · ${track.album}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          color: TacetColors.mutedForeground,
        ),
      ),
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
              if (action == 'radio') {
                triggerRadioStation(
                  ref,
                  kind: RadioSeedKind.track,
                  id: track.id,
                  fallbackLabel: track.title,
                );
              }
              if (action == 'next') onPlayNext();
              if (action == 'end') onAddToQueue();
              final albumId = track.albumId;
              if (action == 'album' && albumId != null && albumId.isNotEmpty) {
                context.push(albumDetailPath(albumId, from: 'Search'));
              }
              if (action == 'artist' && track.artist.isNotEmpty) {
                context.push(artistDetailPath(track.artist, from: 'Search'));
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'radio',
                child: Text('Start Track Radio'),
              ),
              const PopupMenuItem(value: 'next', child: Text('Play Next')),
              const PopupMenuItem(value: 'end', child: Text('Append to Queue')),
              if ((track.albumId ?? '').isNotEmpty)
                const PopupMenuItem(value: 'album', child: Text('Go to Album')),
              if (track.artist.isNotEmpty)
                const PopupMenuItem(
                  value: 'artist',
                  child: Text('Go to Artist'),
                ),
            ],
          ),
        ],
      ),
      onTap: onPlay,
    );
  }
}

class _TopResultCard extends ConsumerWidget {
  const _TopResultCard({required this.result});

  final TopSearchResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(tacetSessionProvider.notifier);

    if (result.type == 'artist' && result.artist != null) {
      final artist = result.artist!;
      return _HeroCard(
        artworkUrl: artist.artworkUrl,
        isCircular: true,
        badge: 'ARTIST',
        title: artist.name,
        subtitle:
            '${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'} · ${artist.trackCount} tracks',
        onTap: () =>
            context.push(artistDetailPath(artist.name, from: 'Search')),
      );
    }
    if (result.type == 'track' && result.track != null) {
      final track = result.track!;
      return _HeroCard(
        artworkUrl: track.artworkUrl,
        badge: 'SONG',
        title: track.title,
        subtitle: '${track.artist} · ${track.album}',
        onTap: () => notifier.playSource(TracksQueueSource([track.id])),
        onPlay: () => notifier.playSource(TracksQueueSource([track.id])),
        onQueue: () => notifier.addSource(
          TracksQueueSource([track.id]),
          position: QueuePosition.end,
        ),
      );
    }
    final album = result.album;
    if (album == null) return const SizedBox.shrink();
    return _HeroCard(
      artworkUrl: album.artworkUrl,
      badge: 'ALBUM',
      title: album.title,
      subtitle: album.artist,
      onTap: () => context.push(albumDetailPath(album.id, from: 'Search')),
      onPlay: () => notifier.playSource(AlbumQueueSource(album.id)),
      onQueue: () => notifier.addSource(
        AlbumQueueSource(album.id),
        position: QueuePosition.end,
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.artworkUrl,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onPlay,
    this.onQueue,
    this.isCircular = false,
  });

  final String? artworkUrl;
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final VoidCallback? onQueue;
  final bool isCircular;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(TacetRadius.lg),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          children: [
            AlbumArt(
              artworkUrl: artworkUrl,
              size: 72,
              borderRadius: isCircular ? 36 : TacetRadius.md,
              placeholderIcon: isCircular
                  ? LucideIcons.user
                  : LucideIcons.disc3,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: TacetColors.subtleForeground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: TacetColors.foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            if (onPlay != null)
              IconButton(
                icon: const Icon(LucideIcons.play, size: 18),
                tooltip: 'Play',
                onPressed: onPlay,
              ),
            if (onQueue != null)
              IconButton(
                icon: const Icon(LucideIcons.listPlus, size: 18),
                tooltip: 'Add to Queue',
                onPressed: onQueue,
              ),
          ],
        ),
      ),
    );
  }
}
