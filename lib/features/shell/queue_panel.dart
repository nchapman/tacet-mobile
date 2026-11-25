import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';

class QueuePanel extends ConsumerWidget {
  const QueuePanel({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tacetSessionProvider);
    final zone = session.activeZone;
    final items = zone?.queue ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Queue',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      ref.read(tacetSessionProvider.notifier).clearQueue(),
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
                    child: Text(
                      'Queue is empty',
                      style: TextStyle(color: TacetColors.mutedForeground),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isCurrent = item.itemId == zone?.currentItemId;
                    return ListTile(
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
                      trailing: Text(
                        formatDuration(item.track.durationSec),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: TacetColors.subtleForeground,
                        ),
                      ),
                      onTap: () => ref
                          .read(tacetSessionProvider.notifier)
                          .jumpItem(item.itemId),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
