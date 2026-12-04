import 'package:flutter/widgets.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/core/theme/tacet_tokens.dart';

/// A route and an overlay, with no Material ancestors or localizations.
class SelectorTestApp extends StatelessWidget {
  const SelectorTestApp({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TacetMixScope(
    child: WidgetsApp(
      color: TacetColors.background,
      textStyle: const TextStyle(color: TacetColors.foreground, fontSize: 14),
      home: Align(alignment: Alignment.topLeft, child: child),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
    ),
  );
}
