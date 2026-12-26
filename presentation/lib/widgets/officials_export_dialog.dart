import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Xuất danh sách cán bộ CLB" with chosen positions and columns (brief "điều chỉnh lần 5"), from
/// "Hồ sơ thành viên" and the admin tab "CLB & tài khoản". Staff pick the club (or all clubs); a
/// club account exports its own club.
Future<void> showOfficialsExportDialog(BuildContext context, {String? clubId}) => showDialog(
      context: context,
      builder: (_) => _OfficialsExportDialog(clubId: clubId),
    );

class _OfficialsExportDialog extends StatefulWidget {
  final String? clubId;

  const _OfficialsExportDialog({this.clubId});

  @override
  State<_OfficialsExportDialog> createState() => _OfficialsExportDialogState();
}

class _OfficialsExportDialogState extends State<_OfficialsExportDialog> {
  late String? _clubId = widget.clubId;
  final _positions = {MemberPosition.clubHead, MemberPosition.coach, MemberPosition.assistant};
  final _fields = OfficialExportField.defaults;

  Widget _chip(String key, String label, bool on, ValueChanged<bool> onSelected) => FilterChip(
        key: ValueKey(key),
        label: Text(label),
        labelStyle: on ? AppTextStyle.label.copyWith(color: UIColor.white) : AppTextStyle.label,
        selected: on,
        showCheckmark: false,
        selectedColor: UIColor.red,
        backgroundColor: UIColor.white,
        side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
        visualDensity: VisualDensity.compact,
        onSelected: (v) => setState(() => onSelected(v)),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // a club account only has its own club
    final clubId = state.isStaff ? _clubId : state.session.club?.clubId;
    final count = clubOfficials(state, clubId: clubId, positions: _positions).length;
    final shown = [
      for (final f in OfficialExportField.values)
        // one club's list names the club in its heading, so it has no club column
        if (f != OfficialExportField.club || clubId == null) f,
    ];
    final all = shown.every(_fields.contains);
    return AppDialog(
      title: 'Xuất danh sách cán bộ CLB',
      subtitle: 'Chọn chức vụ và các cột cần xuất; STT và họ tên luôn có.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (state.isStaff) ...[
          AppDropdown<String?>(
            label: 'Câu lạc bộ',
            value: _clubId,
            items: [(null, 'Tất cả câu lạc bộ'), for (final c in state.pickableClubs(keep: _clubId)) (c.id, c.label)],
            onChanged: (v) => setState(() => _clubId = v),
          ),
          const SizedBox(height: 14),
        ],
        AppField(
          label: 'Chức vụ',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in kClubOfficialPositions)
              _chip('officials-position:${p.value}', p.label, _positions.contains(p),
                  (on) => on ? _positions.add(p) : _positions.remove(p)),
          ]),
        ),
        const SizedBox(height: 14),
        AppField(
          label: 'Cột trong file',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in shown)
              _chip('officials-field:${f.name}', f.label, _fields.contains(f), (on) => on ? _fields.add(f) : _fields.remove(f)),
          ]),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('officials-all-fields'),
            label: all ? 'Chỉ các cột cơ bản' : 'Chọn tất cả các cột',
            icon: all ? Icons.filter_list_rounded : Icons.select_all_rounded,
            compact: true,
            onPressed: () => setState(() {
              _fields.clear();
              _fields.addAll(all ? OfficialExportField.defaults : OfficialExportField.values);
            }),
          ),
        ),
        const SizedBox(height: 10),
        Text('$count cán bộ', style: AppTextStyle.meta),
        const SizedBox(height: 10),
        if (_positions.isEmpty)
          Text('Chọn ít nhất một chức vụ.', style: AppTextStyle.small)
        else
          ExportButtons(
            key: const ValueKey('officials-export-buttons'),
            table: () => clubOfficialsExport(state, clubId: clubId, positions: _positions, fields: _fields),
            fileName: exportFileName(['danh sach can bo clb', clubId == null ? 'tat ca clb' : state.clubName(clubId)]),
          ),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
