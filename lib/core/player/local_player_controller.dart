import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../api/models.dart';
import '../api/sse_client.dart';
import '../api/tacet_client.dart';
import '../state/server_connection.dart';
import '../state/tacet_session.dart';
import 'local_audio_engine.dart';
import 'tacet_audio_handler.dart';

const kMobilePlayerIdPrefKey = 'tacet.mobilePlayerId';
const kMobilePlayerTokenPrefKey = 'tacet.mobilePlayerToken';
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

class LocalPlayerNotifier extends Notifier<LocalPlayerState> {
  static const _backoffMs = <int>[500, 1000, 2000, 4000];
  static const _uuid = Uuid();

  SseConnection? _commandSse;
  LocalAudioEngine? _engine;
  TacetAudioHandler? _audioHandler;
  Timer? _reconnectTimer;
  String? _activeZoneId;
  String? _token;
  int _generation = 0;
  int _reconnectAttempt = 0;
  bool _pendingSelectAfterConnect = false;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  String _defaultDeviceName() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'This iPhone';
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
    unawaited(_prefs.remove(kMobilePlayerTokenPrefKey));
    _token = null;
    return generated;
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

    // If the local player finishes connecting before the main SSE snapshot
    // arrives, wait until hasSnapshot==true (not just connected==true) before
    // deciding whether a saved remote zone is offline and should fall back.
    ref.listen<bool>(tacetSessionProvider.select((s) => s.hasSnapshot), (
      prev,
      next,
    ) {
      if (next &&
          state.status == LocalPlayerStatus.connected &&
          state.zoneId != null &&
          ref.read(tacetSessionProvider).activeZone == null) {
        ref.read(tacetSessionProvider.notifier).selectZone(state.zoneId!);
      }
    });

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

    await _prefs.remove(kMobilePlayerTokenPrefKey);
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
    final existingToken = _token ?? _prefs.getString(kMobilePlayerTokenPrefKey);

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
    await _prefs.setString(kMobilePlayerTokenPrefKey, registration.token);

    final zoneId = registration.zoneId;
    final token = registration.token;

    final audioHandler = ref.read(audioHandlerProvider);
    _audioHandler = audioHandler;
    _engine ??= LocalAudioEngine(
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
        // Always default to THIS device when no explicit zone is saved or when
        // the server snapshot confirms the saved zone is offline — never fall
        // back to an arbitrary network speaker in another room.
        final session = ref.read(tacetSessionProvider);
        final hasNoSelection = session.selectedZoneId == null;
        final savedZoneOffline =
            session.hasSnapshot && session.activeZone == null;
        if (_pendingSelectAfterConnect || hasNoSelection || savedZoneOffline) {
          _pendingSelectAfterConnect = false;
          ref.read(tacetSessionProvider.notifier).selectZone(zoneId);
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
        state = state.copyWith(
          enabled: false,
          status: LocalPlayerStatus.disabled,
          clearZoneId: true,
        );
      },
      onError: (err) {
        if (!ref.mounted || gen != _generation) return;
        state = state.copyWith(
          status: LocalPlayerStatus.reconnecting,
          error: err.toString(),
        );
      },
      onDone: () {
        if (!ref.mounted || gen != _generation) return;
        _scheduleReconnect(client, state.error);
      },
    );
  }

  void _scheduleReconnect(TacetClient client, String? error) {
    if (!ref.mounted || !state.enabled) return;
    final idx = _reconnectAttempt.clamp(0, _backoffMs.length - 1);
    final delayMs = _backoffMs[idx];
    _reconnectAttempt++;
    state = state.copyWith(
      status: LocalPlayerStatus.reconnecting,
      error: error,
    );
    _reconnectTimer?.cancel();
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
