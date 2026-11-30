import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/cache/image_cache_manager.dart';
import 'core/player/tacet_audio_handler.dart';
import 'core/state/server_connection.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Size Flutter's decoded-image RAM cache for smooth artwork grids while
  // staying well clear of iOS background Jetsam limits during audio playback.
  final imageCache = PaintingBinding.instance.imageCache;
  imageCache.maximumSize = 1000;
  imageCache.maximumSizeBytes = 100 << 20; // 100 MiB

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF09090B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  final startupResolvedUrl = await resolveStartupServerUrl(prefs);

  TacetAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: TacetAudioHandler.new,
      cacheManager: TacetImageCacheManager.instance,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.nchapman.tacet.mobile.channel.audio',
        androidNotificationChannelName: 'Tacet Playback',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
      ),
    );
  } catch (e) {
    debugPrint('AudioService.init skipped: $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        initialResolvedServerUrlProvider.overrideWithValue(startupResolvedUrl),
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const TacetApp(),
    ),
  );
}
