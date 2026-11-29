import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tacet_theme.dart';
import '../../../shared/ui/ui.dart';

typedef SettingsActionRunner = Future<void> Function(
  Future<void> Function() action, {
  String? successMessage,
});

class SettingsToggleRow extends StatelessWidget {
  const SettingsToggleRow({
    super.key,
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Row(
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
      ),
    );
  }
}

class StreamModeOptionCard extends StatelessWidget {
  const StreamModeOptionCard({
    super.key,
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

class ConnectRendererDialog extends StatefulWidget {
  const ConnectRendererDialog({super.key});

  @override
  State<ConnectRendererDialog> createState() => _ConnectRendererDialogState();
}

class _ConnectRendererDialogState extends State<ConnectRendererDialog> {
  final _controller = TextEditingController();
  bool _canSubmit = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final url = _controller.text.trim();
    if (url.isEmpty) return;
    Navigator.of(context).pop(url);
  }

  @override
  Widget build(BuildContext context) {
    return TacetDialog(
      title: 'Connect UPnP Renderer',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter the device description XML URL when SSDP multicast discovery cannot cross VLANs or Docker networks.',
            style: TextStyle(fontSize: 13, color: TacetColors.mutedForeground),
          ),
          const SizedBox(height: 14),
          TacetTextField(
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            hintText: 'http://192.168.1.50:49152/description.xml',
            onChanged: (v) {
              final next = v.trim().isNotEmpty;
              if (next != _canSubmit) setState(() => _canSubmit = next);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TacetButton.ghost(
          label: 'Cancel',
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
        TacetButton.primary(
          label: 'Connect',
          compact: true,
          onPressed: _canSubmit ? _submit : null,
        ),
      ],
    );
  }
}

class QobuzLoginDialog extends StatefulWidget {
  const QobuzLoginDialog({super.key});

  @override
  State<QobuzLoginDialog> createState() => _QobuzLoginDialogState();
}

class _QobuzLoginDialogState extends State<QobuzLoginDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _canSubmit = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _updateCanSubmit() {
    final next =
        _emailController.text.trim().isNotEmpty &&
        _passwordController.text.isNotEmpty;
    if (next != _canSubmit) setState(() => _canSubmit = next);
  }

  void _submit() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) return;
    Navigator.of(context).pop((email: email, password: password));
  }

  @override
  Widget build(BuildContext context) {
    return TacetDialog(
      title: 'Sign in to Qobuz',
      content: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your Qobuz account credentials. They are sent directly to your Tacet server.',
              style: TextStyle(
                fontSize: 13,
                color: TacetColors.mutedForeground,
              ),
            ),
            const SizedBox(height: 14),
            TacetTextField(
              controller: _emailController,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              hintText: 'Email',
              onChanged: (_) => _updateCanSubmit(),
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 10),
            TacetTextField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              hintText: 'Password',
              onChanged: (_) => _updateCanSubmit(),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TacetButton.ghost(
          label: 'Cancel',
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
        TacetButton.primary(
          label: 'Sign In',
          compact: true,
          onPressed: _canSubmit ? _submit : null,
        ),
      ],
    );
  }
}
