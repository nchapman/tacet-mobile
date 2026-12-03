import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/models.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../shared/ui/ui.dart';

/// Release date, label, copyright, Credits trigger, and Digital Booklet footer
/// rendered below the tracklist on [AlbumDetailScreen].
class AlbumFooterMetadata extends StatelessWidget {
  const AlbumFooterMetadata({super.key, required this.album});

  final Album album;

  static bool hasContent(Album album) {
    return (album.releaseDate != null && album.releaseDate!.isNotEmpty) ||
        (album.copyright != null && album.copyright!.isNotEmpty) ||
        (album.bookletUrl != null && album.bookletUrl!.isNotEmpty) ||
        (album.credits != null && album.credits!.isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Divider(height: 1),
        const SizedBox(height: 14),
        // Web: `[releaseDate, label].filter(Boolean).join(" · ")` — the label
        // shows even when the release date is unknown (it is the only place
        // the label appears on phones, see `11ad22a`).
        if ((album.releaseDate != null && album.releaseDate!.isNotEmpty) ||
            (album.label != null && album.label!.isNotEmpty))
          Text(
            [
              if (album.releaseDate != null && album.releaseDate!.isNotEmpty)
                album.releaseDate!,
              if (album.label != null && album.label!.isNotEmpty) album.label!,
            ].join(' · '),
            style: const TextStyle(
              fontSize: 12,
              color: TacetColors.mutedForeground,
            ),
          ),
        if (album.copyright != null && album.copyright!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            album.copyright!,
            style: const TextStyle(
              fontSize: 11.5,
              color: TacetColors.subtleForeground,
            ),
          ),
        ],
        if ((album.credits != null && album.credits!.isNotEmpty) ||
            (album.bookletUrl != null && album.bookletUrl!.isNotEmpty)) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (album.credits != null && album.credits!.isNotEmpty)
                TacetButton.secondary(
                  label: 'Credits',
                  leadingIcon: LucideIcons.users,
                  pill: true,
                  onPressed: () => showAlbumCreditsSheet(context, album),
                ),
              if (album.bookletUrl != null && album.bookletUrl!.isNotEmpty)
                TacetButton.secondary(
                  label: 'Digital Booklet',
                  leadingIcon: LucideIcons.fileText,
                  pill: true,
                  onPressed: () {
                    final uri = Uri.tryParse(album.bookletUrl!);
                    if (uri != null) {
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

void showAlbumCreditsSheet(BuildContext context, Album album) {
  final credits = album.credits ?? const <AlbumCredit>[];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TacetColors.popover,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.88,
        builder: (ctx, scrollController) {
          return SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Credits',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${album.title} · ${album.artist}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TacetIconButton.ghost(
                        icon: LucideIcons.x,
                        semanticLabel: 'Close credits',
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    itemCount: credits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) {
                      final credit = credits[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              credit.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: TacetColors.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              credit.roles.join(', '),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
