// "Nhập từ Excel" on "Hồ sơ thành viên": the club downloads the template (or uses its own list with
// the same headings), picks the file, checks the rows the site read and saves the ones that are
// ready. Rows whose name and birth year match a profile of the club are left out ("Đã có hồ sơ"),
// rows with a problem are shown in red. Portraits and papers are added later in each profile.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

/// Opens "Nhập hồ sơ từ Excel" for [clubId].
Future<void> showMemberImportDialog(BuildContext context, String clubId) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => MemberImportDialog(clubId: clubId));

class MemberImportDialog extends StatefulWidget {
  final String clubId;

  const MemberImportDialog({super.key, required this.clubId});

  @override
  State<MemberImportDialog> createState() => _MemberImportDialogState();
}

class _MemberImportDialogState extends State<MemberImportDialog> {
  MemberSheet? _sheet;
  String? _fileName;
  var _saving = false;
  String? _error;

  void _template(AppState state) {
    final t = memberImportTemplate(state, widget.clubId);
    downloadBytes(t.toXlsx(), '${exportFileName(['mau nhap ho so', state.clubName(widget.clubId)])}.xlsx', kXlsxMime);
  }

  Future<void> _pick(AppState state) async {
    final file = await pickFile(accept: '.xlsx', maxBytes: 5 * 1024 * 1024);
    if (file == null || !mounted) return;
    final sheet = readMemberSheet(
      file.bytes,
      existing: state.athletes.where((a) => a.clubId == widget.clubId),
      compact: state.isGuestClub(widget.clubId),
    );
    setState(() {
      _fileName = file.name;
      _sheet = sheet;
      _error = sheet.error;
    });
  }

  Future<void> _save(AppState state, List<MemberImportRow> ready) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    final (saved, failed) = await state.importAthletes([for (final r in ready) r.toAthlete(widget.clubId)]);
    if (!mounted) return;
    if (failed.isEmpty) {
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text('Đã lưu $saved hồ sơ. Thêm ảnh chân dung và giấy tờ trong từng hồ sơ.')));
      return;
    }
    final first = failed.entries.first;
    setState(() {
      _saving = false;
      // the ones saved are now "Đã có hồ sơ" when the file is read again
      _sheet = null;
      _error = 'Đã lưu $saved hồ sơ, ${failed.length} hồ sơ không lưu được '
          '(${first.key}: ${AppException.from(first.value).message}). Chọn lại tệp để xem các dòng còn lại.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sheet = _sheet;
    final rows = sheet?.rows ?? const <MemberImportRow>[];
    final ready = [for (final r in rows) if (r.ready) r];
    final existing = rows.where((r) => r.status == MemberImportStatus.existing).length;
    final invalid = rows.where((r) => r.status == MemberImportStatus.invalid).length;
    final compact = state.isGuestClub(widget.clubId);
    return AppDialog(
      key: const ValueKey('member-import-dialog'),
      title: 'Nhập hồ sơ từ Excel',
      subtitle: state.clubName(widget.clubId),
      maxWidth: 780,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          '1. Tải tệp mẫu (hoặc dùng danh sách sẵn có với các cột giống mẫu), mỗi người một dòng. '
          '2. Chọn tệp. 3. Kiểm tra các dòng web đọc được rồi bấm "Lưu". '
          '${compact ? 'Hồ sơ đơn vị ngoài liên đoàn chỉ lưu thông tin thi đấu.' : 'Ảnh chân dung và giấy tờ bổ sung sau trong từng hồ sơ.'}',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('member-import-template'),
            label: 'Tải tệp mẫu',
            icon: Icons.download_rounded,
            onPressed: () => _template(state),
          ),
          AppButton(
            key: const ValueKey('member-import-pick'),
            label: sheet == null ? 'Chọn tệp Excel' : 'Chọn tệp khác',
            icon: Icons.upload_file_rounded,
            onPressed: _saving ? null : () => _pick(state),
          ),
          if (_fileName != null) Text(_fileName!, style: AppTextStyle.small),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AppNotice(_error!, error: true, key: const ValueKey('member-import-error')),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            key: const ValueKey('member-import-summary'),
            'Đọc được ${rows.length} dòng: ${ready.length} hồ sơ mới'
            '${existing > 0 ? ', $existing đã có hồ sơ (bỏ qua)' : ''}'
            '${invalid > 0 ? ', $invalid dòng cần sửa trong tệp' : ''}.',
            style: AppTextStyle.body.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          for (final r in rows) _RowTile(r),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (sheet != null)
          AppButton(
            key: const ValueKey('member-import-save'),
            label: 'Lưu ${ready.length} hồ sơ',
            icon: Icons.save_alt_rounded,
            loading: _saving,
            onPressed: ready.isEmpty || _saving ? null : () => _save(state, ready),
          ),
      ],
    );
  }
}

/// One row read from the file: who, what was read, and its state.
class _RowTile extends StatelessWidget {
  final MemberImportRow row;

  const _RowTile(this.row);

  @override
  Widget build(BuildContext context) {
    final r = row;
    final details = [
      if (r.birthYear != null) 'Sinh ${r.birthYear}',
      ?r.gender,
      r.position == MemberPosition.other ? (r.positionOther ?? r.position.label) : r.position.label,
      ?r.beltRank,
      if (r.beltCertificateNo != null) 'Số CN ${r.beltCertificateNo}',
      if (r.federationCertNo != null) 'GCN LĐ ${r.federationCertNo}',
      ?r.phone,
    ].join(' · ');
    final (label, red) = switch (r.status) {
      MemberImportStatus.ready => ('Mới', false),
      MemberImportStatus.existing => ('Đã có hồ sơ', false),
      MemberImportStatus.invalid => ('Cần sửa', true),
    };
    final lines = [...r.problems, ...r.notes];
    return Container(
      key: ValueKey('member-import-row:${r.row}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: r.status == MemberImportStatus.invalid ? UIColor.redSoft : (r.ready ? UIColor.white : UIColor.surfaceSoft),
        border: Border.all(color: r.status == MemberImportStatus.invalid ? UIColor.redLine : UIColor.line),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 54, child: Text('Dòng ${r.row}', style: AppTextStyle.small)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.fullName.isEmpty ? '(không có tên)' : r.fullName, style: AppTextStyle.body.copyWith(fontWeight: FontWeight.w600)),
            if (details.isNotEmpty) Text(details, style: AppTextStyle.small),
            for (final l in lines)
              Text(l, style: AppTextStyle.small.copyWith(color: r.problems.contains(l) ? UIColor.redText : UIColor.textMuted)),
          ]),
        ),
        const SizedBox(width: 8),
        r.status == MemberImportStatus.existing
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(20)),
                child: Text(label, style: AppTextStyle.pill.copyWith(color: UIColor.textMuted)),
              )
            : AppPill(label, red: red),
      ]),
    );
  }
}
