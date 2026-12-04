import 'package:flutter/widgets.dart';
import 'package:tacet_mobile/core/theme/tacet_theme.dart';
import 'package:tacet_mobile/shared/ui/ui.dart';

class ShellTestApp extends StatelessWidget {
  const ShellTestApp({super.key, required this.body});

  final Widget body;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: TacetColors.background,
    home: TacetPage(body: body),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
  );
}
