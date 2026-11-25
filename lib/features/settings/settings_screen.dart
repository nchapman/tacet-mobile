import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/state/server_connection.dart';
import '../../core/state/tacet_session.dart';
import '../../core/theme/tacet_theme.dart';
import '../../core/utils/formatters.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conn = ref.watch(serverConnectionProvider);
    final session = ref.watch(tacetSessionProvider);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 40),
        children: [
          const Text(
            'Settings',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              color: TacetColors.foreground,
            ),
          ),
          const SizedBox(height: 24),
          _SettingsCard(
            title: 'Server Connection',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  LucideIcons.server,
                  size: 18,
                  color: session.connected
                      ? TacetColors.emerald
                      : TacetColors.mutedForeground,
                ),
                title: Text(conn.serverUrl ?? 'Not connected'),
                subtitle: Text(
                  session.connected
                      ? 'Live SSE connected'
                      : 'Reconnecting to server…',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
                trailing: OutlinedButton(
                  onPressed: () =>
                      ref.read(serverConnectionProvider.notifier).disconnect(),
                  child: const Text('Switch Server'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            title: 'Library',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.disc3, size: 18),
                title: Text(
                  session.libraryStatus != null
                      ? '${formatCount(session.libraryStatus!.albums)} albums · '
                            '${formatCount(session.libraryStatus!.tracks)} tracks'
                      : 'Library status unavailable',
                ),
                subtitle: Text(
                  session.libraryStatus?.scanning == true
                      ? 'Scanning library…'
                      : 'Ready',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TacetColors.mutedForeground,
                  ),
                ),
                trailing: OutlinedButton.icon(
                  onPressed: () =>
                      ref.read(tacetSessionProvider.notifier).rescanLibrary(),
                  icon: const Icon(LucideIcons.refreshCw, size: 14),
                  label: const Text('Rescan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            title: 'Playback Zones (${session.zones.length})',
            trailing: TextButton.icon(
              onPressed: () =>
                  ref.read(tacetSessionProvider.notifier).discoverZones(),
              icon: const Icon(LucideIcons.radar, size: 14),
              label: const Text('Discover'),
            ),
            children: [
              if (session.zones.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No renderers discovered yet.',
                    style: TextStyle(color: TacetColors.mutedForeground),
                  ),
                )
              else
                for (final zone in session.zones)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(LucideIcons.speaker, size: 18),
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
                    onTap: () => ref
                        .read(tacetSessionProvider.notifier)
                        .selectZone(zone.zoneId),
                  ),
            ],
          ),
          if (session.qobuzStatus != null) ...[
            const SizedBox(height: 16),
            _SettingsCard(
              title: 'Qobuz',
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.cloud, size: 18),
                  title: Text(
                    session.qobuzStatus!.authenticated
                        ? (session.qobuzStatus!.userName ?? 'Connected')
                        : 'Not signed in',
                  ),
                  subtitle: Text(
                    session.qobuzStatus!.subscription ??
                        'Manage Qobuz login on your Tacet server',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: TacetColors.mutedForeground,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      decoration: BoxDecoration(
        color: TacetColors.card,
        borderRadius: BorderRadius.circular(TacetRadius.lg),
        border: Border.all(color: TacetColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }
}
