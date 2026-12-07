import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Excel" / "Word" / "PDF" buttons for one list: each opens the preview of that format,
/// from where the file is downloaded or printed.
class ExportButtons extends StatelessWidget {
  final ExportTable Function() table;

  /// File name without extension.
  final String fileName;

  const ExportButtons({super.key, required this.table, required this.fileName});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in ExportFormat.values)
          AppOutlineButton(
            label: f.label,
            icon: f.icon,
            compact: true,
            onPressed: () => showExportPreview(context, table: table(), fileName: fileName, initial: f),
          ),
      ]);
}
