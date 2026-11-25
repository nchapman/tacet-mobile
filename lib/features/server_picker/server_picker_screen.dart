import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';

class ServerPickerScreen extends ConsumerStatefulWidget {
  const ServerPickerScreen({super.key});

  @override
  ConsumerState<ServerPickerScreen> createState() => _ServerPickerScreenState();
}

class _ServerPickerScreenState extends ConsumerState<ServerPickerScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    await ref.read(serverConnectionProvider.notifier).connect(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final conn = ref.watch(serverConnectionProvider);

    return Scaffold(
      backgroundColor: TacetColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: TacetColors.card,
                  borderRadius: BorderRadius.circular(TacetRadius.xl),
                  border: Border.all(color: TacetColors.border),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0x26FFFFFF), Color(0x0AFFFFFF)],
                            ),
                            border: Border.all(color: const Color(0x1AFFFFFF)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            LucideIcons.disc3,
                            size: 20,
                            color: TacetColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'tacet',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.4,
                            color: TacetColors.foreground,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Connect to your Tacet server',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: TacetColors.foreground,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Enter the local network address of your Tacet media server.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: TacetColors.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _controller,
                      enabled: !conn.connecting,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Server URL',
                        hintText: 'http://192.168.1.10:4320',
                        prefixIcon: Icon(LucideIcons.server, size: 18),
                      ),
                    ),
                    if (conn.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: TacetColors.destructive.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(TacetRadius.md),
                          border: Border.all(
                            color: TacetColors.destructive.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Text(
                          conn.errorMessage!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: TacetColors.destructiveForeground,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: conn.connecting ? null : _submit,
                      child: conn.connecting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: TacetColors.primaryForeground,
                              ),
                            )
                          : const Text('Connect'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
