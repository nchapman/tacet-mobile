import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import 'tacet_badge.dart';
import 'tacet_sheet.dart';

bool _isLosslessTrack(Track track) {
  final mime = track.mime.toLowerCase();
  final ext = track.ext.toLowerCase();
  return mime.contains('flac') ||
      mime.contains('wav') ||
      mime.contains('aiff') ||
      mime.contains('alac') ||
      mime.contains('dsd') ||
      mime.contains('dsf') ||
      ext == '.flac' ||
      ext == '.wav' ||
      ext == '.aiff' ||
      ext == '.aif' ||
      ext == '.dsf' ||
      ext == '.dff';
}

bool _isHiResTrack(Track track, String activeQuality) {
  if (activeQuality.startsWith('opus_')) return false;
  final sr = track.sampleRate ?? 0;
  final bd = track.bitDepth ?? 0;
  return sr > 48000 || bd > 16 || track.ext.toLowerCase().contains('ds');
}

String _opusBitrate(String quality) {
  return switch (quality) {
    'opus_96' => '96 kbps',
    'opus_128' => '128 kbps',
    'opus_160' => '160 kbps',
    'opus_256' => '256 kbps',
    _ => '',
  };
}

String _fmtChannels(int? channels) {
  if (channels == null || channels <= 0) return '';
  return switch (channels) {
    1 => 'Mono',
    2 => 'Stereo',
    6 => '5.1',
    _ => '${channels}ch',
  };
}

String _fmtBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).round()} KB';
}

/// Interactive signal-path trigger (pill or compact glowing LED dot) that opens
/// [showSignalPathSheet], matching `web/src/components/SignalPathPopover.tsx`.
class SignalPathTrigger extends StatelessWidget {
  const SignalPathTrigger({
    super.key,
    required this.track,
    required this.zone,
    this.streamMode,
    this.compact = false,
  });

  final Track track;
  final ZoneSnapshot? zone;
  final StreamMode? streamMode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final activeQ = zone?.activeQuality ?? 'original';
    final isOpus = activeQ.startsWith('opus_');
    final lossless = _isLosslessTrack(track);
    final dotColor = isOpus
        ? const Color(0xFFFBBF24)
        : lossless
        ? TacetColors.emerald
        : TacetColors.sky;

    final fmt = track.ext.replaceFirst('.', '').toUpperCase();
    final label =
        formatAudioQualityBadge(
          format: fmt.isNotEmpty ? fmt : null,
          bitDepth: track.bitDepth,
          sampleRate: track.sampleRate,
        ) ??
        '';

    return Semantics(
      button: true,
      label: 'Signal path',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showSignalPathSheet(
          context,
          track: track,
          zone: zone,
          streamMode: streamMode,
        ),
        child: compact
            ? SizedBox(
                width: 28,
                height: 28,
                child: Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                      boxShadow: [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.65),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: TacetColors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: TacetColors.primary.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColor,
                        boxShadow: [
                          BoxShadow(
                            color: dotColor.withValues(alpha: 0.65),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      label.isNotEmpty ? label : 'Signal Path',
                      style: const TextStyle(
                        fontFamily: TacetTheme.monoFontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Lossy transcode codec negotiated for a renderer, mirroring
/// `web/src/api/format.ts#rendererLossyCodec`.
String? rendererLossyCodec(RendererInfo? renderer) {
  if (renderer == null ||
      renderer.kind?.toLowerCase() == 'player' ||
      renderer.sinkProtocols == null ||
      renderer.sinkProtocols!.isEmpty) {
    return 'opus';
  }
  final protos = renderer.sinkProtocols!.map((p) => p.toLowerCase()).toList();
  if (protos.any((p) => p.contains('opus'))) return 'opus';
  if (protos.any(
    (p) =>
        p.contains('audio/aac') ||
        p.contains('audio/m4a') ||
        p.contains('audio/mp4'),
  )) {
    return 'aac';
  }
  return null;
}

class SignalPathStage {
  const SignalPathStage({
    required this.icon,
    required this.title,
    required this.detail,
    required this.accent,
    this.meta,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? meta;
  final Color accent;
}

class BuiltSignalPath {
  const BuiltSignalPath({
    required this.statusLabel,
    required this.accentColor,
    required this.stages,
  });

  final String statusLabel;
  final Color accentColor;
  final List<SignalPathStage> stages;
}

/// Pure builder for the Signal Path stages & summary badge, mirroring
/// `web/src/lib/signalPath.ts#buildSignalPath`.
BuiltSignalPath buildSignalPath({
  required Track track,
  required ZoneSnapshot? zone,
  StreamMode? streamMode,
}) {
  final provider = (track.provider ?? track.source).toLowerCase();
  final isQobuz = provider == 'qobuz';
  final activeQ = zone?.activeQuality ?? 'original';
  final isOpus = activeQ.startsWith('opus_');
  final isWav = activeQ == 'wav';
  final lossless = _isLosslessTrack(track);
  final hiRes = _isHiResTrack(track, activeQ);

  final (statusLabel, accentColor) = isOpus
      ? ('Transcoded', const Color(0xFFFBBF24))
      : lossless
      ? (hiRes ? 'Lossless · Hi-Res' : 'Lossless', TacetColors.emerald)
      : ('Direct', TacetColors.sky);

  final fmt = track.ext.replaceFirst('.', '').toUpperCase();
  final qualityStr =
      formatAudioQualityBadge(
        format: fmt.isNotEmpty ? fmt : null,
        bitDepth: track.bitDepth,
        sampleRate: track.sampleRate,
      ) ??
      '';
  final sourceMeta = [
    if (_fmtChannels(track.channels).isNotEmpty) _fmtChannels(track.channels),
    if (!isQobuz && _fmtBytes(track.size).isNotEmpty) _fmtBytes(track.size),
  ].join(' · ');

  final stages = <SignalPathStage>[
    SignalPathStage(
      icon: isQobuz ? LucideIcons.cloud : LucideIcons.hardDrive,
      title: isQobuz ? 'Qobuz Stream' : 'Local File',
      detail: qualityStr.isNotEmpty
          ? qualityStr
          : (isQobuz ? 'Qobuz catalog' : 'Local storage'),
      meta: sourceMeta.isNotEmpty ? sourceMeta : null,
      accent: isQobuz ? TacetColors.sky : TacetColors.emerald,
    ),
  ];

  if (isOpus) {
    final codec = rendererLossyCodec(zone?.renderer) ?? 'opus';
    stages.add(
      SignalPathStage(
        icon: LucideIcons.cpu,
        title: codec == 'aac' ? 'AAC Transcode' : 'Opus Transcode',
        detail: codec == 'aac'
            ? 'ffmpeg aac · ADTS'
            : 'ffmpeg libopus · 48 kHz',
        meta: _opusBitrate(activeQ),
        accent: const Color(0xFFFBBF24),
      ),
    );
  } else if (isWav) {
    final sr = track.sampleRate;
    final bd = track.bitDepth;
    final wavDetail = bd == 1
        ? '24-bit / 88.2 kHz PCM'
        : (bd != null && bd > 0 && sr != null && sr > 0)
        ? '${bd > 16 ? 24 : 16}-bit / ${(sr / 1000).toStringAsFixed(sr % 1000 == 0 ? 0 : 1)} kHz PCM'
        : 'Uncompressed PCM';
    stages.add(
      SignalPathStage(
        icon: LucideIcons.waves,
        title: bd == 1 ? 'DSD → PCM Decode' : 'PCM Decode',
        detail: wavDetail,
        meta: 'WAV',
        accent: TacetColors.emerald,
      ),
    );
  } else {
    stages.add(
      SignalPathStage(
        icon: LucideIcons.waves,
        title: 'Bit-Perfect Pass-Through',
        detail: 'No resampling or DSP',
        meta: 'Original',
        accent: lossless
            ? TacetColors.emerald
            : TacetColors.primary.withValues(alpha: 0.7),
      ),
    );
  }

  if (zone != null) {
    final rendererKind = (zone.renderer.kind ?? '').toLowerCase();
    final isPlayerKind = rendererKind == 'player';
    final isCastKind = rendererKind == 'cast';
    final isOpenHomeKind = rendererKind == 'openhome';

    if (isPlayerKind) {
      stages.add(
        SignalPathStage(
          icon: LucideIcons.radio,
          title: 'HTTP Audio Stream',
          detail: isOpus ? 'Transcoded stream' : 'Direct lossless stream',
          meta: isQobuz ? 'Relay' : 'LAN HTTP',
          accent: TacetColors.primary.withValues(alpha: 0.7),
        ),
      );
    } else {
      final deliveryTag = isQobuz
          ? isOpenHomeKind
                ? 'Relay'
                : (streamMode == StreamMode.direct && !isOpus && !isWav)
                ? 'Handoff'
                : 'Relay'
          : 'LAN HTTP';
      final transportTitle = isCastKind
          ? 'Google Cast'
          : isOpenHomeKind
          ? 'OpenHome Media'
          : 'UPnP / DLNA AVTransport';
      final transportDetail = isCastKind
          ? 'Cast media session'
          : isOpenHomeKind
          ? 'On-device Playlist · Gapless'
          : zone.gaplessArmed
          ? 'Gapless armed'
          : zone.renderer.supportsSetNext
          ? 'Gapless ready'
          : 'Standard transport';
      stages.add(
        SignalPathStage(
          icon: LucideIcons.radio,
          title: transportTitle,
          detail: transportDetail,
          meta: deliveryTag,
          accent: TacetColors.primary.withValues(alpha: 0.7),
        ),
      );
    }

    final rendererFallback = isOpenHomeKind
        ? 'OpenHome Renderer'
        : isCastKind
        ? 'Google Cast Renderer'
        : 'UPnP Renderer';
    final rendererMeta = [
      if (zone.renderer.manufacturer?.isNotEmpty == true)
        zone.renderer.manufacturer!,
      if (zone.renderer.model?.isNotEmpty == true) zone.renderer.model!,
    ].join(' ');
    final rendererSub = isPlayerKind
        ? 'Device audio output'
        : (rendererMeta.isNotEmpty
              ? rendererMeta
              : (zone.renderer.host.isNotEmpty
                    ? zone.renderer.host
                    : rendererFallback));
    stages.add(
      SignalPathStage(
        icon: LucideIcons.speaker,
        title: zone.renderer.name,
        detail: rendererSub,
        accent: accentColor,
      ),
    );
  }

  return BuiltSignalPath(
    statusLabel: statusLabel,
    accentColor: accentColor,
    stages: stages,
  );
}

/// Opens the Tacet Signal Path modal bottom sheet showing Source → Processing
/// → Transport → Output Renderer, matching `SignalPathPopover.tsx`.
void showSignalPathSheet(
  BuildContext context, {
  required Track track,
  required ZoneSnapshot? zone,
  StreamMode? streamMode,
}) {
  final built = buildSignalPath(
    track: track,
    zone: zone,
    streamMode: streamMode,
  );
  final statusLabel = built.statusLabel;
  final accentColor = built.accentColor;
  final stages = built.stages;

  showTacetSheet<void>(
    context: context,
    backgroundColor: TacetColors.popover,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: TacetColors.primary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text(
                    'Signal Path',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: TacetColors.primary,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < stages.length; i++)
                _SignalStageRow(
                  stage: stages[i],
                  isLast: i == stages.length - 1,
                  spineColor: accentColor,
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _SignalStageRow extends StatelessWidget {
  const _SignalStageRow({
    required this.stage,
    required this.isLast,
    required this.spineColor,
  });

  final SignalPathStage stage;
  final bool isLast;
  final Color spineColor;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: stage.accent.withValues(alpha: 0.12),
                    border: Border.all(
                      color: stage.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(stage.icon, size: 13, color: stage.accent),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: spineColor.withValues(alpha: 0.25),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          stage.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: TacetColors.primary,
                          ),
                        ),
                      ),
                      if (stage.meta != null) ...[
                        const SizedBox(width: 8),
                        TacetBadge(label: stage.meta!),
                      ],
                    ],
                  ),
                  if (stage.detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      stage.detail,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
