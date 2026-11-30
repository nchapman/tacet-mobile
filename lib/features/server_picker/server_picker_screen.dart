import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/tacet_client.dart';
import '../../core/discovery/server_discovery.dart';
import '../../core/state/server_connection.dart';
import '../../core/theme/tacet_theme.dart';
import '../../shared/ui/ui.dart';

const _kIndigo = Color(0xFF818CF8);
const _kIndigoLight = Color(0xFFC7D2FE);
const _kRose = Color(0xFFF43F5E);
const _kRoseLight = Color(0xFFFECDD3);

bool _isValidServerUrl(String input) {
  if (input.trim().isEmpty) return false;
  try {
    final normalized = normalizeServerUrl(input);
    final uri = Uri.parse(normalized);
    return uri.host.isNotEmpty;
  } on FormatException {
    return false;
  }
}

class ServerPickerScreen extends ConsumerStatefulWidget {
  const ServerPickerScreen({super.key});

  @override
  ConsumerState<ServerPickerScreen> createState() => _ServerPickerScreenState();
}

class _ServerPickerScreenState extends ConsumerState<ServerPickerScreen> {
  late final TextEditingController _controller;

  List<DiscoveredServer> _servers = const [];
  bool _scanning = true;
  DiscoverySummary? _summary;
  String? _discoveryError;
  String? _attemptingUrl;
  DiscoveryCancelToken? _cancelToken;
  int _scanGeneration = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    unawaited(_startScan());
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startScan() async {
    _cancelToken?.cancel();
    final token = DiscoveryCancelToken();
    _cancelToken = token;
    final gen = ++_scanGeneration;

    if (mounted) {
      setState(() {
        _scanning = true;
        _discoveryError = null;
        _summary = null;
      });
    }

    final runner = ref.read(serverDiscoveryRunnerProvider);
    try {
      final result = await runner(
        cancelToken: token,
        onServerFound: (found) {
          if (!mounted || token.isCancelled || gen != _scanGeneration) return;
          setState(() {
            _servers = mergeDiscoveredServers(_servers, [found]);
          });
        },
      );
      if (!mounted || token.isCancelled || gen != _scanGeneration) return;
      setState(() {
        _summary = result;
        _servers = mergeDiscoveredServers(const [], result.servers);
        _scanning = false;
      });
    } catch (e) {
      if (!mounted || token.isCancelled || gen != _scanGeneration) return;
      setState(() {
        _discoveryError = 'Could not scan for servers: $e';
        _scanning = false;
      });
    }
  }

  Future<void> _connectTo(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    setState(() => _attemptingUrl = trimmed);
    final ok = await ref
        .read(serverConnectionProvider.notifier)
        .connect(trimmed);
    if (!ok && mounted) {
      setState(() => _attemptingUrl = null);
    }
  }

  Future<void> _handleSelectServer(DiscoveredServer server) async {
    await _connectTo(server.url);
  }

  Future<void> _submitManual() async {
    if (!_isValidServerUrl(_controller.text)) return;
    await _connectTo(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final conn = ref.watch(serverConnectionProvider);
    final connecting = conn.connecting;

    return Scaffold(
      backgroundColor: TacetColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _UltraBlurCanvas(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: Container(
                        padding: const EdgeInsets.all(26),
                        decoration: BoxDecoration(
                          color: const Color(0xC2101015),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.7),
                              blurRadius: 64,
                              offset: const Offset(0, 24),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildBrandHeader(),
                            const SizedBox(height: 24),
                            _buildDiscoverySection(connecting: connecting),
                            const _OrDivider(),
                            _buildManualForm(
                              connecting: connecting,
                              errorMessage: conn.errorMessage,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandHeader() {
    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.14),
                Colors.white.withValues(alpha: 0.04),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const _TacetMark(size: 24, color: Colors.white),
        ),
        const SizedBox(height: 16),
        const Text(
          'Connect to Tacet',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Pick a server on your network, or enter an address below.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: Colors.white.withValues(alpha: 0.60),
          ),
        ),
      ],
    );
  }

  Widget _buildDiscoverySection({required bool connecting}) {
    final statusLabel = _scanning
        ? 'Scanning local network…'
        : _servers.isNotEmpty
        ? _servers.length == 1
              ? '1 server found'
              : '${_servers.length} servers found'
        : 'Available servers';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_scanning) ...[
              const _PulsingDot(color: TacetColors.emerald),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
            ),
            _RescanButton(
              scanning: _scanning,
              disabled: _scanning || connecting,
              onPressed: _startScan,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_servers.isNotEmpty)
          Column(
            children: [
              for (var i = 0; i < _servers.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _DiscoveredServerTile(
                  server: _servers[i],
                  disabled: connecting,
                  isConnectingThis:
                      connecting && _attemptingUrl == _servers[i].url,
                  onTap: () => _handleSelectServer(_servers[i]),
                ),
              ],
            ],
          )
        else if (_scanning)
          const _ScanningSkeletonList()
        else if (_discoveryError == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            ),
            child: Column(
              children: [
                Text(
                  'No servers found automatically',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatDiscoveryHint(_summary),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                ),
              ],
            ),
          ),
        if (_discoveryError != null) ...[
          if (_servers.isNotEmpty) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: TacetColors.amber.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: TacetColors.amber.withValues(alpha: 0.22),
              ),
            ),
            child: Column(
              children: [
                const Text(
                  'Automatic discovery failed',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFDE68A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _discoveryError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: const Color(0xFFFDE68A).withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildManualForm({
    required bool connecting,
    required String? errorMessage,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Server URL',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.70),
          ),
        ),
        const SizedBox(height: 8),
        TacetTextField(
          controller: _controller,
          enabled: !connecting,
          keyboardType: TextInputType.url,
          autocorrect: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _submitManual(),
          hintText: 'http://nas.local:4320',
          leading: const Icon(
            LucideIcons.server,
            size: 16,
            color: TacetColors.mutedForeground,
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: _kRose.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kRose.withValues(alpha: 0.28)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    LucideIcons.circleAlert,
                    size: 16,
                    color: Color(0xFFFDA4AF),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        errorMessage,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: _kRoseLight,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Check that your Tacet server is running and reachable from this device.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _kRoseLight.withValues(alpha: 0.75),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final hasValidManualUrl = _isValidServerUrl(value.text);
            final isConnectingManual =
                connecting &&
                _attemptingUrl != null &&
                _attemptingUrl == value.text.trim();
            final enabled = !connecting && hasValidManualUrl;

            return _ManualConnectButton(
              enabled: enabled,
              active: hasValidManualUrl,
              loading: isConnectingManual,
              onPressed: enabled ? _submitManual : null,
            );
          },
        ),
      ],
    );
  }
}

class _ManualConnectButton extends StatelessWidget {
  const _ManualConnectButton({
    required this.enabled,
    required this.active,
    required this.loading,
    required this.onPressed,
  });

  final bool enabled;
  final bool active;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = active ? Colors.white : Colors.white.withValues(alpha: 0.05);
    final fg = active
        ? const Color(0xFF09090B)
        : Colors.white.withValues(alpha: 0.45);

    return Semantics(
      button: true,
      enabled: enabled,
      label: loading ? 'Connecting' : 'Connect',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(12),
          splashColor: Colors.black.withValues(alpha: 0.08),
          highlightColor: Colors.black.withValues(alpha: 0.05),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: active
                  ? null
                  : Border.all(color: Colors.white.withValues(alpha: 0.09)),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading) ...[
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  loading ? 'Connecting…' : 'Connect',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoveredServerTile extends StatelessWidget {
  const _DiscoveredServerTile({
    required this.server,
    required this.disabled,
    required this.isConnectingThis,
    required this.onTap,
  });

  final DiscoveredServer server;
  final bool disabled;
  final bool isConnectingThis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, accent, textColor) = switch (server.source) {
      DiscoverySource.local => (
        'This Machine',
        TacetColors.emerald,
        const Color(0xFF6EE7B7),
      ),
      DiscoverySource.lan => (
        'Local Network',
        TacetColors.sky,
        const Color(0xFFBAE6FD),
      ),
    };

    return Semantics(
      button: true,
      enabled: !disabled,
      label: '${server.name}, $label, ${server.host}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.white.withValues(alpha: 0.08),
          highlightColor: Colors.white.withValues(alpha: 0.05),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: disabled && !isConnectingThis ? 0.55 : 1.0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(
                  alpha: isConnectingThis ? 0.11 : 0.04,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(
                    alpha: isConnectingThis ? 0.25 : 0.08,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.24)),
                    ),
                    alignment: Alignment.center,
                    child: switch (server.source) {
                      DiscoverySource.local => Icon(
                        LucideIcons.laptop,
                        size: 16,
                        color: textColor,
                      ),
                      DiscoverySource.lan => Icon(
                        LucideIcons.wifi,
                        size: 16,
                        color: textColor,
                      ),
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                server.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.24),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (server.tls) ...[
                                    Icon(
                                      LucideIcons.lock,
                                      size: 9.5,
                                      color: textColor,
                                    ),
                                    const SizedBox(width: 3),
                                  ],
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: textColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (server.tailscaleUrl != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _kIndigo.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: _kIndigo.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _TailscaleMark(
                                      size: 10,
                                      color: _kIndigoLight,
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'Tailscale',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                        color: _kIndigoLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                server.host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: TacetTheme.monoFontFamily,
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.50),
                                ),
                              ),
                            ),
                            if (server.version.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                '· v${server.version}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isConnectingThis)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.42),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RescanButton extends StatelessWidget {
  const _RescanButton({
    required this.scanning,
    required this.disabled,
    required this.onPressed,
  });

  final bool scanning;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: disabled ? null : onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Opacity(
            opacity: disabled ? 0.45 : 1.0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.refreshCw,
                  size: 12,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
                const SizedBox(width: 5),
                Text(
                  'Rescan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'OR ENTER ADDRESS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
                color: Colors.white.withValues(alpha: 0.40),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanningSkeletonList extends StatelessWidget {
  const _ScanningSkeletonList();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _skeletonRow(opacity: 1.0, nameWidth: 112, hostWidth: 156),
        const SizedBox(height: 8),
        _skeletonRow(opacity: 0.65, nameWidth: 96, hostWidth: 128),
      ],
    );
  }

  Widget _skeletonRow({
    required double opacity,
    required double nameWidth,
    required double hostWidth,
  }) {
    return Opacity(
      opacity: opacity,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: nameWidth,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Container(
                    width: hostWidth,
                    height: 9,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.disableAnimationsOf(context);
    if (disable) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!reduceMotion)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                return Transform.scale(
                  scale: 1.0 + t * 1.4,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: (1.0 - t) * 0.65),
                    ),
                  ),
                );
              },
            ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Multi-stop animated UltraBlur atmospheric pigment backdrop matching
/// `web/src/components/ServerPicker.tsx#UltraBlurCanvas`.
class _UltraBlurCanvas extends StatefulWidget {
  const _UltraBlurCanvas();

  @override
  State<_UltraBlurCanvas> createState() => _UltraBlurCanvasState();
}

class _UltraBlurCanvasState extends State<_UltraBlurCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.disableAnimationsOf(context);
    if (disable) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return RepaintBoundary(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: TacetColors.background),
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final phase = reduceMotion
                    ? 0.0
                    : _controller.value * 2 * math.pi;
                return CustomPaint(
                  painter: _UltraBlurMeshPainter(phase: phase),
                  size: Size.infinite,
                );
              },
            ),
            // Obsidian scrim for crisp typography contrast.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.52, 1.0],
                  colors: [
                    Color(0x26000000),
                    Color(0x7009090B),
                    Color(0xC709090B),
                  ],
                ),
              ),
            ),
            // Radial vignette around edges.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.95,
                  stops: [0.0, 0.72, 1.0],
                  colors: [
                    Colors.transparent,
                    Color(0x5C09090B),
                    Color(0xB809090B),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UltraBlurMeshPainter extends CustomPainter {
  const _UltraBlurMeshPainter({required this.phase});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final dx = math.sin(phase) * size.width * 0.045;
    final dy = math.cos(phase) * size.height * 0.035;
    final rdx = -math.cos(phase) * size.width * 0.035;
    final rdy = math.sin(phase) * size.height * 0.03;

    void drawOrb(Offset center, double radius, Color color) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: const [0.0, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    final longest = math.max(size.width, size.height);

    // Primary pigment mesh orbs (matching ServerPicker.tsx).
    drawOrb(
      Offset(size.width * 0.14 + dx, size.height * 0.10 + dy),
      longest * 0.62,
      const Color(0xC41E94AE),
    );
    drawOrb(
      Offset(size.width * 0.86 - dx, size.height * 0.16 + dy),
      longest * 0.60,
      const Color(0xBF6648C6),
    );
    drawOrb(
      Offset(size.width * 0.22 + dx, size.height * 0.88 - dy),
      longest * 0.56,
      const Color(0x9C1C8676),
    );
    drawOrb(
      Offset(size.width * 0.82 - dx, size.height * 0.84 - dy),
      longest * 0.60,
      const Color(0xA63856B2),
    );

    // Secondary reverse-drifting center highlights.
    drawOrb(
      Offset(size.width * 0.50 + rdx, size.height * 0.35 + rdy),
      longest * 0.45,
      const Color(0x526C86E8),
    );
    drawOrb(
      Offset(size.width * 0.66 - rdx, size.height * 0.64 - rdy),
      longest * 0.42,
      const Color(0x4526A894),
    );
  }

  @override
  bool shouldRepaint(_UltraBlurMeshPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

/// Tacet vinyl-disc brand emblem matching `web/public/favicon.svg`.
class _TacetMark extends StatelessWidget {
  const _TacetMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TacetMarkPainter(color: color),
    );
  }
}

class _TacetMarkPainter extends CustomPainter {
  const _TacetMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final center = Offset(12 * s, 12 * s);
    canvas.drawCircle(center, 10 * s, paint);
    canvas.drawCircle(center, 2 * s, paint);

    // Groove arcs: top-left and bottom-right.
    final grooveRect = Rect.fromCircle(center: center, radius: 6 * s);
    canvas.drawArc(grooveRect, math.pi, math.pi / 4, false, paint);
    canvas.drawArc(grooveRect, 0, math.pi / 4, false, paint);
  }

  @override
  bool shouldRepaint(_TacetMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Tailscale's 3×3 mesh dot mark.
class _TailscaleMark extends StatelessWidget {
  const _TailscaleMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TailscaleMarkPainter(color: color),
    );
  }
}

class _TailscaleMarkPainter extends CustomPainter {
  const _TailscaleMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final full = Paint()..color = color;
    final dim = Paint()..color = color.withValues(alpha: 0.32);

    const coords = [5.5, 12.0, 18.5];
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        final active = row == 1 || (row == 2 && col == 1);
        canvas.drawCircle(
          Offset(coords[col] * s, coords[row] * s),
          2.0 * s,
          active ? full : dim,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TailscaleMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
