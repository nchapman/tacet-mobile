// On-device check for the player token's secure storage, since the unit tests
// only exercise the in-memory seam:
//
//     mise exec -- flutter drive --driver=test_driver/integration_test.dart \
//       --target=integration_test/local_player_token_test.dart -d <device id>
//
// Needs a Tacet server reachable at QA_SERVER (default http://127.0.0.1:4320).
// Registers this device as a player and unregisters it again at the end.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tacet_mobile/core/api/tacet_client.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';
import 'package:tacet_mobile/core/player/player_credentials.dart';
import 'package:tacet_mobile/core/state/server_connection.dart';
import 'package:tacet_mobile/core/state/tacet_session.dart';

const _serverUrl = String.fromEnvironment(
  'QA_SERVER',
  defaultValue: 'http://127.0.0.1:4320',
);

/// Keeps the test off the server-wide SSE stream; only the player is under test.
class _IdleSession extends TacetSessionNotifier {
  @override
  TacetSessionState build() => const TacetSessionState(connected: true);
}

Future<LocalPlayerState> _waitForStatus(
  ProviderContainer container,
  LocalPlayerStatus status, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  var state = container.read(localPlayerProvider);
  while (state.status != status && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    state = container.read(localPlayerProvider);
  }
  return state;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('player token round-trips through the Keychain', (_) async {
    final prefs = await SharedPreferences.getInstance();
    final wasEnabled = prefs.getBool(kMobilePlayerEnabledPrefKey);
    const keychain = FlutterSecureStorage();
    final tokenKey = playerTokenKey(normalizeServerUrl(_serverUrl));
    // Runs even when an expectation fails: a registered device left behind
    // would linger on the QA server as a phantom player.
    addTearDown(() async {
      await keychain.delete(key: tokenKey);
      if (wasEnabled == null) {
        await prefs.remove(kMobilePlayerEnabledPrefKey);
      } else {
        await prefs.setBool(kMobilePlayerEnabledPrefKey, wasEnabled);
      }
    });

    await prefs.setString(kServerUrlPrefKey, _serverUrl);
    await prefs.remove(kMobilePlayerTokenPrefKey);
    await prefs.setBool(kMobilePlayerEnabledPrefKey, false);
    await keychain.delete(key: tokenKey);

    final containers = <ProviderContainer>[];
    addTearDown(() async {
      for (final c in containers) {
        await c.read(localPlayerProvider.notifier).disable();
        c.dispose();
      }
    });

    ProviderContainer newContainer() {
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tacetSessionProvider.overrideWith(_IdleSession.new),
        ],
      );
      containers.add(c);
      return c;
    }

    // First launch: registration stores the issued token in the Keychain and
    // nothing in plain preferences.
    final first = newContainer();
    await first.read(localPlayerProvider.notifier).enable();
    final launched = await _waitForStatus(first, LocalPlayerStatus.connected);
    expect(
      launched.status,
      LocalPlayerStatus.connected,
      reason: '${launched.error}',
    );
    final stored = await keychain.read(key: tokenKey);
    expect(stored, isNotEmpty);
    expect(prefs.getString(kMobilePlayerTokenPrefKey), isNull);

    // "Restart": a fresh container finds no token in memory, so it can only
    // re-register with the Keychain copy — and gets its old zone back.
    containers.remove(first);
    first.dispose();
    final second = newContainer();
    await second.read(localPlayerProvider.notifier).enable();
    final relaunched = await _waitForStatus(
      second,
      LocalPlayerStatus.connected,
    );
    expect(
      relaunched.status,
      LocalPlayerStatus.connected,
      reason: '${relaunched.error}',
    );
    expect(relaunched.zoneId, launched.zoneId);

    await second.read(localPlayerProvider.notifier).disable();
    expect(await keychain.read(key: tokenKey), isNull);
  });
}
