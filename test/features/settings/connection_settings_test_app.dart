import 'package:flutter/widgets.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';

class ConnectionSettingsTestApp extends StatelessWidget {
  const ConnectionSettingsTestApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) => TacetMixScope(
    child: WidgetsApp(
      color: TacetColors.background,
      home: home,
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
    ),
  );
}
