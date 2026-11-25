import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/tacet_theme.dart';
import 'core/theme/tacet_tokens.dart';

class TacetApp extends ConsumerWidget {
  const TacetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final darkTheme = TacetTheme.dark();
    return TacetMixScope(
      child: MaterialApp.router(
        title: 'Tacet',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        darkTheme: darkTheme,
        theme: darkTheme,
        routerConfig: router,
      ),
    );
  }
}
