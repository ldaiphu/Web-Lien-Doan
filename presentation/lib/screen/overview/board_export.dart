import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Columns the board list can be exported with (STT and name are always printed).
enum BoardExportField {
  title('Chức vụ', 22),
  birthYear('Năm sinh', 9, center: true),
  ethnicity('Dân tộc', 10),
  religion('Tôn giáo', 10),
  hometown('Quê quán', 18),
  residence('Thường trú / tạm trú', 24),
  education('Trình độ văn hóa', 12),
  occupation('Nghề nghiệp', 18),
  workplace('Nơi công tác', 22),
  qualification('Trình độ chuyên môn', 24),
  phone('Điện thoại', 14);

  final String label;
  final double width;
  final bool center;

  const BoardExportField(this.label, this.width, {this.center = false});

  Object? of(BoardMember m) => switch (this) {
        title => m.titleLabel ?? '',
        birthYear => m.birthYear ?? '',
        ethnicity => m.ethnicity ?? '',
        religion => m.religion ?? '',
        hometown => m.hometown ?? '',
        residence => m.residence ?? '',
        education => m.education ?? '',
        occupation => m.occupation ?? '',
        workplace => m.workplace ?? '',
        qualification => m.qualification ?? '',
        phone => m.phone ?? '',
      };
}

/// Board members in the order of the overview page: by group, then rank, display order, name.
List<BoardMember> boardInOrder(List<BoardMember> board) => [...board]..sort((a, b) {
    final g = a.group.index.compareTo(b.group.index);
    if (g != 0) return g;
    final ra = a.rank?.index ?? 99, rb = b.rank?.index ?? 99;
    if (ra != rb) return ra.compareTo(rb);
    if (a.sortOrder != b.sortOrder) return a.sortOrder.compareTo(b.sortOrder);
    return compareVi(a.fullName, b.fullName);
  });

ExportTable boardExport(List<BoardMember> board, Set<BoardExportField> fields) {
  final chosen = [for (final f in BoardExportField.values) if (fields.contains(f)) f];
  final list = boardInOrder(board);
  return ExportTable(
    title: 'Danh sách Ban chấp hành Liên đoàn Karate tỉnh Lâm Đồng',
    subtitle: 'Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 24),
      for (final f in chosen) ExportColumn(f.label, width: f.width, center: f.center),
    ],
    rows: [
      for (final (i, m) in list.indexed) [i + 1, m.fullName, for (final f in chosen) f.of(m)],
    ],
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Masters, tổng thư ký and kế toán (who see the whole board): pick the columns, then Excel / Word / PDF.
Future<void> showBoardExportDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _BoardExportDialog());

class _BoardExportDialog extends StatefulWidget {
  const _BoardExportDialog();

  @override
  State<_BoardExportDialog> createState() => _BoardExportDialogState();
}

class _BoardExportDialogState extends State<_BoardExportDialog> {
  final _fields = {...BoardExportField.values};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = _fields.length == BoardExportField.values.length;
    return AppDialog(
      title: 'Xuất danh sách Ban chấp hành',
      subtitle: 'Chọn các trường thông tin cần có trong file (STT và họ tên luôn có).',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => all ? _fields.clear() : _fields.addAll(BoardExportField.values)),
            child: Text(all ? 'Bỏ chọn tất cả' : 'Chọn tất cả', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
          ),
        ),
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth >= 420 ? (box.maxWidth - 8) / 2 : box.maxWidth;
          return Wrap(spacing: 8, children: [
            for (final f in BoardExportField.values)
              SizedBox(
                width: w,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: UIColor.red,
                  value: _fields.contains(f),
                  title: Text(f.label, style: AppTextStyle.body),
                  onChanged: (v) => setState(() => v == true ? _fields.add(f) : _fields.remove(f)),
                ),
              ),
          ]);
        }),
        const SizedBox(height: 6),
        Text('${state.board.length} thành viên Ban chấp hành.', style: AppTextStyle.small),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        for (final f in ExportFormat.values)
          AppButton(
            label: f.label,
            icon: f.icon,
            onPressed: () => showExportPreview(
              context,
              table: boardExport(state.board, _fields),
              fileName: exportFileName(['danh sach ban chap hanh']),
              initial: f,
            ),
          ),
      ],
    );
  }
}
