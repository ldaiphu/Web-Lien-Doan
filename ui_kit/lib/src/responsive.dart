import 'package:flutter/material.dart';

/// From this width up: fixed sidebar on the left; below it an app bar + drawer.
const double kWideBreakpoint = 900;

/// Below this width: single-column forms and card lists instead of tables.
const double kPhoneBreakpoint = 700;

/// Max content width on large screens.
const double kContentMaxWidth = 1500;

/// Horizontal gutter on phones.
const double kGutter = 16;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideBreakpoint;

bool isPhone(BuildContext context) => MediaQuery.sizeOf(context).width < kPhoneBreakpoint;

/// Responsive horizontal padding for the main content area.
double contentPadding(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w < kPhoneBreakpoint) return kGutter;
  return (w * 0.035).clamp(20, 58).toDouble();
}

/// Lays [children] out in rows of [columns] equal-width, equal-height cells.
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  final double spacing;

  const ResponsiveGrid({super.key, required this.children, required this.columns, this.spacing = 15});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final end = (i + columns).clamp(0, children.length);
      final slice = children.sublist(i, end);
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var j = 0; j < columns; j++) ...[
            if (j > 0) SizedBox(width: spacing),
            Expanded(child: j < slice.length ? slice[j] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) SizedBox(height: spacing), rows[i]],
    ]);
  }
}
