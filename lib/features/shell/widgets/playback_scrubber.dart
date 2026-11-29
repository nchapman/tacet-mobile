import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/state/playback_clock.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/ui/ui.dart';

/// Isolated 4Hz playback scrubber leaf widget so parent player bars and
/// [NowPlayingSheet] (with [AmbientBackdrop] and [AlbumArt]) do not rebuild on
/// every playback clock tick.
class PlaybackScrubber extends ConsumerStatefulWidget {
  const PlaybackScrubber({
    super.key,
    required this.duration,
    required this.onSeek,
    this.compact = false,
  });

  final double duration;
  final Future<void> Function(double seconds) onSeek;

  /// When true, renders the single-row inline scrubber used in
  /// [DesktopPlayerBar]. When false, renders the stacked full-width
  /// [TacetSlider] with timestamps below used in [NowPlayingSheet].
  final bool compact;

  @override
  ConsumerState<PlaybackScrubber> createState() => _PlaybackScrubberState();
}

class _PlaybackScrubberState extends ConsumerState<PlaybackScrubber> {
  double? _draggingSeek;

  @override
  Widget build(BuildContext context) {
    final livePos = ref.watch(playbackPositionProvider);
    final duration = widget.duration;
    final effectivePos = (_draggingSeek ?? livePos).clamp(
      0.0,
      duration > 0 ? duration : 1.0,
    );

    if (widget.compact) {
      return RepaintBoundary(
        child: SizedBox(
          height: 28,
          child: Row(
            children: [
              Text(
                formatDuration(effectivePos),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: TacetSlider(
                    value: duration > 0 ? effectivePos : 0,
                    max: duration > 0 ? duration : 1,
                    compact: true,
                    semanticLabel: 'Playback position',
                    onChanged: duration > 0
                        ? (v) => setState(() => _draggingSeek = v)
                        : null,
                    onChangeEnd: duration > 0
                        ? (v) {
                            setState(() => _draggingSeek = null);
                            widget.onSeek(v);
                          }
                        : null,
                  ),
                ),
              ),
              Text(
                formatDuration(duration),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TacetSlider(
            value: duration > 0 ? effectivePos : 0,
            max: duration > 0 ? duration : 1,
            semanticLabel: 'Playback position',
            onChanged: duration > 0
                ? (v) => setState(() => _draggingSeek = v)
                : null,
            onChangeEnd: duration > 0
                ? (v) {
                    setState(() => _draggingSeek = null);
                    widget.onSeek(v);
                  }
                : null,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatDuration(effectivePos),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
              Text(
                formatDuration(duration),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: TacetColors.subtleForeground,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
