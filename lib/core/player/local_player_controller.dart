import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../api/models.dart';
import '../api/sse_client.dart';
import '../api/tacet_client.dart';
import '../state/server_connection.dart';
import '../state/tacet_session.dart';
import '../storage/secure_store.dart';
import 'local_audio_engine.dart';
import 'tacet_audio_handler.dart';

const kMobilePlayerIdPrefKey = 'tacet.mobilePlayerId';

/// Legacy location of the player token (plain preferences); only read to migrate.
const kMobilePlayerTokenPrefKey = 'tacet.mobilePlayerToken';

/// Secure-storage key for the on-device player's bearer token.
const kMobilePlayerTokenKey = 'tacet.mobilePlayerToken.secure';
const kMobilePlayerEnabledPrefKey = 'tacet.mobilePlayerEnabled';
const kMobilePlayerNamePrefKey = 'tacet.mobilePlayerName';

enum LocalPlayerStatus { disabled, connecting, connected, reconnecting, error }

class LocalPlayerState {
  const LocalPlayerState({
    required this.enabled,
    required this.status,
    required this.name,
    this.zoneId,
    this.error,
  });

  final bool enabled;
  final LocalPlayerStatus status;
  final String name;
  final String? zoneId;
  final String? error;

  LocalPlayerState copyWith({
    bool? enabled,
    LocalPlayerStatus? status,
    String? name,
    String? zoneId,
    bool clearZoneId = false,
    String? error,
    bool clearError = false,
  }) {
    return LocalPlayerState(
      enabled: enabled ?? this.enabled,
      status: status ?? this.status,
      name: name ?? this.name,
      zoneId: clearZoneId ? null : (zoneId ?? this.zoneId),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final localPlayerProvider =
    NotifierProvider<LocalPlayerNotifier, LocalPlayerState>(
      LocalPlayerNotifier.new,
    );

/// [baseMs] with ±20% jitter, so clients that lost the server together do
/// not retry in lockstep.
int jitteredBackoff(int baseMs, {Random? random}) {
  final range = (baseMs * 0.2).round();
  if (range == 0) return baseMs;
  return baseMs + (random ?? Random()).nextInt(2 * range + 1) - range;
}

class LocalPlayerNotifier extends Notifier<LocalPlayerState> {
  /// Re-registration backoff: quick retries ride out a server restart, the
  /// 30 s ceiling keeps a hidden, idle app from hammering a down server.
  static const _backoffMs = <int>[500, 1000, 2000, 4000, 8000, 16000, 30000];
  static final _jitter = Random();
  static const _uuid = Uuid();

  SseConnection? _commandSse;
  LocalAudioEngine? _engine;
  TacetAudioHandler? _audioHandler;
  Timer? _reconnectTimer;
  String? _activeZoneId;
  String? _token;
  int _generation = 0;
  int _reconnectAttempt = 0;
  bool _appHidden = false;

  /// Set while a reconnect was due but deferred because the app is hidden and
  /// nothing is playing; showing the app again reconnects immediately.
  bool _reconnectPaused = false;
  bool _pendingSelectAfterConnect = false;
  final List<Completer<String?>> _connectWaiters = [];

  void _resolveConnectWaiters(String? zoneId) {
    if (_connectWaiters.isEmpty) return;
    final pending = List<Completer<String?>>.of(_connectWaiters);
    _connectWaiters.clear();
    for (final c in pending) {
      if (!c.isCompleted) c.complete(zoneId);
    }
  }

  /// iPads report [TargetPlatform.iOS] too; the view's shortest side tells
  /// them apart (every iPad, mini included, is 600pt+ wide in portrait;
  /// the largest iPhone is 430pt).
  static bool get _isIosTablet {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return false;
    final view = views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    return size.shortestSide >= 600;
  }

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  String _defaultDeviceName() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return _isIosTablet ? 'This iPad' : 'This iPhone';
      case TargetPlatform.android:
        return 'This Android';
      default:
        return 'This Device';
    }
  }

  String _deviceModel() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'Tacet Mobile (iOS)';
      case TargetPlatform.android:
        return 'Tacet Mobile (Android)';
      default:
        return 'Tacet Mobile';
    }
  }

  String _deviceManufacturer() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'Apple';
      case TargetPlatform.android:
        return 'Android';
      default:
        return 'Tacet';
    }
  }

  List<String> _supportedCodecs() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return const [
        'audio/flac',
        'audio/mpeg',
        'audio/mp4',
        'audio/aac',
        'audio/wav',
        'audio/ogg',
      ];
    }
    return const [
      'audio/flac',
      'audio/mpeg',
      'audio/mp4',
      'audio/aac',
      'audio/wav',
      'audio/x-aiff',
    ];
  }

  String _loadOrCreatePlayerId() {
    final existing = _prefs.getString(kMobilePlayerIdPrefKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = _uuid.v4().replaceAll('-', '').substring(0, 12);
    unawaited(_prefs.setString(kMobilePlayerIdPrefKey, generated));
    return generated;
  }

  String _rotatePlayerId() {
    final generated = _uuid.v4().replaceAll('-', '').substring(0, 12);
    unawaited(_prefs.setString(kMobilePlayerIdPrefKey, generated));
    unawaited(_deleteToken());
    _token = null;
    return generated;
  }

  SecureStore get _secureStore => ref.read(secureStorageProvider);

  /// The player token from secure storage, moving any token that predates it
  /// out of plain preferences on first read. Storage is best-effort: a
  /// Keychain/Keystore error (e.g. after a device restore) logs and registers
  /// afresh rather than stranding the player — the plugin wipes a corrupt
  /// entry on error, so the next launch succeeds.
  Future<String?> _loadToken() async {
    // Captured before the first await: the provider may be disposed while
    // storage is in flight, and `ref` must not be touched after that.
    final prefs = _prefs;
    try {
      final stored = await _secureStore.read(kMobilePlayerTokenKey);
      if (stored != null && stored.isNotEmpty) return stored;
      final legacy = prefs.getString(kMobilePlayerTokenPrefKey);
      if (legacy == null || legacy.isEmpty) return null;
      await _secureStore.write(kMobilePlayerTokenKey, legacy);
      await prefs.remove(kMobilePlayerTokenPrefKey);
      return legacy;
    } catch (e) {
      _warnStorage('reading the player token', e);
      return prefs.getString(kMobilePlayerTokenPrefKey);
    }
  }

  Future<void> _saveToken(String token) async {
    try {
      await _secureStore.write(kMobilePlayerTokenKey, token);
    } catch (e) {
      // The token still lives in memory for this session; the next launch
      // simply registers again.
      _warnStorage('saving the player token', e);
    }
  }

  Future<void> _deleteToken() async {
    try {
      await _secureStore.delete(kMobilePlayerTokenKey);
    } catch (e) {
      _warnStorage('deleting the player token', e);
    }
    await _prefs.remove(kMobilePlayerTokenPrefKey);
  }

  void _warnStorage(String action, Object error) {
    debugPrint('[player] secure storage failed while $action: $error');
  }

  @override
  LocalPlayerState build() {
    final client = ref.watch(tacetClientProvider);
    final prefs = ref.watch(sharedPreferencesProvider);
    final enabled = prefs.getBool(kMobilePlayerEnabledPrefKey) ?? true;
    final savedName = prefs.getString(kMobilePlayerNamePrefKey);
    final name = (savedName != null && savedName.trim().isNotEmpty)
        ? savedName.trim()
        : _defaultDeviceName();

    ref.onDispose(_teardown);

    // Whenever the server snapshot is loaded and no active zone is selected
    // (initial boot, or a previously selected remote zone went offline),
    // automatically default to THIS phone rather than leaving the user with
    // no output zone or falling back to an arbitrary network speaker.
    ref.listen<(bool, bool)>(
      tacetSessionProvider.select((s) => (s.hasSnapshot, s.activeZone != null)),
      (prev, next) {
        final (hasSnapshot, hasActiveZone) = next;
        if (hasSnapshot &&
            !hasActiveZone &&
            state.status == LocalPlayerStatus.connected &&
            state.zoneId != null) {
          unawaited(
            ref.read(tacetSessionProvider.notifier).selectZone(state.zoneId!),
          );
        }
      },
    );

    if (client != null && enabled) {
      Future.microtask(() {
        if (!ref.mounted) return;
        _connect(client);
      });
      return LocalPlayerState(
        enabled: true,
        status: LocalPlayerStatus.connecting,
        name: name,
      );
    }

    return LocalPlayerState(
      enabled: enabled,
      status: LocalPlayerStatus.disabled,
      name: name,
    );
  }

  /// Ensures this device is registered and connected as a player zone,
  /// enabling it if needed, and returns its `zoneId` (or `null` if the server
  /// cannot be reached within [timeout]).
  Future<String?> ensureConnected({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    if (!ref.mounted) return null;
    if (state.status == LocalPlayerStatus.connected && state.zoneId != null) {
      return state.zoneId;
    }
    final client = ref.read(tacetClientProvider);
    if (client == null) return null;

    final waiter = Completer<String?>();
    _connectWaiters.add(waiter);

    if (!state.enabled ||
        state.status == LocalPlayerStatus.disabled ||
        state.status == LocalPlayerStatus.error) {
      unawaited(enable(selectAfter: true));
    } else if (_commandSse == null &&
        state.status != LocalPlayerStatus.connecting) {
      unawaited(_connect(client));
    }

    try {
      return await waiter.future.timeout(timeout, onTimeout: () => null);
    } finally {
      _connectWaiters.remove(waiter);
    }
  }

  Future<void> enable({bool selectAfter = false}) async {
    await _prefs.setBool(kMobilePlayerEnabledPrefKey, true);
    if (!ref.mounted) return;
    _pendingSelectAfterConnect = selectAfter;
    final client = ref.read(tacetClientProvider);
    if (client == null) {
      state = state.copyWith(
        enabled: true,
        status: LocalPlayerStatus.disabled,
        clearError: true,
      );
      return;
    }

    if (state.status == LocalPlayerStatus.connected && state.zoneId != null) {
      if (selectAfter) {
        await ref.read(tacetSessionProvider.notifier).selectZone(state.zoneId!);
      }
      return;
    }

    state = state.copyWith(
      enabled: true,
      status: LocalPlayerStatus.connecting,
      clearError: true,
    );
    await _connect(client);
  }

  /// Re-establishes the on-device player's command SSE stream after the app
  /// returns from background suspension.
  void resync() {
    if (!ref.mounted || !state.enabled) return;
    final client = ref.read(tacetClientProvider);
    if (client == null) return;
    if (_commandSse != null) {
      _commandSse!.reconnect();
      return;
    }
    if (state.status != LocalPlayerStatus.connecting) {
      state = state.copyWith(
        status: LocalPlayerStatus.reconnecting,
        clearError: true,
      );
      unawaited(_connect(client));
    }
  }

  Future<void> disable() async {
    await _prefs.setBool(kMobilePlayerEnabledPrefKey, false);
    if (!ref.mounted) return;
    final client = ref.read(tacetClientProvider);
    final zoneId = state.zoneId;
    final token = _token;

    _generation++;
    _pendingSelectAfterConnect = false;
    await _stopConnectionAndAudio();

    if (client != null && zoneId != null && token != null && token.isNotEmpty) {
      try {
        await client.unregisterPlayer(zoneId, token);
      } catch (_) {}
    }

    await _deleteToken();
    _token = null;
    if (!ref.mounted) return;

    if (zoneId != null &&
        ref.read(tacetSessionProvider).selectedZoneId == zoneId) {
      unawaited(ref.read(tacetSessionProvider.notifier).clearSelectedZone());
    }

    state = state.copyWith(
      enabled: false,
      status: LocalPlayerStatus.disabled,
      clearZoneId: true,
      clearError: true,
    );
  }

  Future<void> rename(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    await _prefs.setString(kMobilePlayerNamePrefKey, trimmed);
    if (!ref.mounted) return;
    state = state.copyWith(name: trimmed);

    final client = ref.read(tacetClientProvider);
    final zoneId = state.zoneId;
    final token = _token;
    if (client != null && zoneId != null && token != null && token.isNotEmpty) {
      try {
        await client.updatePlayer(zoneId, token, name: trimmed);
      } catch (_) {}
    }
  }

  Future<void> _connect(TacetClient client) async {
    if (!ref.mounted) return;
    final gen = ++_generation;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _commandSse?.close();
    _commandSse = null;

    var playerId = _loadOrCreatePlayerId();
    final existingToken = _token ?? await _loadToken();
    if (!ref.mounted || gen != _generation) return;

    PlayerRegistration registration;
    try {
      registration = await client.registerPlayer(
        playerId: playerId,
        name: state.name,
        model: _deviceModel(),
        manufacturer: _deviceManufacturer(),
        codecs: _supportedCodecs(),
        existingToken: existingToken,
      );
    } on TacetApiException catch (e) {
      if (gen != _generation) return;
      if (e.status == 401) {
        // Server holds this playerId with a different token — rotate and retry.
        playerId = _rotatePlayerId();
        try {
          registration = await client.registerPlayer(
            playerId: playerId,
            name: state.name,
            model: _deviceModel(),
            manufacturer: _deviceManufacturer(),
            codecs: _supportedCodecs(),
          );
        } catch (retryErr) {
          if (gen != _generation) return;
          _scheduleReconnect(client, retryErr.toString());
          return;
        }
      } else {
        _scheduleReconnect(client, e.message);
        return;
      }
    } catch (e) {
      if (gen != _generation) return;
      _scheduleReconnect(client, e.toString());
      return;
    }

    if (gen != _generation) return;

    _activeZoneId = registration.zoneId;
    _token = registration.token;
    await _saveToken(registration.token);

    final zoneId = registration.zoneId;
    final token = registration.token;

    final audioHandler = ref.read(audioHandlerProvider);
    _audioHandler = audioHandler;
    _engine ??= ref.read(localAudioEngineFactoryProvider)(
      resolveUrl: client.resolveUrl,
      audioHandler: audioHandler,
      onReportState: (report) {
        final zid = _activeZoneId;
        final tok = _token;
        if (zid == null || tok == null || tok.isEmpty) {
          return Future<void>.value();
        }
        return client.reportPlayerState(zid, tok, report);
      },
    );

    audioHandler?.bindTransport(
      onPlay: () async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).transport(TransportAction.play);
        }
      },
      onPause: () async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).transport(TransportAction.pause);
        }
      },
      onStop: () async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).transport(TransportAction.stop);
        }
      },
      onSkipToNext: () async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).transport(TransportAction.next);
        }
      },
      onSkipToPrevious: () async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).transport(TransportAction.prev);
        }
      },
      onSeek: (position) async {
        final zid = _activeZoneId;
        if (zid != null) {
          await client.zone(zid).seek(position.inMilliseconds / 1000.0);
        }
      },
    );

    state = state.copyWith(
      zoneId: zoneId,
      status: LocalPlayerStatus.connecting,
      clearError: true,
    );

    _commandSse = client.connectPlayerCommands(
      zoneId: zoneId,
      token: token,
      onConnected: () {
        if (!ref.mounted || gen != _generation) return;
        _reconnectAttempt = 0;
        state = state.copyWith(
          zoneId: zoneId,
          status: LocalPlayerStatus.connected,
          clearError: true,
        );
        _resolveConnectWaiters(zoneId);
        // Always default to THIS device when no explicit zone is saved or when
        // the server snapshot confirms the saved zone is offline — never fall
        // back to an arbitrary network speaker in another room.
        final session = ref.read(tacetSessionProvider);
        final hasNoSelection = session.selectedZoneId == null;
        final savedZoneOffline =
            session.hasSnapshot && session.activeZone == null;
        if (_pendingSelectAfterConnect || hasNoSelection || savedZoneOffline) {
          _pendingSelectAfterConnect = false;
          unawaited(ref.read(tacetSessionProvider.notifier).selectZone(zoneId));
        }
      },
      onCommand: (cmd) {
        if (!ref.mounted || gen != _generation) return;
        unawaited(_engine?.handleCommand(cmd));
      },
      onReplaced: () {
        if (!ref.mounted || gen != _generation) return;
        _generation++;
        unawaited(_stopConnectionAndAudio());
        if (ref.read(tacetSessionProvider).selectedZoneId == zoneId) {
          unawaited(
            ref.read(tacetSessionProvider.notifier).clearSelectedZone(),
          );
        }
        _resolveConnectWaiters(null);
        state = state.copyWith(
          enabled: false,
          status: LocalPlayerStatus.disabled,
          clearZoneId: true,
        );
      },
      onError: (err) {
        if (!ref.mounted || gen != _generation) return;
        final msg = err.toString();
        state = state.copyWith(
          status: LocalPlayerStatus.reconnecting,
          error: msg,
        );
        // If the server restarted and forgot this player registration,
        // close the dead command stream and re-register via _connect().
        if (err is SseHttpException &&
            (err.statusCode == 401 || err.statusCode == 404)) {
          unawaited(_commandSse?.close());
          _commandSse = null;
          _scheduleReconnect(client, msg);
        } else {
          _resolveConnectWaiters(null);
        }
      },
      onDone: () {
        if (!ref.mounted || gen != _generation) return;
        _resolveConnectWaiters(null);
        _scheduleReconnect(client, state.error);
      },
    );
  }

  /// Pauses re-registration retries while the app is hidden, unless the
  /// on-device player is playing (background playback needs its command
  /// stream). Mirrors the failover probe's visibility gate in the shell.
  void setAppHidden(bool hidden) {
    if (!ref.mounted || _appHidden == hidden) return;
    _appHidden = hidden;
    if (hidden) {
      if (_engine?.playing ?? false) return;
      if (_reconnectTimer != null) {
        _reconnectTimer?.cancel();
        _reconnectTimer = null;
        _reconnectPaused = true;
      }
      return;
    }
    if (!_reconnectPaused) return;
    _reconnectPaused = false;
    final client = ref.read(tacetClientProvider);
    if (client != null && state.enabled && _commandSse == null) {
      unawaited(_connect(client));
    }
  }

  void _scheduleReconnect(TacetClient client, String? error) {
    if (!ref.mounted || !state.enabled) {
      _resolveConnectWaiters(null);
      return;
    }
    if (_reconnectAttempt > 0) {
      _resolveConnectWaiters(null);
    }
    final idx = _reconnectAttempt.clamp(0, _backoffMs.length - 1);
    final delayMs = jitteredBackoff(_backoffMs[idx], random: _jitter);
    _reconnectAttempt++;
    state = state.copyWith(
      status: LocalPlayerStatus.reconnecting,
      error: error,
    );
    _reconnectTimer?.cancel();
    if (_appHidden && !(_engine?.playing ?? false)) {
      // Background playback still needs the command stream; an idle, hidden
      // app can wait for the foreground instead of retrying on a timer.
      _reconnectPaused = true;
      return;
    }
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      if (ref.mounted &&
          state.enabled &&
          ref.read(tacetClientProvider) == client) {
        unawaited(_connect(client));
      }
    });
  }

  Future<void> _stopConnectionAndAudio() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _commandSse?.close();
    _commandSse = null;
    _audioHandler?.unbindTransport();
    await _engine?.stopAndReset();
  }

  void _teardown() {
    _generation++;
    _resolveConnectWaiters(null);
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    unawaited(_commandSse?.close());
    _commandSse = null;
    _audioHandler?.unbindTransport();
    _audioHandler = null;
    unawaited(_engine?.dispose());
    _engine = null;
  }
}
