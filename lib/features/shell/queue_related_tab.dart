import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/state/debug_mode.dart';
import '../../core/state/default_similar_mode.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/album_art.dart';

typedef _QueueRelatedQuery = ({String trackId, SimilarMode mode});
typedef _QueueRelated = ({
  List<Track> tracks,
  List<SimilarMode> availableModes,
});

/// Web's `QueueRelatedTab`: unified similar tracks under the selected mode
/// (`RELATED_LIMIT = 20`), falling back to a Radio *preview* (`limit: 25`)
/// only in the blended modes (personalized / smart) when that comes back
/// empty — e.g. a cold track with no signals.
final _queueRelatedProvider = FutureProvider.autoDispose
    .family<_QueueRelated, _QueueRelatedQuery>((ref, query) async {
      final client = ref.watch(tacetClientProvider);
      final trackId = query.trackId;
      if (client == null || trackId.isEmpty) {
        return (tracks: const <Track>[], availableModes: const <SimilarMode>[]);
      }

      var availableModes = const <SimilarMode>[];
      List<Track> keep(Iterable<Track> tracks) => tracks
          .where((t) => t.id.isNotEmpty && t.id != trackId)
          .take(20)
          .toList(growable: false);

      final isBlendedMode =
          query.mode == SimilarMode.personalized ||
          query.mode == SimilarMode.smart;
      Object? firstError;
      try {
        final res = await client.getUnifiedSimilarTracks(
          trackId,
          mode: query.mode,
          limit: 20,
        );
        final similar = keep(res.items.map((i) => i.track));
        // Web's needsFallback: only a blended mode that fetched nothing
        // (or failed) consults the Radio preview.
        if (similar.isNotEmpty || !isBlendedMode) {
          return (tracks: similar, availableModes: res.availableModes);
        }
        if (res.availableModes.isNotEmpty) {
          // Keep the server's modes for the selector even on the fallback.
          availableModes = res.availableModes;
        }
      } catch (err) {
        // Qobuz mode surfaces the similar failure itself.
        if (!isBlendedMode) rethrow;
        firstError = err;
      }
      try {
        final radio = await client.previewRadio(
          kind: RadioSeedKind.track,
          id: trackId,
          limit: 25,
        );
        return (tracks: keep(radio.tracks), availableModes: availableModes);
      } catch (_) {
        // Web keeps the (empty) list when the preview also fails; surface
        // the original similar error if there was one.
        if (firstError != null) throw firstError;
        return (tracks: const <Track>[], availableModes: availableModes);
      }
    });

/// "Suggested" tab inside [QueuePanel], mirroring
/// `web/src/components/player/QueueRelatedTab.tsx`.
class QueueRelatedTab extends ConsumerStatefulWidget {
  const QueueRelatedTab({super.key, required this.currentTrackId});

  final String? currentTrackId;

  @override
  ConsumerState<QueueRelatedTab> createState() => _QueueRelatedTabState();
}

class _QueueRelatedTabState extends ConsumerState<QueueRelatedTab> {
  /// Developer-mode override scoped to the track it was made on (web's
  /// `userSelection { seedKey, mode }`): the queue tab outlives tracks, so a
  /// mode picked for one track must not stick to the next.
  ({String trackId, SimilarMode mode})? _similarModeOverride;

  /// Server clamp remembered against the track and the default it was
  /// derived from (web's `clampedSelection`), so the selection survives
  /// rebuilds without oscillating between the requested and advertised mode.
  ({String trackId, SimilarMode base, SimilarMode mode})? _similarModeClamp;
  final Set<String> _recentlyAdded = <String>{};
  final Map<String, Timer> _timers = <String, Timer>{};

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }

  Future<void> _queueTrack(
    Track track, {
    QueuePosition position = QueuePosition.end,
  }) async {
    try {
      await ref
          .read(tacetSessionProvider.notifier)
          .addSource(TracksQueueSource([track.id]), position: position);
      if (!mounted) return;
      setState(() => _recentlyAdded.add(track.id));
      _timers.remove(track.id)?.cancel();
      _timers[track.id] = Timer(const Duration(milliseconds: 1400), () {
        _timers.remove(track.id);
        if (mounted) {
          setState(() => _recentlyAdded.remove(track.id));
        }
      });
    } catch (err) {
      if (!mounted) return;
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not add track to queue',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    }
  }

  Future<void> _playTrack(Track track) async {
    try {
      await ref
          .read(tacetSessionProvider.notifier)
          .playSource(TracksQueueSource([track.id]));
    } catch (err) {
      if (!mounted) return;
      ref
          .read(tacetToastProvider.notifier)
          .show(
            'Could not play track',
            detail: err.toString(),
            tone: TacetToastTone.error,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trackId = widget.currentTrackId;
    if (trackId == null || trackId.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Nothing playing',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: TacetColors.foreground,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Start playing a track to discover similar music.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Web's useSimilarQuery: the selection is the user override (Developer
    // Mode only), else a remembered clamp, else the default mode; the request
    // runs under the selection and the server-reported modes clamp what is
    // shown/used.
    final debugMode = ref.watch(debugModeProvider);
    final defaultMode = ref.watch(defaultSimilarModeProvider);
    final hasOverride = debugMode && _similarModeOverride?.trackId == trackId;
    final selectedMode = hasOverride
        ? _similarModeOverride!.mode
        : _similarModeClamp?.trackId == trackId &&
              _similarModeClamp?.base == defaultMode
        ? _similarModeClamp!.mode
        : defaultMode;
    final asyncRelated = ref.watch(
      _queueRelatedProvider((trackId: trackId, mode: selectedMode)),
    );
    final availableModes =
        asyncRelated.value?.availableModes ?? const <SimilarMode>[];
    final similarMode = clampSimilarMode(selectedMode, availableModes);
    if (similarMode != selectedMode) {
      // Web's useEffect: rewrite an override to the clamped mode, or remember
      // the clamp for this default.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          if (hasOverride) {
            _similarModeOverride = (trackId: trackId, mode: similarMode);
          } else {
            _similarModeClamp = (
              trackId: trackId,
              base: defaultMode,
              mode: similarMode,
            );
          }
        });
      });
    }
    // Web: `showModeSelect = debugMode && availableModes.length > 1` (the
    // selector itself hides for a single advertised mode).
    final showModeSelect = debugMode && availableModes.length > 1;
    final Widget body = asyncRelated.when(
      loading: () => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(height: 12),
            Text(
              'Finding suggested tracks…',
              style: TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not load suggested tracks: $err',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: TacetColors.mutedForeground,
            ),
          ),
        ),
      ),
      data: (related) {
        final tracks = related.tracks;
        if (tracks.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.radio,
                    size: 32,
                    color: Color(0x33FFFFFF),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No suggested tracks found',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: TacetColors.foreground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    similarMode == SimilarMode.smart
                        ? 'Connect Qobuz in Settings to discover similar tracks.'
                        : 'No similar tracks found for this source.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          itemCount: tracks.length,
          itemBuilder: (context, index) {
            final item = tracks[index];
            final added = _recentlyAdded.contains(item.id);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: TacetListRow(
                horizontalPadding: 10,
                verticalPadding: 8,
                leading: AlbumArt(
                  artworkUrl: item.artworkUrl,
                  size: 40,
                  borderRadius: TacetRadius.sm,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TacetIconButton.ghost(
                      icon: added ? LucideIcons.check : LucideIcons.plus,
                      semanticLabel: added ? 'Added to queue' : 'Add to queue',
                      size: 40,
                      iconSize: 16,
                      iconColor: added
                          ? TacetColors.emerald
                          : TacetColors.mutedForeground,
                      onPressed: () => _queueTrack(item),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 15,
                        color: TacetColors.mutedForeground,
                      ),
                      color: TacetColors.popover,
                      onSelected: (action) {
                        if (action == 'next') {
                          _queueTrack(item, position: QueuePosition.next);
                        } else if (action == 'play') {
                          _playTrack(item);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'play', child: Text('Play Now')),
                        PopupMenuItem(value: 'next', child: Text('Play Next')),
                      ],
                    ),
                  ],
                ),
                onTap: () => _playTrack(item),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: TacetColors.foreground,
                            ),
                          ),
                        ),
                        if (item.explicit == true) ...[
                          const SizedBox(width: 5),
                          const ExplicitBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.artist,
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
            );
          },
        );
      },
    );

    return Column(
      children: [
        if (showModeSelect)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 2),
              child: SimilarModeSelect(
                value: similarMode,
                availableModes: availableModes,
                onChanged: (m) => setState(() {
                  _similarModeOverride = (trackId: trackId, mode: m);
                  _similarModeClamp = null;
                }),
              ),
            ),
          ),
        Expanded(child: body),
      ],
    );
  }
}
