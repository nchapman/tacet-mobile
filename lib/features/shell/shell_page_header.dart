import 'package:flutter/widgets.dart';

import '../../shared/widgets/page_header.dart';
import 'zone_picker_sheet.dart';

/// [PageHeader] for shell pages: wires the phones-only speaker button to the
/// output-zone picker.
class ShellPageHeader extends StatelessWidget {
  const ShellPageHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
    this.bottom,
    this.showDivider = true,
  });

  final String title;
  final String? count;
  final Widget? trailing;
  final Widget? bottom;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => PageHeader(
    title: title,
    count: count,
    trailing: trailing,
    bottom: bottom,
    showDivider: showDivider,
    onPickZone: () => showZonePickerSheet(context),
  );
}
