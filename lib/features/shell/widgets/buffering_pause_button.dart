import 'package:flutter/widgets.dart';

import '../../../core/theme/tacet_theme.dart';
import '../../../shared/ui/ui.dart';

/// Unlike a loading button, buffering must still accept a pause command.
class BufferingPauseButton extends StatelessWidget {
  const BufferingPauseButton({
    super.key,
    required this.size,
    required this.spinnerSize,
    required this.onPause,
    this.primary = true,
    this.strokeWidth = 2,
  });

  final double size;
  final double spinnerSize;
  final double strokeWidth;
  final bool primary;
  final VoidCallback? onPause;

  @override
  Widget build(BuildContext context) => TacetPressable(
    semanticsLabel: 'Buffering — tap to pause',
    onTap: onPause,
    borderRadius: BorderRadius.circular(size / 2),
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primary ? TacetColors.primary : null,
      ),
      child: TacetSpinner(
        semanticsLabel: null,
        size: spinnerSize,
        strokeWidth: strokeWidth,
        color: primary ? TacetColors.primaryForeground : TacetColors.foreground,
      ),
    ),
  );
}
