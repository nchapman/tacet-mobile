import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tacet_theme.dart';
import 'tacet_button.dart';
import 'tacet_primitives.dart';
import 'tacet_sheet.dart';

/// Truncates [text] cleanly at a sentence boundary near [targetWords],
/// mirroring `web/src/api/format.ts#truncateAtSentence`.
({String preview, bool truncated}) truncateAtSentence(
  String text, {
  int targetWords = 35,
}) {
  final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) return (preview: '', truncated: false);
  final words = normalized.split(' ');
  if (words.length <= targetWords) {
    return (preview: normalized, truncated: false);
  }

  // Try to finish on a sentence boundary within a reasonable window.
  final maxWords = (targetWords * 1.45).round().clamp(
    targetWords,
    words.length,
  );
  final minWords = (targetWords * 0.6).round().clamp(1, targetWords);
  final sentenceEnd = RegExp(r'[.!?]["”’\)\]]*$');

  for (var i = targetWords - 1; i < maxWords; i++) {
    if (sentenceEnd.hasMatch(words[i])) {
      final candidate = words.sublist(0, i + 1).join(' ');
      return (preview: candidate, truncated: i + 1 < words.length);
    }
  }
  for (var i = targetWords - 2; i >= minWords; i--) {
    if (sentenceEnd.hasMatch(words[i])) {
      final candidate = words.sublist(0, i + 1).join(' ');
      return (preview: candidate, truncated: true);
    }
  }

  final fallback = words
      .sublist(0, targetWords)
      .join(' ')
      .replaceFirst(RegExp(r'[,;:\-–—]+$'), '');
  return (preview: '$fallback…', truncated: true);
}

/// Displays a clean sentence-boundary editorial preview inline and opens the
/// full formatted review/biography in a frosted reading sheet on "Read more",
/// matching `web/src/components/ui/EditorialNote.tsx`.
class EditorialNote extends StatelessWidget {
  const EditorialNote({
    super.key,
    required this.text,
    required this.title,
    this.subtitle,
    this.targetWords = 35,
  });

  final String text;
  final String title;
  final String? subtitle;
  final int targetWords;

  @override
  Widget build(BuildContext context) {
    final result = truncateAtSentence(text, targetWords: targetWords);
    if (result.preview.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          result.preview,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.55,
            color: TacetColors.foreground.withValues(alpha: 0.78),
          ),
        ),
        if (result.truncated) ...[
          const SizedBox(height: 6),
          TacetPressable(
            onTap: () => _openReader(context),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'Read more',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _openReader(BuildContext context) {
    final paragraphs = text
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);

    showTacetSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TacetColors.popover,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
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
                        color: TacetColors.primary.withValues(alpha: 0.18),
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
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: TacetColors.primary,
                                ),
                              ),
                              if (subtitle != null && subtitle!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        TacetIconButton.ghost(
                          icon: LucideIcons.x,
                          semanticLabel: 'Close reader',
                          size: 48,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(
                    height: 1,
                    width: double.infinity,
                    child: ColoredBox(color: TacetColors.border),
                  ),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                      itemCount: paragraphs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (_, index) {
                        final para = paragraphs[index];
                        final isByline =
                            index == paragraphs.length - 1 &&
                            para.startsWith('©');
                        return Text(
                          para,
                          style: TextStyle(
                            fontSize: isByline ? 12 : 14.5,
                            height: 1.6,
                            color: isByline
                                ? TacetColors.mutedForeground.withValues(
                                    alpha: 0.75,
                                  )
                                : TacetColors.foreground.withValues(
                                    alpha: 0.88,
                                  ),
                          ),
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
}
