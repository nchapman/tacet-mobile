import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';
import '../shell/shell_page_header.dart';
import 'recommendations_settings_section.dart';
import 'widgets/devices_and_server_sections.dart';
import 'widgets/library_settings_section.dart';
import 'widgets/qobuz_and_discovery_sections.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _syncing = false;
  String? _statusMessage;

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
        ref
            .read(tacetToastProvider.notifier)
            .show('Action failed: $e', tone: TacetToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = TacetBreakpoints.pageHorizontalPadding(width);
    final isTablet = TacetBreakpoints.isTablet(context);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const ShellPageHeader(title: 'Settings'),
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
                const ServerConnectionSection(),
                const SizedBox(height: 16),
                LibrarySettingsSection(
                  syncing: _syncing,
                  runAction: _runAction,
                ),
                const SizedBox(height: 16),
                const RecommendationsSettingsSection(),
                const SizedBox(height: 16),
                QobuzSettingsSection(syncing: _syncing, runAction: _runAction),
                const DiscoveryGenresSection(),
                const SizedBox(height: 16),
                PlaybackDevicesSection(runAction: _runAction),
                const SizedBox(height: 16),
                const DeveloperModeSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
