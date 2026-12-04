import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialApp, ThemeData, ThemeMode;

import 'core/router/app_router.dart';
import 'core/theme/tacet_theme.dart';
import 'core/theme/tacet_tokens.dart';

class TacetApp extends ConsumerWidget {
  const TacetApp({super.key});

  static final ThemeData _darkTheme = TacetTheme.dark();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return TacetMixScope(
      child: MaterialApp.router(
        title: 'Tacet',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        darkTheme: _darkTheme,
        theme: _darkTheme,
        routerConfig: router,
      ),
    );
  }
}
