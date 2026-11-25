// dart format off
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../../core/theme/tacet_tokens.dart';

enum _TacetBadgeVariant { standard, muted, hiRes, local, qobuz, mono }

/// Reusable Tacet badge built on [RemixBadge], matching the exact colors and
/// typography from `web/src/components/ui/badge.tsx`.
class TacetBadge extends StatelessWidget {
  const TacetBadge({super.key, required this.label, this.style})
    : _variant = _TacetBadgeVariant.standard;

  const TacetBadge.muted({super.key, required this.label, this.style})
    : _variant = _TacetBadgeVariant.muted;

  /// Warm champagne-gold HI-RES badge (`#d4af68` / `#dfc07b`) matching web.
  const TacetBadge.hiRes({super.key, this.label = 'HI-RES', this.style})
    : _variant = _TacetBadgeVariant.hiRes;

  const TacetBadge.local({super.key, this.label = 'Local', this.style})
    : _variant = _TacetBadgeVariant.local;

  const TacetBadge.qobuz({super.key, this.label = 'Qobuz', this.style})
    : _variant = _TacetBadgeVariant.qobuz;

  const TacetBadge.mono({super.key, required this.label, this.style})
    : _variant = _TacetBadgeVariant.mono;

  final String label;
  final BadgeStyler? style;
  final _TacetBadgeVariant _variant;

  static final _standard = BadgeStyler()
      .color(const Color(0x0FFFFFFF)) // white/[0.06]
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(const Color(0x1AFFFFFF)).width(1)) // white/[0.1]
      .padding(.symmetric(horizontal: 8, vertical: 3))
      .labelColor(TacetTokens.foreground())
      .labelFontSize(11)
      .labelFontWeight(.w500);

  static final _muted = BadgeStyler()
      .color(const Color(0x0AFFFFFF)) // white/[0.04]
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(TacetTokens.borderSubtle()).width(1))
      .padding(.symmetric(horizontal: 8, vertical: 3))
      .labelColor(TacetTokens.mutedForeground())
      .labelFontSize(11)
      .labelFontWeight(.w500);

  static final _hiRes = BadgeStyler()
      .color(const Color(0xC209090B))
      .borderRadius(.circular(4))
      .border(.color(const Color(0x45D4AF68)).width(1))
      .padding(.symmetric(horizontal: 5, vertical: 2))
      .labelStyle(TacetTokens.mono.mix())
      .labelColor(const Color(0xFFDFC07B))
      .labelFontSize(9.5)
      .labelFontWeight(.w700)
      .labelLetterSpacing(0.5);

  static final _local = BadgeStyler()
      .color(const Color(0x1A34D399)) // emerald-400/10
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(const Color(0x4034D399)).width(1)) // emerald-400/25
      .padding(.symmetric(horizontal: 8, vertical: 3))
      .labelColor(const Color(0xFF6EE7B7)) // emerald-300
      .labelFontSize(11)
      .labelFontWeight(.w500);

  static final _qobuz = BadgeStyler()
      .color(const Color(0x1A38BDF8)) // sky-400/10
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(const Color(0x4038BDF8)).width(1)) // sky-400/25
      .padding(.symmetric(horizontal: 8, vertical: 3))
      .labelColor(const Color(0xFF7DD3FC)) // sky-300
      .labelFontSize(11)
      .labelFontWeight(.w500);

  static final _mono = BadgeStyler()
      .color(const Color(0x0DFFFFFF))
      .borderRadius(.all(TacetTokens.radiusSm()))
      .border(.color(TacetTokens.border()).width(1))
      .padding(.symmetric(horizontal: 7, vertical: 3))
      .labelStyle(TacetTokens.mono.mix());

  @override
  Widget build(BuildContext context) {
    final base = switch (_variant) {
      _TacetBadgeVariant.standard => _standard,
      _TacetBadgeVariant.muted => _muted,
      _TacetBadgeVariant.hiRes => _hiRes,
      _TacetBadgeVariant.local => _local,
      _TacetBadgeVariant.qobuz => _qobuz,
      _TacetBadgeVariant.mono => _mono,
    };

    return RemixBadge(
      label: label,
      style: style != null ? base.merge(style!) : base,
    );
  }
}

/// Port of `web/src/components/ui/SignalBadge.tsx`: unified pill showing source
/// (`Local` in emerald or `Qobuz` in sky) | divider | monospace audio format.
class TacetSignalBadge extends StatelessWidget {
  const TacetSignalBadge({
    super.key,
    this.provider,
    this.format,
    this.compact = false,
  });

  final String? provider;
  final String? format;
  final bool compact;

  static final _pillRegular = FlexBoxStyler()
      .row()
      .mainAxisSize(.min)
      .crossAxisAlignment(.center)
      .spacing(8)
      .padding(.symmetric(horizontal: 10, vertical: 4.5))
      .color(const Color(0x0DFFFFFF)) // white/[0.05]
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(TacetTokens.border()).width(1));

  static final _pillCompact = FlexBoxStyler()
      .row()
      .mainAxisSize(.min)
      .crossAxisAlignment(.center)
      .spacing(6)
      .padding(.symmetric(horizontal: 8, vertical: 3))
      .color(const Color(0x0DFFFFFF))
      .borderRadius(.all(TacetTokens.radiusPill()))
      .border(.color(TacetTokens.border()).width(1));

  static final _srcLocal = TextStyler()
      .fontSize(11)
      .fontWeight(.w500)
      .color(const Color(0xE66EE7B7));
  static final _srcLocalCompact = _srcLocal.fontSize(10);

  static final _srcQobuz = TextStyler()
      .fontSize(11)
      .fontWeight(.w500)
      .color(const Color(0xE67DD3FC));
  static final _srcQobuzCompact = _srcQobuz.fontSize(10);

  static final _srcOther = TextStyler()
      .fontSize(11)
      .fontWeight(.w500)
      .color(const Color(0xCCFFFFFF));
  static final _srcOtherCompact = _srcOther.fontSize(10);

  static final _fmtRegular = TextStyler()
      .style(TacetTokens.mono.mix())
      .fontSize(11)
      .color(const Color(0xBFFFFFFF));
  static final _fmtCompact = _fmtRegular.fontSize(10);

  static final _divider = BoxStyler()
      .size(1, 10)
      .color(const Color(0x26FFFFFF));

  @override
  Widget build(BuildContext context) {
    final p = (provider ?? '').trim().toLowerCase();
    final isLocal = p == 'local';
    final isQobuz = p == 'qobuz';
    final srcLabel = isLocal
        ? 'Local'
        : isQobuz
        ? 'Qobuz'
        : (p.isNotEmpty ? '${p[0].toUpperCase()}${p.substring(1)}' : '');
    final fmt = (format ?? '').trim();

    if (srcLabel.isEmpty && fmt.isEmpty) return const SizedBox.shrink();

    final pill = compact ? _pillCompact : _pillRegular;
    final srcText = isLocal
        ? (compact ? _srcLocalCompact : _srcLocal)
        : isQobuz
        ? (compact ? _srcQobuzCompact : _srcQobuz)
        : (compact ? _srcOtherCompact : _srcOther);
    final fmtText = compact ? _fmtCompact : _fmtRegular;

    return pill(
      children: [
        if (srcLabel.isNotEmpty) srcText(srcLabel),
        if (srcLabel.isNotEmpty && fmt.isNotEmpty) _divider(),
        if (fmt.isNotEmpty) fmtText(fmt),
      ],
    );
  }
}
