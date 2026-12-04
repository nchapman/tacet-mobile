import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/cache/prefetcher.dart';
import '../../core/router/app_router.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/theme/tacet_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';
import 'queue_related_tab.dart';

enum _QueueTab { upNext, similar }

class QueuePanel extends ConsumerStatefulWidget {
  const QueuePanel({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  ConsumerState<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends ConsumerState<QueuePanel> {
  static final _tabBarStyle = TabBarStyler()
      .padding(.horizontal(16))
      .direction(Axis.horizontal);
  static final _tabStyle = TabStyler()
      .mainAxisSize(MainAxisSize.min)
      .mainAxisAlignment(MainAxisAlignment.center)
      .minWidth(48)
      .minHeight(48)
      .padding(.vertical(10))
      .border(
        BorderMix.bottom(
          BorderSideMix(color: const Color(0x00000000), width: 2),
        ),
      )
      .labelFontSize(13)
      .labelFontWeight(FontWeight.w500)
      .labelColor(TacetTokens.mutedForeground())
      .onFocused(.color(TacetTokens.accent()))
      .onSelected(
        TabStyler()
            .border(
              BorderMix.bottom(
                BorderSideMix(color: TacetTokens.primary(), width: 2),
              ),
            )
            .labelColor(TacetTokens.foreground())
            .labelFontWeight(FontWeight.w600),
      );

  _QueueTab _tab = _QueueTab.upNext;
  String? _prefetchedTrackId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final trackId = ref
          .read(tacetSessionProvider)
          .activeZone
          ?.currentTrack
          ?.id;
      if (trackId != null) {
        _prefetchedTrackId = trackId;
        ref.read(prefetcherProvider)?.prefetchQueueRelated(trackId);
      }
    });
  }

  // Mount only the active content: hidden suggestions must not watch providers,
  // and the visible panel gets the entire viewport (including the drag clip).
  Widget _activeView({required Widget child}) => ClipRect(
    child: RemixTabView(key: ValueKey(_tab), tabId: _tab.name, child: child),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(
      tacetSessionProvider.select((s) => s.activeZone?.currentTrack?.id),
      (prev, next) {
        if (next != null && next != _prefetchedTrackId) {
          _prefetchedTrackId = next;
          ref.read(prefetcherProvider)?.prefetchQueueRelated(next);
        }
      },
    );
    final snap = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          items: s.activeZone?.queue ?? const <QueueItem>[],
          currentItemId: s.activeZone?.currentItemId,
          currentTrackId: s.activeZone?.currentTrack?.id,
        ),
      ),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
    final items = snap.items;
    final currentItemId = snap.currentItemId;
    final currentTrackId = snap.currentTrackId;
    final currentIdx = currentItemId == null
        ? -1
        : items.indexWhere((q) => q.itemId == currentItemId);

    final mobileDrag = switch (defaultTargetPlatform) {
      TargetPlatform.iOS ||
      TargetPlatform.android ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };

    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Row(
            children: [
              const Icon(
                LucideIcons.listOrdered,
                size: 16,
                color: TacetColors.mutedForeground,
              ),
              const SizedBox(width: 8),
              const Text(
                'Queue',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(width: 8),
                TacetBadge.mono(label: '${items.length}'),
              ],
              const Spacer(),
              if (_tab == _QueueTab.upNext && items.isNotEmpty)
                TacetButton.ghost(
                  label: 'Clear',
                  compact: true,
                  onPressed: notifier.clearQueue,
                ),
              if (widget.onClose != null)
                TacetIconButton.ghost(
                  icon: LucideIcons.x,
                  semanticLabel: 'Close queue',
                  onPressed: widget.onClose,
                ),
            ],
          ),
        ),
        RemixTabBar(
          style: _tabBarStyle,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RemixTab(
                tabId: _QueueTab.upNext.name,
                label: 'Up Next',
                style: _tabStyle,
              ),
              const SizedBox(width: 18),
              RemixTab(
                tabId: _QueueTab.similar.name,
                label: 'Suggested',
                style: _tabStyle,
              ),
            ],
          ),
        ),
        const TacetDivider(),
        Expanded(
          child: _activeView(
            child: _tab == _QueueTab.similar
                ? QueueRelatedTab(currentTrackId: currentTrackId)
                : items.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Queue is empty',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: TacetColors.foreground,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Play an album or add tracks to build a queue.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableList(
                    itemCount: items.length,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    onReorderItem: (oldIndex, newIndex) {
                      if (newIndex == oldIndex) return;
                      notifier.moveItem(items[oldIndex].itemId, newIndex);
                    },
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isCurrent = item.itemId == currentItemId;
                      final isPlayed = currentIdx > 0 && index < currentIdx;
                      final sectionHeader = index == 0 && isPlayed
                          ? 'PLAYED EARLIER'
                          : isCurrent
                          ? 'NOW PLAYING'
                          : (currentIdx >= 0 && index == currentIdx + 1)
                          ? 'NEXT UP'
                          : null;

                      final row = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sectionHeader != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                              child: Text(
                                sectionHeader,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.0,
                                  color: TacetColors.subtleForeground,
                                ),
                              ),
                            ),
                          Dismissible(
                            key: ValueKey('dismiss-${item.itemId}'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              color: TacetColors.destructive.withValues(
                                alpha: 0.25,
                              ),
                              child: const Icon(
                                LucideIcons.trash2,
                                size: 18,
                                color: TacetColors.destructive,
                              ),
                            ),
                            onDismissed: (_) =>
                                notifier.removeItem(item.itemId),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              child: TacetListRow(
                                selected: isCurrent,
                                horizontalPadding: 10,
                                verticalPadding: 8,
                                leading: isPlayed
                                    ? Opacity(
                                        opacity: 0.55,
                                        child: AlbumArt(
                                          artworkUrl: item.track.artworkUrl,
                                          size: 40,
                                          borderRadius: TacetRadius.sm,
                                        ),
                                      )
                                    : AlbumArt(
                                        artworkUrl: item.track.artworkUrl,
                                        size: 40,
                                        borderRadius: TacetRadius.sm,
                                      ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      formatDuration(item.track.durationSec),
                                      style: TextStyle(
                                        fontFamily: TacetTheme.monoFontFamily,
                                        fontSize: 11.5,
                                        color: isPlayed
                                            ? TacetColors.subtleForeground
                                                  .withValues(alpha: 0.55)
                                            : TacetColors.subtleForeground,
                                      ),
                                    ),
                                    if (!mobileDrag) ...[
                                      const SizedBox(width: 2),
                                      ReorderableDragStartListener(
                                        index: index,
                                        child: ColoredBox(
                                          color: const Color(0x00000000),
                                          child: SizedBox(
                                            width: 36,
                                            height: 40,
                                            child: Center(
                                              child: Icon(
                                                LucideIcons.gripVertical,
                                                size: 15,
                                                color: isPlayed
                                                    ? TacetColors
                                                          .subtleForeground
                                                          .withValues(
                                                            alpha: 0.55,
                                                          )
                                                    : TacetColors
                                                          .subtleForeground,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                onTap: () => notifier.jumpItem(item.itemId),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            item.track.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: isCurrent
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                              color: isCurrent
                                                  ? TacetColors.emerald
                                                  : isPlayed
                                                  ? TacetColors.foreground
                                                        .withValues(alpha: 0.55)
                                                  : TacetColors.foreground,
                                            ),
                                          ),
                                        ),
                                        if (item.track.explicit == true) ...[
                                          const SizedBox(width: 5),
                                          const ExplicitBadge(),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    TacetLink(
                                      label: item.track.artist,
                                      onPressed: item.track.artist.isEmpty
                                          ? null
                                          : () {
                                              widget.onClose?.call();
                                              context.push(
                                                artistDetailPath(
                                                  item.track.artist,
                                                ),
                                              );
                                            },
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isPlayed
                                            ? TacetColors.mutedForeground
                                                  .withValues(alpha: 0.55)
                                            : TacetColors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                      return mobileDrag
                          ? ReorderableDelayedDragStartListener(
                              key: ValueKey(item.itemId),
                              index: index,
                              child: row,
                            )
                          : KeyedSubtree(
                              key: ValueKey(item.itemId),
                              child: row,
                            );
                    },
                  ),
          ),
        ),
      ],
    );
    return RemixTabs(
      selectedTabId: _tab.name,
      onChanged: (id) => setState(() => _tab = _QueueTab.values.byName(id)),
      child: panel,
    );
  }
}
