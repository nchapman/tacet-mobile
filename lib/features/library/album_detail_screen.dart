import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/album_art.dart';

final _albumDetailProvider = FutureProvider.family<Album?, String>((
  ref,
  albumId,
) async {
  final client = ref.watch(tacetClientProvider);
  if (client == null) return null;
  return client.getLibraryAlbum(albumId);
});

class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumId});

  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncAlbum = ref.watch(_albumDetailProvider(albumId));
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isWideHeader = width >= 680;
    final notifier = ref.read(tacetSessionProvider.notifier);

    return Scaffold(
      backgroundColor: TacetColors.background,
      appBar: AppBar(title: const Text('Album')),
      body: asyncAlbum.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Could not load album: $err',
            style: const TextStyle(color: TacetColors.mutedForeground),
          ),
        ),
        data: (album) {
          if (album == null) {
            return const Center(
              child: Text(
                'Album not found',
                style: TextStyle(color: TacetColors.mutedForeground),
              ),
            );
          }

          final tracks = album.tracks ?? const <Track>[];
          final qualityBadge = formatAudioQualityBadge(
            format: album.primaryFormat,
            bitDepth: album.maxBitDepth,
            sampleRate: album.maxSampleRate,
          );

          final metadataColumn = Column(
            crossAxisAlignment: isWideHeader
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Text(
                album.title,
                textAlign: isWideHeader ? TextAlign.left : TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: TacetColors.foreground,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                album.artist,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: TacetColors.mutedForeground,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: isWideHeader
                    ? WrapAlignment.start
                    : WrapAlignment.center,
                children: [
                  if (album.year != null) _MetaPill('${album.year}'),
                  _MetaPill('${album.trackCount} tracks'),
                  if (qualityBadge != null) _MetaPill(qualityBadge),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () =>
                        notifier.playSource(AlbumQueueSource(album.id)),
                    icon: const Icon(LucideIcons.play, size: 16),
                    label: const Text('Play'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => notifier.addSource(
                      AlbumQueueSource(album.id),
                      position: QueuePosition.end,
                    ),
                    icon: const Icon(LucideIcons.listPlus, size: 16),
                    label: const Text('Add to Queue'),
                  ),
                ],
              ),
            ],
          );

          return ListView(
            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 40),
            children: [
              if (isWideHeader)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AlbumArt(
                      artworkUrl: album.artworkUrl,
                      size: 210,
                      borderRadius: TacetRadius.xl,
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: metadataColumn),
                  ],
                )
              else
                Column(
                  children: [
                    AlbumArt(
                      artworkUrl: album.artworkUrl,
                      size: 220,
                      borderRadius: TacetRadius.xl,
                    ),
                    const SizedBox(height: 20),
                    metadataColumn,
                  ],
                ),
              const SizedBox(height: 28),
              const Divider(height: 1),
              for (var i = 0; i < tracks.length; i++)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  leading: SizedBox(
                    width: 28,
                    child: Text(
                      '${tracks[i].trackNumber ?? (i + 1)}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 13,
                        color: TacetColors.subtleForeground,
                      ),
                    ),
                  ),
                  title: Text(
                    tracks[i].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: TacetColors.foreground,
                    ),
                  ),
                  subtitle: tracks[i].artist != album.artist
                      ? Text(
                          tracks[i].artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: TacetColors.mutedForeground,
                          ),
                        )
                      : null,
                  trailing: Text(
                    formatDuration(tracks[i].durationSec),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: TacetColors.subtleForeground,
                    ),
                  ),
                  onTap: () => notifier.playSource(
                    AlbumQueueSource(album.id),
                    startIndex: i,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: TacetColors.muted,
        borderRadius: BorderRadius.circular(TacetRadius.sm),
        border: Border.all(color: TacetColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          color: TacetColors.mutedForeground,
        ),
      ),
    );
  }
}
