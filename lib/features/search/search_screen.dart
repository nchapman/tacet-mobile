import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';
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
  LibrarySearchResult? _result;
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
        _result = null;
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
      final result = await client.searchLibrary(query, limit: 12);
      if (!mounted || _query != query) return;
      setState(() {
        _result = result;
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
                    hintText: 'Search albums, artists, tracks…',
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
                : _result == null
                ? const Center(
                    child: Text(
                      'Type to search your library',
                      style: TextStyle(color: TacetColors.mutedForeground),
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                    children: [
                      if (_result!.albums.isNotEmpty) ...[
                        const SectionHeader(title: 'Albums'),
                        const SizedBox(height: 8),
                        for (final album in _result!.albums)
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
                      if (_result!.tracks.isNotEmpty) ...[
                        const SectionHeader(title: 'Tracks'),
                        const SizedBox(height: 8),
                        for (final track in _result!.tracks)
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
                            trailing: Text(
                              formatDuration(track.durationSec),
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.subtleForeground,
                              ),
                            ),
                            onTap: () => ref
                                .read(tacetSessionProvider.notifier)
                                .playSource(TracksQueueSource([track.id])),
                          ),
                      ],
                      if (_result!.albums.isEmpty &&
                          _result!.tracks.isEmpty &&
                          _result!.artists.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: Text(
                              'No results found',
                              style: TextStyle(
                                color: TacetColors.mutedForeground,
                              ),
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
