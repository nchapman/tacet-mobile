import 'package:flutter/widgets.dart';

import '../../core/api/models.dart';
import 'tacet_segmented_control.dart';

/// Compact segmented selector for unified similarity mode (`Personalized` /
/// `Smart` / `Qobuz`), matching `web/src/components/SimilarModeSelect.tsx`.
/// Sonic analysis was retired on the server in v0.15.0.
class SimilarModeSelect extends StatelessWidget {
  const SimilarModeSelect({
    super.key,
    required this.value,
    required this.onChanged,
    this.availableModes,
  });

  final SimilarMode value;
  final ValueChanged<SimilarMode> onChanged;

  /// Server-advertised modes for this shelf. Web falls back to `["smart"]`
  /// when none were reported, which (like a single advertised mode) hides the
  /// selector.
  final List<SimilarMode>? availableModes;

  @override
  Widget build(BuildContext context) {
    final modes = (availableModes == null || availableModes!.isEmpty)
        ? const [SimilarMode.smart]
        : availableModes!;
    if (modes.length <= 1) return const SizedBox.shrink();
    final options = <(SimilarMode, String)>[
      for (final mode in modes) (mode, _labelFor(mode)),
    ];

    return TacetSegmentedControl<SimilarMode>(
      value: value,
      options: options,
      onChanged: onChanged,
      semanticLabel: 'Similarity mode',
      compact: true,
    );
  }
}

String _labelFor(SimilarMode mode) {
  return switch (mode) {
    SimilarMode.personalized => 'Personalized',
    SimilarMode.smart => 'Smart',
    SimilarMode.qobuz => 'Qobuz',
  };
}
