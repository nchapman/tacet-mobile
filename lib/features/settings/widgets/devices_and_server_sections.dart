import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/player/local_player_controller.dart';
import '../../../core/state/debug_mode.dart';
import '../../../core/state/server_connection.dart';
import '../../../core/state/tacet_session.dart';
import '../../../core/theme/tacet_theme.dart';
import '../../../shared/ui/ui.dart';
import 'settings_primitives.dart';

/// Playback Devices card (on-device player toggle + network zone discovery &
/// manual UPnP URL connect).
class PlaybackDevicesSection extends ConsumerWidget {
  const PlaybackDevicesSection({super.key, required this.runAction});

  final SettingsActionRunner runAction;

  Future<void> _showConnectRendererDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final url = await showTacetDialog<String>(
      context: context,
      builder: (_) => const ConnectRendererDialog(),
    );
    if (url == null || url.isEmpty || !context.mounted) return;
    await runAction(
      () => ref.read(tacetSessionProvider.notifier).connectRenderer(url),
      successMessage: 'Connected renderer.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Subscribe only to zone identity/metadata changes so playback position,
    // volume, and queue SSE ticks do not rebuild this IndexedStack tab.
    ref.watch(
      tacetSessionProvider.select((s) {
        final sb = StringBuffer(s.activeZone?.zoneId ?? '');
        for (final z in s.zones) {
          sb
            ..write('|')
            ..write(z.zoneId)
            ..write(':')
            ..write(z.renderer.name)
            ..write(':')
            ..write(z.renderer.model)
            ..write(':')
            ..write(z.renderer.host);
        }
        return sb.toString();
      }),
    );
    final session = ref.read(tacetSessionProvider);
    final localPlayer = ref.watch(localPlayerProvider);
    final notifier = ref.read(tacetSessionProvider.notifier);

    return TacetCard.glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TacetIconBadge(
                icon: LucideIcons.speaker,
                color: TacetColors.violet,
                size: 40,
                iconSize: 19,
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
          SettingsToggleRow(
            title: localPlayer.name,
            subtitle: switch (localPlayer.status) {
              LocalPlayerStatus.connected => 'On-device player · Connected',
              LocalPlayerStatus.connecting => 'On-device player · Connecting…',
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
              TacetButton.subtle(
                leadingIcon: LucideIcons.radar,
                label: 'Scan Network',
                compact: true,
                onPressed: notifier.discoverZones,
              ),
              TacetButton.subtle(
                leadingIcon: LucideIcons.plus,
                label: 'Connect URL',
                compact: true,
                onPressed: () => _showConnectRendererDialog(context, ref),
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
              TacetListRow(
                horizontalPadding: 6,
                verticalPadding: 8,
                selected: zone.zoneId == session.activeZone?.zoneId,
                leading: Icon(
                  zone.zoneId == localPlayer.zoneId
                      ? LucideIcons.smartphone
                      : LucideIcons.speaker,
                  size: 17,
                  color: zone.zoneId == session.activeZone?.zoneId
                      ? TacetColors.emerald
                      : TacetColors.mutedForeground,
                ),
                trailing: zone.zoneId == session.activeZone?.zoneId
                    ? const Icon(
                        LucideIcons.check,
                        size: 16,
                        color: TacetColors.emerald,
                      )
                    : null,
                onTap: () => notifier.selectZone(zone.zoneId),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zone.renderer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                    Text(
                      zone.renderer.model ?? zone.renderer.host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
    );
  }
}

/// Top-of-Settings Tacet Server card matching
/// `web/src/components/settings/DesktopSettingsSection.tsx`.
class ServerConnectionSection extends ConsumerWidget {
  const ServerConnectionSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conn = ref.watch(serverConnectionProvider);
    final connected = ref.watch(
      tacetSessionProvider.select((s) => s.connected),
    );
    final activeUrl = (conn.serverUrl ?? '').replaceFirst(RegExp(r'/+$'), '');
    final primaryUrl = (conn.primaryServerUrl ?? activeUrl).replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final tailscaleUrl = normalizeTailscaleUrl(conn.tailscaleUrl);
    final serverUrls = <String>{
      for (final u in <String?>[primaryUrl, tailscaleUrl, activeUrl])
        if (u != null && u.isNotEmpty) u,
    }.toList();

    return TacetCard.glass(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          TacetIconBadge(
            icon: LucideIcons.server,
            color: connected ? TacetColors.emerald : TacetColors.amber,
            size: 40,
            iconSize: 19,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tacet Server',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
                const SizedBox(height: 3),
                if (serverUrls.isEmpty)
                  const Text(
                    'Not connected',
                    style: TextStyle(
                      fontSize: 12,
                      color: TacetColors.mutedForeground,
                    ),
                  )
                else
                  for (var i = 0; i < serverUrls.length; i++) ...[
                    if (i > 0) const SizedBox(height: 2),
                    _ServerAddressLine(
                      url: serverUrls[i],
                      isActive: serverUrls[i] == activeUrl,
                      connected: connected,
                    ),
                  ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          TacetButton.subtle(
            label: 'Change Server',
            compact: true,
            onPressed: () =>
                ref.read(serverConnectionProvider.notifier).disconnect(),
          ),
        ],
      ),
    );
  }
}

class _ServerAddressLine extends StatelessWidget {
  const _ServerAddressLine({
    required this.url,
    required this.isActive,
    required this.connected,
  });

  final String url;
  final bool isActive;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      isActive && !connected ? '$url · Reconnecting…' : url,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: TacetTheme.monoFontFamily,
        fontSize: 11.5,
        fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
        color: isActive
            ? TacetColors.primary.withValues(alpha: 0.85)
            : TacetColors.mutedForeground.withValues(alpha: 0.75),
      ),
    );

    if (!isActive) return text;
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: connected ? TacetColors.emerald : TacetColors.amber,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: text),
      ],
    );
  }
}

/// Bottom-of-Settings Developer Mode toggle matching
/// `web/src/components/settings/SettingsView.tsx`.
class DeveloperModeSection extends ConsumerWidget {
  const DeveloperModeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debugMode = ref.watch(debugModeProvider);
    return TacetCard.glass(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: TacetColors.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: TacetColors.primary.withValues(alpha: 0.12),
              ),
            ),
            child: Icon(
              LucideIcons.codeXml,
              size: 19,
              color: TacetColors.primary.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Developer mode',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TacetColors.foreground,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Show diagnostic and debugging controls across the app.',
                  style: TextStyle(
                    fontSize: 12,
                    color: TacetColors.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          TacetSwitch(
            value: debugMode,
            semanticLabel: 'Developer mode',
            onChanged: (v) =>
                ref.read(debugModeProvider.notifier).setEnabled(v),
          ),
        ],
      ),
    );
  }
}
