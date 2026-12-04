import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/router/app_router.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_card.dart';
import '../shell/shell_page_header.dart';

const _kHomeRowLimit = 6;

class _HomeData {
  const _HomeData({
    required this.heavyRotation,
    required this.recentAlbums,
    this.discover,
  });

  final List<Album> heavyRotation;
  final List<Album> recentAlbums;
  final DiscoverFeed? discover;

  _HomeData copyWith({
    List<Album>? heavyRotation,
    List<Album>? recentAlbums,
    DiscoverFeed? discover,
  }) {
    return _HomeData(
      heavyRotation: heavyRotation ?? this.heavyRotation,
      recentAlbums: recentAlbums ?? this.recentAlbums,
      discover: discover ?? this.discover,
    );
  }
}

final _homeDataProvider = StreamProvider.autoDispose.family<_HomeData, String>((
  ref,
  genreKey,
) {
  final client = ref.watch(tacetClientProvider);
  ref.watch(tacetSessionProvider.select((s) => s.libraryRevision));
  if (client == null) {
    return Stream.value(const _HomeData(heavyRotation: [], recentAlbums: []));
  }
  final genreIds = genreKey.isEmpty
      ? null
      : genreKey.split(',').map(int.tryParse).whereType<int>().toList();

  final controller = StreamController<_HomeData>();
  ref.onDispose(controller.close);

  var initialEmitted = false;
  var current = const _HomeData(heavyRotation: [], recentAlbums: []);
  List<Album>? pendingHeavy;
  List<Album>? pendingRecent;
  DiscoverFeed? pendingDiscover;

  void emitLive(_HomeData next) {
    current = next;
    if (initialEmitted && !controller.isClosed) {
      controller.add(current);
    }
  }

  Future.wait([
    client
        .getHeavyRotation(
          days: 90,
          limit: _kHomeRowLimit + 1,
          onRevalidated: (fresh) {
            if (!initialEmitted) {
              pendingHeavy = fresh;
            } else {
              emitLive(current.copyWith(heavyRotation: fresh));
            }
          },
        )
        .catchError((_) => const <Album>[]),
    client
        .listLibraryAlbums(
          sort: 'added',
          limit: _kHomeRowLimit,
          onRevalidated: (fresh) {
            if (!initialEmitted) {
              pendingRecent = fresh.items;
            } else {
              emitLive(current.copyWith(recentAlbums: fresh.items));
            }
          },
        )
        .then((p) => p.items)
        .catchError((_) => const <Album>[]),
    client
        .getDiscover(
          genreIds: genreIds,
          onRevalidated: (fresh) {
            if (!initialEmitted) {
              pendingDiscover = fresh;
            } else {
              emitLive(current.copyWith(discover: fresh));
            }
          },
        )
        .then<DiscoverFeed?>((v) => v)
        .catchError((_) => null),
  ]).then(
    (results) {
      if (controller.isClosed) return;
      current = _HomeData(
        heavyRotation: pendingHeavy ?? results[0] as List<Album>,
        recentAlbums: pendingRecent ?? results[1] as List<Album>,
        discover: pendingDiscover ?? results[2] as DiscoverFeed?,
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

(IconData, Color) _shelfIconFor(String slug) {
  return switch (slug) {
    'new-releases' => (LucideIcons.sparkles, TacetColors.sky),
    'most-streamed' => (LucideIcons.trendingUp, const Color(0xFFFB7185)),
    'album-of-the-week' => (LucideIcons.crown, const Color(0xFFDFC07B)),
    'qobuzissims' => (LucideIcons.gem, const Color(0xFFDFC07B)),
    'press-awards' => (LucideIcons.trophy, TacetColors.amber),
    'ideal-discography' => (LucideIcons.libraryBig, const Color(0xFFA78BFA)),
    _ => (LucideIcons.compass, TacetColors.mutedForeground),
  };
}

bool _isWithinRecentWindow(String? iso) {
  if (iso == null || iso.isEmpty) return false;
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return false;
  return DateTime.now().toUtc().difference(parsed.toUtc()).inDays <= 7;
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discoverGenreIds = ref.watch(discoverGenreIdsProvider);
    final genreKey = discoverGenreIds.join(',');
    ref.listen<AsyncValue<_HomeData>>(_homeDataProvider(genreKey), (_, next) {
      final data = next.asData?.value;
      if (data == null) return;
      final prefetcher = ref.read(prefetcherProvider);
      if (prefetcher == null) return;
      final localAlbums = <Album>[
        ...data.heavyRotation.take(_kHomeRowLimit),
        ...data.recentAlbums.take(_kHomeRowLimit),
      ];
      prefetcher.prefetchVisibleInLibraryAlbums(
        localAlbums,
        maxItems: _kHomeRowLimit * 2,
      );
    });
    final asyncData = ref.watch(_homeDataProvider(genreKey));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);
    final contentWidth = isTablet
        ? width - TacetBreakpoints.sidebarWidth
        : width;
    final gridCols = TacetBreakpoints.albumGridColumns(contentWidth);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const ShellPageHeader(title: 'Home', showDivider: false),
          Expanded(
            child: TacetRefresh(
              onRefresh: () async {
                final client = ref.read(tacetClientProvider);
                if (client != null) {
                  await Future.wait([
                    client
                        .getHeavyRotation(
                          days: 90,
                          limit: _kHomeRowLimit + 1,
                          forceRefresh: true,
                        )
                        .catchError((_) => const <Album>[]),
                    client
                        .listLibraryAlbums(
                          sort: 'added',
                          limit: _kHomeRowLimit,
                          forceRefresh: true,
                        )
                        .catchError(
                          (_) => const PagedResponse<Album>(
                            items: [],
                            total: 0,
                            limit: _kHomeRowLimit,
                            offset: 0,
                          ),
                        ),
                    client
                        .getDiscover(
                          genreIds: discoverGenreIds.isEmpty
                              ? null
                              : discoverGenreIds,
                          forceRefresh: true,
                        )
                        .then<DiscoverFeed?>((v) => v)
                        .catchError((_) => null),
                  ]);
                }
                ref.invalidate(_homeDataProvider(genreKey));
              },
              child: asyncData.when(
                loading: () => const HomeScreenSkeleton(),
                error: (err, _) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height * 0.6,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '$err',
                            style: const TextStyle(
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                data: (data) {
                  final hasMoreHeavy =
                      data.heavyRotation.length > _kHomeRowLimit;
                  final heavyItems = data.heavyRotation
                      .take(_kHomeRowLimit)
                      .toList(growable: false);
                  final showRecentlyAdded =
                      data.recentAlbums.isNotEmpty &&
                      _isWithinRecentWindow(data.recentAlbums.first.addedAt);
                  final shelves =
                      data.discover?.shelves
                          .where((s) => s.items.isNotEmpty)
                          .toList(growable: false) ??
                      const <DiscoverShelf>[];

                  final isEmptyLibrary =
                      heavyItems.isEmpty &&
                      !showRecentlyAdded &&
                      shelves.isEmpty &&
                      data.discover?.connected != true;

                  if (isEmptyLibrary) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        32,
                        MediaQuery.sizeOf(context).height * 0.16,
                        32,
                        isTablet ? 40 : 100,
                      ),
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: TacetColors.primary.withValues(
                                  alpha: 0.04,
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: TacetColors.border),
                              ),
                              child: const Icon(
                                LucideIcons.disc3,
                                size: 24,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Your library is empty',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: TacetColors.foreground,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Point --music-dir at your music folder or connect Qobuz in Settings to start listening.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.45,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            const SizedBox(height: 20),
                            TacetButton.primary(
                              label: 'Open Settings',
                              onPressed: () => context.go('/settings'),
                            ),
                          ],
                        ),
                      ],
                    );
                  }

                  return CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      const SliverToBoxAdapter(child: SizedBox(height: 6)),
                      if (heavyItems.isNotEmpty) ...[
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: SliverToBoxAdapter(
                            child: _HomeSectionRow(
                              icon: LucideIcons.flame,
                              iconColor: TacetColors.amber,
                              title: 'Heavy Rotation',
                              actionLabel: 'More',
                              onAction: hasMoreHeavy
                                  ? () => context.push('/heavy-rotation')
                                  : null,
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: _AlbumSliverGrid(
                            albums: heavyItems,
                            crossAxisCount: gridCols,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 28)),
                      ],
                      if (showRecentlyAdded) ...[
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: SliverToBoxAdapter(
                            child: _HomeSectionRow(
                              icon: LucideIcons.calendarPlus,
                              iconColor: TacetColors.emerald,
                              title: 'Recently Added',
                              actionLabel: 'See all',
                              onAction: () => context.go('/albums'),
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: _AlbumSliverGrid(
                            albums: data.recentAlbums
                                .take(_kHomeRowLimit)
                                .toList(growable: false),
                            crossAxisCount: gridCols,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 28)),
                      ],
                      for (final shelf in shelves) ...[
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: SliverToBoxAdapter(
                            child: Builder(
                              builder: (_) {
                                final (shelfIcon, shelfColor) = _shelfIconFor(
                                  shelf.slug,
                                );
                                final canSeeAll =
                                    shelf.hasMore ||
                                    shelf.items.length > _kHomeRowLimit;
                                return _HomeSectionRow(
                                  icon: shelfIcon,
                                  iconColor: shelfColor,
                                  title: shelf.title,
                                  subtitle: shelf.subtitle,
                                  actionLabel: 'See all',
                                  onAction: canSeeAll
                                      ? () => context.push(
                                          '/discover/${Uri.encodeComponent(shelf.slug)}',
                                        )
                                      : null,
                                );
                              },
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: hPad),
                          sliver: _AlbumSliverGrid(
                            albums: shelf.items
                                .take(_kHomeRowLimit)
                                .toList(growable: false),
                            crossAxisCount: gridCols,
                            showInLibraryBadge: true,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 28)),
                      ],
                      SliverToBoxAdapter(
                        child: SizedBox(height: isTablet ? 40 : 104),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeSectionRow extends StatelessWidget {
  const _HomeSectionRow({
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: iconColor ?? TacetColors.foreground),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: TacetColors.foreground,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (onAction != null && actionLabel != null)
          TacetPressable(
            onTap: onAction,
            borderRadius: BorderRadius.circular(TacetRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    LucideIcons.arrowRight,
                    size: 14,
                    color: TacetColors.mutedForeground,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AlbumSliverGrid extends StatelessWidget {
  const _AlbumSliverGrid({
    required this.albums,
    required this.crossAxisCount,
    this.showInLibraryBadge = false,
  });

  final List<Album> albums;
  final int crossAxisCount;
  final bool showInLibraryBadge;

  @override
  Widget build(BuildContext context) {
    return SliverGrid.builder(
      itemCount: albums.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 18,
        crossAxisSpacing: 14,
        childAspectRatio: 0.74,
      ),
      itemBuilder: (context, index) {
        final album = albums[index];
        return AlbumCard(
          album: album,
          showInLibraryBadge: showInLibraryBadge,
          onTap: () => context.push(albumDetailPath(album.id, from: 'Home')),
        );
      },
    );
  }
}
