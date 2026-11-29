import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/models.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/player/local_player_controller.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/page_header.dart';
import 'recommendations_settings_section.dart';

final _discoverGenresProvider = FutureProvider<List<DiscoverGenre>>((
  ref,
) async {
  final client = ref.watch(tacetClientProvider);
  final authed = ref.watch(
    tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
  );
  if (client == null || !authed) return const [];
  final feed = await client.getDiscover().catchError(
    (_) => const DiscoverFeed(connected: false, genres: [], shelves: []),
  );
  return feed.genres;
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _syncing = false;
  String? _statusMessage;

  static const _scanIntervals = <(int, String)>[
    (0, 'Off'),
    (15, '15m'),
    (30, '30m'),
    (60, '1h'),
    (360, '6h'),
    (1440, '24h'),
  ];

  Future<void> _runAction(
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    setState(() {
      _syncing = true;
      _statusMessage = null;
    });
    try {
      await action();
      if (mounted && successMessage != null) {
        setState(() => _statusMessage = successMessage);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Action failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _showConnectRendererDialog(BuildContext context) async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => const _ConnectRendererDialog(),
    );
    if (url == null || url.isEmpty || !mounted) return;
    await _runAction(
      () => ref.read(tacetSessionProvider.notifier).connectRenderer(url),
      successMessage: 'Connected renderer.',
    );
  }

  Future<void> _showQobuzLoginDialog(BuildContext context) async {
    final creds = await showDialog<({String email, String password})>(
      context: context,
      builder: (_) => const _QobuzLoginDialog(),
    );
    if (creds == null || !mounted) return;
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    await _runAction(
      () => client.qobuzLogin(email: creds.email, password: creds.password),
      successMessage: 'Connected to Qobuz.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final conn = ref.watch(serverConnectionProvider);
    final session = ref.watch(tacetSessionProvider);
    final groupVersions = ref.watch(groupVersionsProvider);
    final discoverGenreIds = ref.watch(discoverGenreIdsProvider);
    final localPlayer = ref.watch(localPlayerProvider);
    final discoverGenres =
        ref.watch(_discoverGenresProvider).value ?? const <DiscoverGenre>[];
    final notifier = ref.read(tacetSessionProvider.notifier);

    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);

    final lib = session.libraryStatus;
    final enrichment = session.enrichmentStatus;
    final settings = session.settings;
    final qobuz = session.qobuzStatus;
    final watchEnabled = settings?.libraryWatchEnabled ?? false;
    final scanInterval = settings?.libraryScanIntervalMin ?? 60;
    final streamMode = settings?.streamMode ?? StreamMode.direct;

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

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const PageHeader(title: 'Settings'),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(hPad, 20, hPad, isTablet ? 40 : 108),
              children: [
                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: TacetColors.emerald.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: TacetColors.emerald.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.circleCheck,
                          size: 16,
                          color: TacetColors.emerald,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _statusMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: TacetColors.foreground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                // Library section
                _GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _SectionIconBadge(
                            icon: LucideIcons.hardDrive,
                            color: TacetColors.emerald,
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
                          _SubtleActionButton(
                            icon: LucideIcons.refreshCw,
                            label: 'Sync All Sources',
                            onTap: _syncing
                                ? null
                                : () => _runAction(
                                    () => notifier.syncLibrary(provider: 'all'),
                                    successMessage: 'Library sync started in the background.',
                                  ),
                          ),
                          TextButton(
                            onPressed: _syncing
                                ? null
                                : () => _runAction(
                                    () =>
                                        notifier.syncLibrary(provider: 'local'),
                                    successMessage: 'Syncing local…',
                                  ),
                            style: TextButton.styleFrom(
                              foregroundColor: TacetColors.mutedForeground,
                            ),
                            child: const Text('Rescan Local Files'),
                          ),
                          if (enrichment != null &&
                              (enrichment.pendingAlbums > 0 ||
                                  enrichment.failedAlbums > 0) &&
                              !enrichment.running)
                            TextButton(
                              onPressed: _syncing
                                  ? null
                                  : () => _runAction(
                                      () => notifier.runEnrichment(
                                        retryFailed:
                                            enrichment.failedAlbums > 0,
                                      ),
                                      successMessage:
                                          'Metadata enrichment started…',
                                    ),
                              style: TextButton.styleFrom(
                                foregroundColor: TacetColors.mutedForeground,
                              ),
                              child: Text(
                                enrichment.failedAlbums > 0
                                    ? 'Retry Enrichment (${enrichment.failedAlbums})'
                                    : 'Enrich Metadata',
                              ),
                            ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(height: 1),
                      ),
                      _ToggleRow(
                        title: 'Group album versions',
                        subtitle: 'Combine duplicate local and Qobuz editions of the same album into a single entry.',
                        value: groupVersions,
                        onChanged: (v) => ref
                            .read(groupVersionsProvider.notifier)
                            .setEnabled(v),
                      ),
                      if (lib?.configured == true) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Divider(height: 1),
                        ),
                        _ToggleRow(
                          title: 'Watch for file changes',
                          subtitle: 'Automatically scan when audio files or album folders are added, updated, or removed.',
                          value: watchEnabled,
                          onChanged: (v) =>
                              notifier.patchSettings(libraryWatchEnabled: v),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Divider(height: 1),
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
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: TacetColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final (minutes, label) in _scanIntervals)
                                  GestureDetector(
                                    onTap: () => notifier.patchSettings(
                                      libraryScanIntervalMin: minutes,
                                    ),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 160,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: scanInterval == minutes
                                            ? TacetColors.foreground
                                            : Colors.transparent,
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
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const RecommendationsSettingsSection(),
                const SizedBox(height: 16),
                // Qobuz & Stream Delivery Mode
                _GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _SectionIconBadge(
                            icon: LucideIcons.radio,
                            color: TacetColors.sky,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Qobuz',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: TacetColors.foreground,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  qobuz?.authenticated == true
                                      ? 'Signed in as ${qobuz!.userName ?? 'Account'}'
                                            '${qobuz.subscription != null ? ' (${qobuz.subscription})' : ''}'
                                      : 'Not connected',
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
                      if (qobuz?.authenticated == true) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _SubtleActionButton(
                              label: 'Sync Favorites',
                              onTap: _syncing
                                  ? null
                                  : () => _runAction(
                                      () => notifier.syncLibrary(
                                        provider: 'qobuz',
                                      ),
                                      successMessage: 'Syncing qobuz…',
                                    ),
                            ),
                            TextButton(
                              onPressed: _syncing
                                  ? null
                                  : () => _runAction(
                                      notifier.qobuzLogout,
                                      successMessage: 'Signed out of Qobuz. Your play history is preserved.',
                                    ),
                              style: TextButton.styleFrom(
                                foregroundColor: TacetColors.mutedForeground,
                              ),
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            _SubtleActionButton(
                              icon: LucideIcons.externalLink,
                              label: 'Connect Qobuz',
                              onTap: _syncing
                                  ? null
                                  : () async {
                                      final client = ref.read(
                                        tacetClientProvider,
                                      );
                                      if (client == null) return;
                                      final uri = client.qobuzOAuthStartUri();
                                      final launched = await launchUrl(
                                        uri,
                                        mode: LaunchMode.externalApplication,
                                      );
                                      if (!launched && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Could not open Qobuz sign-in in browser.',
                                                ),
                                              ),
                                            );
                                      }
                                    },
                            ),
                            TextButton(
                              onPressed: _syncing
                                  ? null
                                  : () => _showQobuzLoginDialog(context),
                              style: TextButton.styleFrom(
                                foregroundColor: TacetColors.mutedForeground,
                              ),
                              child: const Text('Sign in with Email'),
                            ),
                          ],
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(height: 1),
                      ),
                      const Text(
                        'Stream Delivery Mode',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: TacetColors.foreground,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _StreamModeOptionCard(
                        title: 'Relay',
                        description: 'Server terminates HTTPS and streams raw bit-perfect bytes over plain LAN HTTP.',
                        active: streamMode == StreamMode.relay,
                        onTap: () => notifier.patchSettings(
                          streamMode: StreamMode.relay,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _StreamModeOptionCard(
                        title: 'Handoff',
                        description: 'Renderer streams HTTPS FLAC directly from Qobuz CDN. Zero audio traffic through the NAS.',
                        active: streamMode == StreamMode.direct,
                        onTap: () => notifier.patchSettings(
                          streamMode: StreamMode.direct,
                        ),
                      ),
                    ],
                  ),
                ),
                // Discovery Genres (matching web SettingsView)
                if (qobuz?.authenticated == true &&
                    discoverGenres.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _SectionIconBadge(
                              icon: LucideIcons.compass,
                              color: TacetColors.amber,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Discovery Genres',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: TacetColors.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    discoverGenreIds.isEmpty
                                        ? 'Showing editorial picks across all genres on Home'
                                        : 'Filtering Home discovery shelves to ${discoverGenreIds.length} favorite ${discoverGenreIds.length == 1 ? 'genre' : 'genres'}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: TacetColors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (discoverGenreIds.isNotEmpty)
                              TextButton(
                                onPressed: () => ref
                                    .read(discoverGenreIdsProvider.notifier)
                                    .clear(),
                                child: const Text('Reset to All'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _GenreChip(
                              label: 'All Genres',
                              selected: discoverGenreIds.isEmpty,
                              onTap: () => ref
                                  .read(discoverGenreIdsProvider.notifier)
                                  .clear(),
                            ),
                            for (final g in discoverGenres)
                              _GenreChip(
                                label: g.name,
                                selected: discoverGenreIds.contains(g.id),
                                onTap: () => ref
                                    .read(discoverGenreIdsProvider.notifier)
                                    .toggle(g.id),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                // Playback Devices
                _GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _SectionIconBadge(
                            icon: LucideIcons.speaker,
                            color: TacetColors.violet,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Playback Devices',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: TacetColors.foreground,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${session.zones.length} ${session.zones.length == 1 ? 'zone' : 'zones'} available · monitored automatically',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: TacetColors.mutedForeground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _ToggleRow(
                        title: localPlayer.name,
                        subtitle: switch (localPlayer.status) {
                          LocalPlayerStatus.connected =>
                            'On-device player · Connected',
                          LocalPlayerStatus.connecting =>
                            'On-device player · Connecting…',
                          LocalPlayerStatus.reconnecting =>
                            'On-device player · Reconnecting…',
                          LocalPlayerStatus.error =>
                            localPlayer.error ?? 'Connection error',
                          LocalPlayerStatus.disabled =>
                            'Enable to play music directly on this device',
                        },
                        value: localPlayer.enabled,
                        onChanged: (v) {
                          final lp = ref.read(localPlayerProvider.notifier);
                          if (v) {
                            lp.enable(selectAfter: true);
                          } else {
                            lp.disable();
                          }
                        },
                      ),
                      const TacetDivider(verticalMargin: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _SubtleActionButton(
                            icon: LucideIcons.radar,
                            label: 'Scan Network',
                            onTap: notifier.discoverZones,
                          ),
                          _SubtleActionButton(
                            icon: LucideIcons.plus,
                            label: 'Connect URL',
                            onTap: () => _showConnectRendererDialog(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (session.zones.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No playback devices found on the network yet. Tap Scan Network or Connect URL to add one.',
                            style: TextStyle(
                              fontSize: 13,
                              color: TacetColors.mutedForeground,
                            ),
                          ),
                        )
                      else
                        for (final zone in session.zones)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: Icon(
                              zone.zoneId == localPlayer.zoneId
                                  ? LucideIcons.smartphone
                                  : LucideIcons.speaker,
                              size: 17,
                              color: zone.zoneId == session.activeZone?.zoneId
                                  ? TacetColors.emerald
                                  : TacetColors.mutedForeground,
                            ),
                            title: Text(zone.renderer.name),
                            subtitle: Text(
                              zone.renderer.model ?? zone.renderer.host,
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                            trailing: zone.zoneId == session.activeZone?.zoneId
                                ? const Icon(
                                    LucideIcons.check,
                                    size: 16,
                                    color: TacetColors.emerald,
                                  )
                                : null,
                            onTap: () => notifier.selectZone(zone.zoneId),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Server Connection (mobile-specific)
                _GlassCard(
                  child: Row(
                    children: [
                      _SectionIconBadge(
                        icon: LucideIcons.server,
                        color: session.connected
                            ? TacetColors.emerald
                            : TacetColors.amber,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              conn.serverUrl ?? 'Not connected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: TacetColors.foreground,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              session.connected
                                  ? 'Live SSE connected'
                                  : 'Reconnecting to server…',
                              style: const TextStyle(
                                fontSize: 12,
                                color: TacetColors.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      _SubtleActionButton(
                        label: 'Switch',
                        onTap: () => ref
                            .read(serverConnectionProvider.notifier)
                            .disconnect(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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

class _GenreChip extends StatelessWidget {
  const _GenreChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      TacetChip(label: label, selected: selected, onTap: onTap);
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TacetCard.glass(child: child);
}

class _SectionIconBadge extends StatelessWidget {
  const _SectionIconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      TacetIconBadge(icon: icon, color: color, size: 40, iconSize: 19);
}

class _SubtleActionButton extends StatelessWidget {
  const _SubtleActionButton({
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => TacetButton.subtle(
    label: label,
    leadingIcon: icon,
    compact: true,
    onPressed: onTap,
  );
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: TacetColors.foreground,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: TacetColors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        TacetSwitch(value: value, onChanged: onChanged, semanticLabel: title),
      ],
    );
  }
}

class _StreamModeOptionCard extends StatelessWidget {
  const _StreamModeOptionCard({
    required this.title,
    required this.description,
    required this.active,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: 0.28)
                : TacetColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
                const Spacer(),
                if (active)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.check,
                        size: 14,
                        color: TacetColors.foreground,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: TacetColors.foreground,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              description,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: TacetColors.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectRendererDialog extends StatefulWidget {
  const _ConnectRendererDialog();

  @override
  State<_ConnectRendererDialog> createState() => _ConnectRendererDialogState();
}

class _ConnectRendererDialogState extends State<_ConnectRendererDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: TacetColors.popover,
      title: const Text('Connect UPnP Renderer'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter the device description XML URL when SSDP multicast discovery cannot cross VLANs or Docker networks.',
            style: TextStyle(fontSize: 13, color: TacetColors.mutedForeground),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'http://192.168.1.50:49152/description.xml',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Connect'),
        ),
      ],
    );
  }
}

class _QobuzLoginDialog extends StatefulWidget {
  const _QobuzLoginDialog();

  @override
  State<_QobuzLoginDialog> createState() => _QobuzLoginDialogState();
}

class _QobuzLoginDialogState extends State<_QobuzLoginDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: TacetColors.popover,
      title: const Text('Sign in to Qobuz'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter your Qobuz account credentials. They are sent directly to your Tacet server.',
            style: TextStyle(fontSize: 13, color: TacetColors.mutedForeground),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailController,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: 'Email'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'Password'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final email = _emailController.text.trim();
            final password = _passwordController.text;
            if (email.isEmpty || password.isEmpty) return;
            Navigator.of(context).pop((email: email, password: password));
          },
          child: const Text('Sign In'),
        ),
      ],
    );
  }
}
