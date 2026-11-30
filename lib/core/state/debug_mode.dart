import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'server_connection.dart';

const kDebugModePrefKey = 'tacet.debugMode';

/// Persisted Developer Mode flag mirroring `web/src/lib/debugMode.ts`.
class DebugModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(kDebugModePrefKey) ?? false;
  }

  void setEnabled(bool enabled) {
    if (state == enabled) return;
    state = enabled;
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(
      prefs.setBool(kDebugModePrefKey, enabled).catchError((_) => false),
    );
  }
}

final debugModeProvider = NotifierProvider<DebugModeNotifier, bool>(
  DebugModeNotifier.new,
);
