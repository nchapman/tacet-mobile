import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/tacet_theme.dart';
import 'tacet_primitives.dart';

enum TacetToastTone { info, radio, error }

class TacetToastItem {
  const TacetToastItem({
    required this.id,
    required this.title,
    this.detail,
    this.tone = TacetToastTone.info,
  });

  final int id;
  final String title;
  final String? detail;
  final TacetToastTone tone;
}

class TacetToastNotifier extends Notifier<List<TacetToastItem>> {
  int _nextId = 1;
  final Map<int, Timer> _timers = <int, Timer>{};

  @override
  List<TacetToastItem> build() {
    ref.onDispose(() {
      for (final timer in _timers.values) {
        timer.cancel();
      }
      _timers.clear();
    });
    return const [];
  }

  void show(
    String title, {
    String? detail,
    TacetToastTone tone = TacetToastTone.info,
    Duration duration = const Duration(milliseconds: 3500),
  }) {
    final id = _nextId++;
    final item = TacetToastItem(
      id: id,
      title: title,
      detail: detail,
      tone: tone,
    );
    final next = <TacetToastItem>[...state, item];
    // Cap at 3 stacked toasts (matching web's toast cap).
    while (next.length > 3) {
      final removed = next.removeAt(0);
      _timers.remove(removed.id)?.cancel();
    }
    state = next;
    _timers[id] = Timer(duration, () => dismiss(id));
  }

  void dismiss(int id) {
    _timers.remove(id)?.cancel();
    final next = state.where((t) => t.id != id).toList(growable: false);
    if (next.length != state.length) {
      state = next;
    }
  }
}

final tacetToastProvider =
    NotifierProvider<TacetToastNotifier, List<TacetToastItem>>(
      TacetToastNotifier.new,
    );

/// Floating frosted-glass toast stack positioned above the player bar,
/// matching `web/src/components/Toaster.tsx`.
///
/// Optionally displays a persistent dismissible [error] banner (e.g. from
/// SSE `zone.error`) stacked above transient toasts.
class TacetToaster extends ConsumerWidget {
  const TacetToaster({
    super.key,
    this.bottomOffset = 16,
    this.error,
    this.onDismissError,
  });

  final double bottomOffset;
  final String? error;
  final VoidCallback? onDismissError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toasts = ref.watch(tacetToastProvider);
    final hasError = error != null && error!.isNotEmpty;
    if (toasts.isEmpty && !hasError) return const SizedBox.shrink();

    final isDesktop = TacetBreakpoints.isTablet(context);

    return Positioned.fill(
      top: 0,
      left: 12,
      right: isDesktop ? 16 : 12,
      bottom: bottomOffset,
      child: Align(
        alignment: Alignment.bottomRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 340 : double.infinity,
          ),
          child: SingleChildScrollView(
            primary: false,
            reverse: true,
            child: Column(
              spacing: 8,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasError)
                  _ToastCard(
                    key: ValueKey('zone-error:$error'),
                    item: TacetToastItem(
                      id: -1,
                      title: error!,
                      tone: TacetToastTone.error,
                    ),
                    onDismiss: onDismissError,
                  ),
                for (final item in toasts)
                  _ToastCard(
                    key: ValueKey(item.id),
                    item: item,
                    onDismiss: () =>
                        ref.read(tacetToastProvider.notifier).dismiss(item.id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.item, required this.onDismiss});

  final TacetToastItem item;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final isError = item.tone == TacetToastTone.error;
    final isRadio = item.tone == TacetToastTone.radio;

    final borderColor = isError
        ? const Color(0x4DEF4444)
        : const Color(0x26FFFFFF);
    final bgColor = isError ? const Color(0xF21A1012) : const Color(0xE6121216);
    final iconColor = isError
        ? const Color(0xFFF87171)
        : isRadio
        ? TacetColors.primary.withValues(alpha: 0.9)
        : TacetColors.primary.withValues(alpha: 0.8);
    final icon = isError
        ? LucideIcons.circleAlert
        : isRadio
        ? LucideIcons.radio
        : LucideIcons.circleCheck;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          alwaysIncludeSemantics: true,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 8),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                container: true,
                liveRegion: true,
                excludeSemantics: true,
                label: [
                  item.title,
                  if (item.detail?.isNotEmpty ?? false) item.detail!,
                ].join('\n'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: isError
                            ? const Color(0xFFFECACA)
                            : TacetColors.foreground,
                      ),
                    ),
                    if (item.detail != null && item.detail!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.detail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: TacetColors.mutedForeground,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onDismiss != null) ...[
              const SizedBox(width: 6),
              TacetPressable(
                semanticsLabel: 'Dismiss notification',
                borderRadius: BorderRadius.circular(999),
                onTap: onDismiss,
                child: const SizedBox.square(
                  dimension: 48,
                  child: Icon(
                    LucideIcons.x,
                    size: 14,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
