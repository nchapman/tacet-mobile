import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/api/models.dart';
import '../../../core/state/tacet_session.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/ui/ui.dart';
import '../settings_activity_strip.dart';
import 'settings_primitives.dart';

/// Library scan, enrichment, version grouping, file watching, and rescan
/// schedule card mirroring `web/src/components/LibrarySettingsSection.tsx`.
class LibrarySettingsSection extends ConsumerWidget {
  const LibrarySettingsSection({
    super.key,
    required this.syncing,
    required this.runAction,
  });

  final bool syncing;
  final SettingsActionRunner runAction;

  static const _scanIntervals = <(int, String)>[
    (0, 'Off'),
    (15, '15m'),
    (30, '30m'),
    (60, '1h'),
    (360, '6h'),
    (1440, '24h'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      tacetSessionProvider.select(
        (s) => (
          lib: s.libraryStatus,
          enrichment: s.enrichmentStatus,
          watchEnabled: s.settings?.libraryWatchEnabled ?? false,
          scanInterval: s.settings?.libraryScanIntervalMin ?? 60,
        ),
      ),
    );
    final groupVersions = ref.watch(groupVersionsProvider);
    final notifier = ref.read(tacetSessionProvider.notifier);

    final lib = snap.lib;
    final enrichment = snap.enrichment;
    final watchEnabled = snap.watchEnabled;
    final scanInterval = snap.scanInterval;
    final providerSummary = _formatProviderBreakdown(lib);

    final libraryStages = <ActivityStage>[
      if (lib?.scanning == true)
        const ActivityStage(
          id: 'library-scan',
          label: 'Scanning local music files…',
        ),
      if (enrichment?.running == true)
        () {
          final processed =
              enrichment!.matchedAlbums +
              enrichment.partialAlbums +
              enrichment.unmatchedAlbums +
              enrichment.failedAlbums;
          return ActivityStage(
            id: 'library-enrichment',
            label:
                'Enriching album metadata (${formatCount(processed)} of ${formatCount(enrichment.totalAlbums)})',
            pct: enrichment.totalAlbums > 0
                ? ((processed / enrichment.totalAlbums) * 100).round().clamp(
                    0,
                    100,
                  )
                : null,
          );
        }(),
    ];

    return TacetCard.glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TacetIconBadge(
                icon: LucideIcons.hardDrive,
                color: TacetColors.emerald,
                size: 40,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Library',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lib != null
                          ? '${formatCount(lib.albums)} albums · '
                                '${formatCount(lib.tracks)} tracks$providerSummary'
                          : 'Loading status…',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (libraryStages.isNotEmpty) ...[
            const SizedBox(height: 14),
            SettingsActivityStrip(
              stages: libraryStages,
              accentColor: TacetColors.emerald,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TacetButton.subtle(
                leadingIcon: LucideIcons.refreshCw,
                label: 'Sync All Sources',
                compact: true,
                onPressed: syncing
                    ? null
                    : () => runAction(
                        () => notifier.syncLibrary(provider: 'all'),
                        successMessage:
                            'Library sync started in the background.',
                      ),
              ),
              TacetButton.ghost(
                label: 'Rescan Local Files',
                compact: true,
                onPressed: syncing
                    ? null
                    : () => runAction(
                        () => notifier.syncLibrary(provider: 'local'),
                        successMessage: 'Syncing local…',
                      ),
              ),
              if (enrichment != null &&
                  (enrichment.pendingAlbums > 0 ||
                      enrichment.failedAlbums > 0) &&
                  !enrichment.running)
                TacetButton.ghost(
                  label: enrichment.failedAlbums > 0
                      ? 'Retry Enrichment (${enrichment.failedAlbums})'
                      : 'Enrich Metadata',
                  compact: true,
                  onPressed: syncing
                      ? null
                      : () => runAction(
                          () => notifier.runEnrichment(
                            retryFailed: enrichment.failedAlbums > 0,
                          ),
                          successMessage: 'Metadata enrichment started…',
                        ),
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: TacetDivider(),
          ),
          SettingsToggleRow(
            title: 'Group album versions',
            subtitle: 'Combine duplicate local and Qobuz editions of the same album into a single entry.',
            value: groupVersions,
            onChanged: (v) =>
                ref.read(groupVersionsProvider.notifier).setEnabled(v),
          ),
          if (lib?.configured == true) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: TacetDivider(),
            ),
            SettingsToggleRow(
              title: 'Watch for file changes',
              subtitle: 'Automatically scan when audio files or album folders are added, updated, or removed.',
              value: watchEnabled,
              onChanged: (v) => notifier.patchSettings(libraryWatchEnabled: v),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: TacetDivider(),
            ),
            const Text(
              'Scheduled rescan',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: TacetColors.foreground,
              ),
            ),
            const SizedBox(height: 3),
            const Text(
              'Periodic incremental check (recommended even with watching for NAS and network mounts).',
              style: TextStyle(
                fontSize: 12.5,
                color: TacetColors.mutedForeground,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: TacetColors.primary.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TacetColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (minutes, label) in _scanIntervals)
                      TacetPressable(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => notifier.patchSettings(
                          libraryScanIntervalMin: minutes,
                        ),
                        child: Semantics(
                          selected: scanInterval == minutes,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scanInterval == minutes
                                  ? TacetColors.foreground
                                  : const Color(0x00000000),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: scanInterval == minutes
                                    ? TacetColors.background
                                    : TacetColors.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatProviderBreakdown(LibraryStatus? lib) {
    final providers = lib?.providers;
    if (providers == null || providers.isEmpty) return '';
    final parts = <String>[];
    for (final p in providers) {
      if (p.albums > 0) {
        final label = p.provider == 'qobuz' ? 'Qobuz' : p.provider;
        parts.add('${formatCount(p.albums)} $label');
      }
    }
    if (parts.isEmpty) return '';
    return ' (${parts.join(', ')})';
  }
}
