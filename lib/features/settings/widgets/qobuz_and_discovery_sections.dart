import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/models.dart';
import '../../../core/state/server_connection.dart';
import '../../../core/state/tacet_session.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../shared/ui/ui.dart';
import 'settings_primitives.dart';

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

/// Qobuz authentication & Stream Delivery Mode card.
class QobuzSettingsSection extends ConsumerWidget {
  const QobuzSettingsSection({
    super.key,
    required this.syncing,
    required this.runAction,
  });

  final bool syncing;
  final SettingsActionRunner runAction;

  Future<void> _showQobuzLoginDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final creds = await showDialog<({String email, String password})>(
      context: context,
      builder: (_) => const QobuzLoginDialog(),
    );
    if (creds == null || !context.mounted) return;
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    await runAction(
      () => client.qobuzLogin(email: creds.email, password: creds.password),
      successMessage: 'Connected to Qobuz.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tacetSessionProvider);
    final notifier = ref.read(tacetSessionProvider.notifier);
    final qobuz = session.qobuzStatus;
    final streamMode = session.settings?.streamMode ?? StreamMode.direct;

    return TacetCard.glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TacetIconBadge(
                icon: LucideIcons.radio,
                color: TacetColors.sky,
                size: 40,
                iconSize: 19,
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
                TacetButton.subtle(
                  label: 'Sync Favorites',
                  compact: true,
                  onPressed: syncing
                      ? null
                      : () => runAction(
                          () => notifier.syncLibrary(provider: 'qobuz'),
                          successMessage: 'Syncing qobuz…',
                        ),
                ),
                TextButton(
                  onPressed: syncing
                      ? null
                      : () => runAction(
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
                TacetButton.subtle(
                  leadingIcon: LucideIcons.externalLink,
                  label: 'Connect Qobuz',
                  compact: true,
                  onPressed: syncing
                      ? null
                      : () async {
                          final client = ref.read(tacetClientProvider);
                          if (client == null) return;
                          final uri = client.qobuzOAuthStartUri();
                          final launched = await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                          if (!launched && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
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
                  onPressed: syncing
                      ? null
                      : () => _showQobuzLoginDialog(context, ref),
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
          StreamModeOptionCard(
            title: 'Relay',
            description: 'Server terminates HTTPS and streams raw bit-perfect bytes over plain LAN HTTP.',
            active: streamMode == StreamMode.relay,
            onTap: () => notifier.patchSettings(streamMode: StreamMode.relay),
          ),
          const SizedBox(height: 10),
          StreamModeOptionCard(
            title: 'Handoff',
            description: 'Renderer streams HTTPS FLAC directly from Qobuz CDN. Zero audio traffic through the NAS.',
            active: streamMode == StreamMode.direct,
            onTap: () => notifier.patchSettings(streamMode: StreamMode.direct),
          ),
        ],
      ),
    );
  }
}

/// Discovery Genres filter card (visible when Qobuz is connected and genres
/// are available).
class DiscoveryGenresSection extends ConsumerWidget {
  const DiscoveryGenresSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authed = ref.watch(
      tacetSessionProvider.select((s) => s.qobuzStatus?.authenticated ?? false),
    );
    final discoverGenres =
        ref.watch(_discoverGenresProvider).value ?? const <DiscoverGenre>[];
    if (!authed || discoverGenres.isEmpty) {
      return const SizedBox.shrink();
    }

    final discoverGenreIds = ref.watch(discoverGenreIdsProvider);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TacetCard.glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const TacetIconBadge(
                  icon: LucideIcons.compass,
                  color: TacetColors.amber,
                  size: 40,
                  iconSize: 19,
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
                    onPressed: () =>
                        ref.read(discoverGenreIdsProvider.notifier).clear(),
                    child: const Text('Reset to All'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TacetChip(
                  label: 'All Genres',
                  selected: discoverGenreIds.isEmpty,
                  onTap: () =>
                      ref.read(discoverGenreIdsProvider.notifier).clear(),
                ),
                for (final g in discoverGenres)
                  TacetChip(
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
    );
  }
}
