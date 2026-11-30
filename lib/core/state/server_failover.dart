import 'dart:async';

import 'server_connection.dart';

const _kReconnectDebounce = Duration(milliseconds: 1500);
const _kConnectingStuck = Duration(milliseconds: 2000);
const _kBackoffSchedule = <Duration>[
  Duration.zero,
  Duration(milliseconds: 1500),
  Duration(milliseconds: 3000),
  Duration(milliseconds: 5000),
  Duration(milliseconds: 10000),
];
const _kWakeCooldown = Duration(milliseconds: 1000);
const _kLiveHealthCooldown = Duration(milliseconds: 10000);
const _kIdleFailbackCooldown = Duration(milliseconds: 45000);

enum FailoverConnectionStatus { connecting, live, reconnecting }

typedef FailoverReachableProber = Future<ServerProbeOutcome> Function(
  String primaryUrl,
  String tailscaleUrl, {
  String? knownServerId,
});

typedef FailoverHealthChecker = Future<bool> Function(String baseUrl);

/// Disconnect-first, single-flight LAN <-> Tailscale failover controller
/// mirroring `web/src/lib/serverFailover.ts`.
///
/// - Zero polling while playback/SSE is healthy.
/// - Debounces transient `reconnecting` blips (1.5s) before probing.
/// - Uses bounded backoff (0 -> 1.5s -> 3s -> 5s -> 10s), paused while the app
///   is backgrounded.
/// - On foreground resume (`setHidden(false)` / `notifyNetworkWake()`), checks
///   current-URL health once when `live` to catch half-open sockets promptly,
///   and fails back from Tailscale -> LAN only when playback is idle.
class ServerFailoverController {
  ServerFailoverController({
    required this.primaryUrl,
    required this.tailscaleUrl,
    required String initialActiveUrl,
    required this.onSwitchUrl,
    this.onTailscaleUrlChanged,
    String? initialServerId,
    FailoverReachableProber? probeReachable,
    FailoverHealthChecker? checkHealth,
    DateTime Function()? now,
  }) : _activeUrl = initialActiveUrl,
       _knownServerId = initialServerId,
       _probeReachable = probeReachable ?? probeReachableServer,
       _checkHealth =
           checkHealth ?? ((url) async => (await probeServerInfo(url)) != null),
       _now = now ?? DateTime.now;

  final String primaryUrl;
  final String tailscaleUrl;
  final void Function(String nextUrl) onSwitchUrl;
  final void Function(String nextTailscaleUrl)? onTailscaleUrlChanged;
  final FailoverReachableProber _probeReachable;
  final FailoverHealthChecker _checkHealth;
  final DateTime Function() _now;

  String _activeUrl;
  FailoverConnectionStatus _connection = FailoverConnectionStatus.connecting;
  bool _playbackActive = false;
  bool _hidden = false;
  bool _stopped = false;
  String? _knownServerId;

  int _retryAttempt = 0;
  Timer? _timer;
  int _inFlightGen = 0;
  bool _inFlight = false;
  DateTime? _lastWakeAt;
  DateTime? _lastLiveHealthAt;
  DateTime? _lastIdleFailbackAt;

  void _clearTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _cancelInFlight() {
    if (_inFlight) {
      _inFlightGen++;
      _inFlight = false;
    }
  }

  void _scheduleFailoverProbe(Duration delay) {
    if (_stopped || _hidden) return;
    _clearTimer();
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(_runFailoverProbe());
    });
  }

  Future<void> _runFailoverProbe() async {
    if (_stopped || _inFlight || _hidden) return;
    final gen = ++_inFlightGen;
    _inFlight = true;

    try {
      final outcome =
          await _probeReachable(
            primaryUrl,
            tailscaleUrl,
            knownServerId: _knownServerId,
          ).timeout(
            const Duration(seconds: 6),
            onTimeout: () => const ServerProbeOutcome(url: null),
          );
      if (_stopped || gen != _inFlightGen) return;

      if (outcome.serverId != null) {
        _knownServerId = outcome.serverId;
      }

      if (outcome.advertisedTailscaleUrl != null &&
          outcome.advertisedTailscaleUrl != tailscaleUrl) {
        onTailscaleUrlChanged?.call(outcome.advertisedTailscaleUrl!);
      }

      if (outcome.url != null && outcome.url != _activeUrl) {
        _retryAttempt = 0;
        _activeUrl = outcome.url!;
        onSwitchUrl(outcome.url!);
        return;
      }

      if (outcome.url == _activeUrl) {
        // Current URL is reachable; let SSE recover in place without remounting.
        _retryAttempt = 0;
        if (_connection != FailoverConnectionStatus.live) {
          _scheduleFailoverProbe(_kBackoffSchedule.last);
        }
        return;
      }

      // Neither URL responded (e.g. Wi-Fi / Tailscale still coming up).
      if (_connection != FailoverConnectionStatus.live) {
        _retryAttempt = (_retryAttempt + 1).clamp(
          0,
          _kBackoffSchedule.length - 1,
        );
        _scheduleFailoverProbe(_kBackoffSchedule[_retryAttempt]);
      }
    } catch (_) {
      if (_stopped || gen != _inFlightGen) return;
      if (_connection != FailoverConnectionStatus.live) {
        _retryAttempt = (_retryAttempt + 1).clamp(
          0,
          _kBackoffSchedule.length - 1,
        );
        _scheduleFailoverProbe(_kBackoffSchedule[_retryAttempt]);
      }
    } finally {
      if (gen == _inFlightGen) {
        _inFlight = false;
      }
    }
  }

  Future<void> _runLiveWakeCheck() async {
    if (_stopped || _inFlight || _hidden) return;
    final t = _now();
    if (_lastLiveHealthAt != null &&
        t.difference(_lastLiveHealthAt!) < _kLiveHealthCooldown) {
      return;
    }
    _lastLiveHealthAt = t;

    final gen = ++_inFlightGen;
    _inFlight = true;
    var healthy = true;
    try {
      healthy = await _checkHealth(_activeUrl)
          .timeout(const Duration(seconds: 3), onTimeout: () => false);
    } catch (_) {
      if (_stopped || gen != _inFlightGen) return;
      healthy = false;
    } finally {
      if (gen == _inFlightGen) {
        _inFlight = false;
      }
    }

    if (_stopped || gen != _inFlightGen) return;

    if (!healthy) {
      _retryAttempt = 0;
      unawaited(_runFailoverProbe());
      return;
    }

    // Idle-only failback: if live on Tailscale and nothing is playing, check
    // whether LAN is back.
    final after = _now();
    if (_activeUrl == tailscaleUrl &&
        !_playbackActive &&
        (_lastIdleFailbackAt == null ||
            after.difference(_lastIdleFailbackAt!) >= _kIdleFailbackCooldown)) {
      _lastIdleFailbackAt = after;
      unawaited(_runFailoverProbe());
    }
  }

  void setConnection(FailoverConnectionStatus next) {
    if (_stopped) return;
    final prev = _connection;
    _connection = next;

    if (next == FailoverConnectionStatus.live) {
      _retryAttempt = 0;
      _clearTimer();
      _cancelInFlight();
      return;
    }

    if (next == FailoverConnectionStatus.reconnecting &&
        prev != FailoverConnectionStatus.reconnecting) {
      _retryAttempt = 0;
      _scheduleFailoverProbe(_kReconnectDebounce);
      return;
    }

    if (next == FailoverConnectionStatus.connecting &&
        prev != FailoverConnectionStatus.connecting &&
        _timer == null &&
        !_inFlight) {
      _scheduleFailoverProbe(_kConnectingStuck);
    }
  }

  void setActiveUrl(String url) {
    _activeUrl = url;
  }

  void setPlaybackActive(bool playing) {
    _playbackActive = playing;
  }

  void setHidden(bool hidden) {
    if (_stopped || _hidden == hidden) return;
    _hidden = hidden;
    if (hidden) {
      _clearTimer();
    } else {
      notifyNetworkWake();
    }
  }

  void notifyNetworkWake() {
    if (_stopped || _hidden) return;
    final t = _now();
    if (_lastWakeAt != null && t.difference(_lastWakeAt!) < _kWakeCooldown) {
      return;
    }
    _lastWakeAt = t;

    if (_connection != FailoverConnectionStatus.live) {
      _retryAttempt = 0;
      _clearTimer();
      unawaited(_runFailoverProbe());
    } else {
      unawaited(_runLiveWakeCheck());
    }
  }

  void stop() {
    _stopped = true;
    _clearTimer();
    _cancelInFlight();
  }
}
