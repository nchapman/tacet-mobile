import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/server_connection.dart';
import '../storage/secure_store.dart';

const kMobilePlayerIdPrefKey = 'tacet.mobilePlayerId';
const kMobilePlayerTokenPrefKey = 'tacet.mobilePlayerToken';
const kMobilePlayerTokenKey = 'tacet.mobilePlayerToken.secure';

String playerTokenKey(String primaryBaseUrl) =>
    '$kMobilePlayerTokenKey.${Uri.encodeComponent(primaryBaseUrl)}';

final playerCredentialsProvider = Provider<PlayerCredentials>(
  (ref) => PlayerCredentials(
    ref.watch(secureStorageProvider),
    ref.watch(sharedPreferencesProvider),
  ),
);

/// Serializes keychain operations so a slow registration write cannot land
/// after disable deletes its token. Operations keep their original server key.
class PlayerCredentials {
  PlayerCredentials(this._store, SharedPreferences prefs) {
    // The old values have no recorded issuer. Forget rather than reusing
    // another server's identity or bearer. This also runs for disabled players.
    unawaited(
      _ordered<void>(() async {
        for (final key in [kMobilePlayerTokenPrefKey, kMobilePlayerIdPrefKey]) {
          if (prefs.containsKey(key)) await prefs.remove(key);
        }
        await _store.delete(kMobilePlayerTokenKey);
      }, null),
    );
  }
  final SecureStore _store;
  Future<void> _tail = Future.value();

  Future<T> _ordered<T>(Future<T> Function() operation, T fallback) {
    final result = _tail.then((_) async {
      try {
        return await operation();
      } catch (error) {
        debugPrint('[player] credential storage unavailable: $error');
        return fallback;
      }
    });
    _tail = result.then((_) {});
    return result;
  }

  Future<String?> load(String server) =>
      _ordered(() => _store.read(playerTokenKey(server)), null);

  Future<void> save(String server, String token) =>
      _ordered<void>(() => _store.write(playerTokenKey(server), token), null);

  Future<void> delete(String server) =>
      _ordered<void>(() => _store.delete(playerTokenKey(server)), null);
}
