import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';

class QueuePanel extends ConsumerWidget {
  const QueuePanel({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          items: s.activeZone?.queue ?? const [],
          currentItemId: s.activeZone?.currentItemId,
        ),
      ),
    );
    final notifier = ref.read(tacetSessionProvider.notifier);
    final items = snap.items;
    final currentItemId = snap.currentItemId;
    final currentIdx = currentItemId == null
        ? -1
        : items.indexWhere((q) => q.itemId == currentItemId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  items.isEmpty ? 'Queue' : 'Queue (${items.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: () => notifier.clearQueue(),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ),
              if (onClose != null)
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: items.isEmpty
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
              : ReorderableListView.builder(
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

                    return Column(
                      key: ValueKey(item.itemId),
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
                        Opacity(
                          opacity: isPlayed ? 0.55 : 1.0,
                          child: Dismissible(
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
                            child: ListTile(
                              dense: true,
                              selected: isCurrent,
                              selectedTileColor: TacetColors.navActive,
                              leading: AlbumArt(
                                artworkUrl: item.track.artworkUrl,
                                size: 40,
                                borderRadius: TacetRadius.sm,
                              ),
                              title: Text(
                                item.track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isCurrent
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isCurrent
                                      ? TacetColors.primary
                                      : TacetColors.foreground,
                                ),
                              ),
                              subtitle: Text(
                                item.track.artist,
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
                                    formatDuration(item.track.durationSec),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: TacetColors.subtleForeground,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: const Icon(
                                      LucideIcons.gripVertical,
                                      size: 15,
                                      color: TacetColors.subtleForeground,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => notifier.jumpItem(item.itemId),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
