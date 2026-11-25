import 'dart:async';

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
import '../../shared/widgets/section_header.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  LibrarySearchResult? _libraryResult;
  QobuzSearchResult? _qobuzResult;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _query = '';
        _libraryResult = null;
        _qobuzResult = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    setState(() {
      _query = query;
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        client.searchLibrary(query, limit: 12),
        client
            .qobuzSearch(query, limit: 10)
            .then<QobuzSearchResult?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted || _query != query) return;
      setState(() {
        _libraryResult = results[0] as LibrarySearchResult;
        _qobuzResult = results[1] as QobuzSearchResult?;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || _query != query) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final notifier = ref.read(tacetSessionProvider.notifier);

    final lib = _libraryResult;
    final qobuz = _qobuzResult;
    final hasAnyResults =
        lib != null &&
        (lib.topResult != null ||
            lib.artists.isNotEmpty ||
            lib.albums.isNotEmpty ||
            lib.tracks.isNotEmpty ||
            (qobuz?.albums.isNotEmpty ?? false) ||
            (qobuz?.artists.isNotEmpty ?? false));

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Search',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: TacetColors.foreground,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _controller,
                  onChanged: _onChanged,
                  decoration: InputDecoration(
                    hintText: 'Search library & Qobuz…',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16),
                            onPressed: () {
                              _controller.clear();
                              _onChanged('');
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  )
                : lib == null
                ? const Center(
                    child: Text(
                      'Type to search your library and Qobuz',
                      style: TextStyle(color: TacetColors.mutedForeground),
                    ),
                  )
                : !hasAnyResults
                ? const Center(
                    child: Text(
                      'No results found',
                      style: TextStyle(color: TacetColors.mutedForeground),
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                    children: [
                      if (lib.topResult != null) ...[
                        const SectionHeader(title: 'Top Result'),
                        const SizedBox(height: 10),
                        _TopResultCard(result: lib.topResult!),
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
                              '${artist.albumCount} albums · ${artist.trackCount} tracks',
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            onTap: () => context.push(
                              '/artists/${Uri.encodeComponent(artist.name)}',
                            ),
                          ),
                        const SizedBox(height: 20),
                      ],
                      if (lib.albums.isNotEmpty) ...[
                        const SectionHeader(title: 'Albums'),
                        const SizedBox(height: 8),
                        for (final album in lib.albums)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: AlbumArt(
                              artworkUrl: album.artworkUrl,
                              size: 46,
                              borderRadius: TacetRadius.sm,
                            ),
                            title: Text(
                              album.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              album.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            onTap: () => context.push(
                              '/albums/${Uri.encodeComponent(album.id)}',
                            ),
                          ),
                        const SizedBox(height: 20),
                      ],
                      if (lib.tracks.isNotEmpty) ...[
                        const SectionHeader(title: 'Tracks'),
                        const SizedBox(height: 8),
                        for (final track in lib.tracks)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: AlbumArt(
                              artworkUrl: track.artworkUrl,
                              size: 42,
                              borderRadius: TacetRadius.sm,
                            ),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${track.artist} · ${track.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatDuration(track.durationSec),
                                  style: const TextStyle(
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
                                    notifier.addSource(
                                      TracksQueueSource([track.id]),
                                      position: action == 'next'
                                          ? QueuePosition.next
                                          : QueuePosition.end,
                                    );
                                  },
                                  itemBuilder: (_) => const [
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
                              TracksQueueSource([track.id]),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                      if (qobuz != null && qobuz.albums.isNotEmpty) ...[
                        const SectionHeader(
                          title: 'On Qobuz',
                          subtitle: 'Streaming catalog',
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 214,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: qobuz.albums.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final album = qobuz.albums[index];
                              return SizedBox(
                                width: 154,
                                child: AlbumCard(
                                  album: album,
                                  onTap: () => context.push(
                                    '/albums/${Uri.encodeComponent(album.id)}',
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _TopResultCard extends ConsumerWidget {
  const _TopResultCard({required this.result});

  final TopSearchResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (result.type == 'artist' && result.artist != null) {
      final artist = result.artist!;
      return _HeroCard(
        artworkUrl: artist.artworkUrl,
        isCircular: true,
        badge: 'ARTIST',
        title: artist.name,
        subtitle: '${artist.albumCount} albums · ${artist.trackCount} tracks',
        onTap: () =>
            context.push('/artists/${Uri.encodeComponent(artist.name)}'),
      );
    }
    if (result.type == 'track' && result.track != null) {
      final track = result.track!;
      return _HeroCard(
        artworkUrl: track.artworkUrl,
        badge: 'TRACK',
        title: track.title,
        subtitle: '${track.artist} · ${track.album}',
        onTap: () => ref
            .read(tacetSessionProvider.notifier)
            .playSource(TracksQueueSource([track.id])),
      );
    }
    final album = result.album;
    if (album == null) return const SizedBox.shrink();
    return _HeroCard(
      artworkUrl: album.artworkUrl,
      badge: 'ALBUM',
      title: album.title,
      subtitle: album.artist,
      onTap: () => context.push('/albums/${Uri.encodeComponent(album.id)}'),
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
    this.isCircular = false,
  });

  final String? artworkUrl;
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isCircular;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TacetRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0x99111114),
          borderRadius: BorderRadius.circular(TacetRadius.lg),
          border: Border.all(color: TacetColors.border),
        ),
        child: Row(
          children: [
            AlbumArt(
              artworkUrl: artworkUrl,
              size: 68,
              borderRadius: isCircular ? 34 : TacetRadius.md,
              placeholderIcon: isCircular
                  ? LucideIcons.user
                  : LucideIcons.disc3,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: TacetColors.subtleForeground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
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
          ],
        ),
      ),
    );
  }
}
