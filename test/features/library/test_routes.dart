import 'package:flutter/widgets.dart';

/// Hosts feature pages and their overlay routes without platform transitions.
PageRoute<T> featureTestRoute<T>(
  RouteSettings settings,
  WidgetBuilder builder,
) => PageRouteBuilder<T>(
  settings: settings,
  pageBuilder: (context, _, _) => builder(context),
);
