import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/download.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Excel" + "Word" download buttons for one list.
class ExportButtons extends StatelessWidget {
  final ExportTable Function() table;

  /// File name without extension.
  final String fileName;

  const ExportButtons({super.key, required this.table, required this.fileName});

  void _download(BuildContext context, bool excel) {
    final t = table();
    if (t.rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Danh sách đang trống, chưa có gì để xuất.')));
      return;
    }
    excel
        ? downloadBytes(t.toXlsx(), '$fileName.xlsx', kXlsxMime)
        : downloadBytes(t.toDocx(), '$fileName.docx', kDocxMime);
  }

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        AppOutlineButton(
          label: 'Excel',
          icon: Icons.table_chart_outlined,
          compact: true,
          onPressed: () => _download(context, true),
        ),
        AppOutlineButton(
          label: 'Word',
          icon: Icons.description_outlined,
          compact: true,
          onPressed: () => _download(context, false),
        ),
      ]);
}
