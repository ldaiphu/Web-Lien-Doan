// "Nhập từ Excel" on "Hồ sơ thành viên": the club downloads the template (or uses its own list with
// the same headings), picks the file, checks the rows the site read and saves the ones that are
// ready, with the portraits placed on them (each can be left out). Rows whose name and birth year match
// a profile of the club are left out ("Đã có hồ sơ") and only add a portrait when that profile has none;
// rows with a problem are shown in red. Papers are added later in each profile.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// Largest file taken: a list with a photo per person is heavy.
const _maxFileBytes = 60 * 1024 * 1024;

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
  var _done = 0;

  /// Rows (their numbers) whose picture the master left out.
  final _dropped = <int>{};
  String? _error;

  void _template(AppState state) {
    final t = memberImportTemplate(state, widget.clubId);
    downloadBytes(t.toXlsx(), '${exportFileName(['mau nhap ho so', state.clubName(widget.clubId)])}.xlsx', kXlsxMime);
  }

  Future<void> _pick(AppState state) async {
    PickedFile? file;
    try {
      file = await pickFile(accept: '.xlsx', maxBytes: _maxFileBytes);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
      return;
    }
    if (file == null || !mounted) return;
    final name = file.name;
    _dropped.clear();
    final sheet = readMemberSheet(
      file.bytes,
      existing: state.athletes.where((a) => a.clubId == widget.clubId),
      compact: state.isGuestClub(widget.clubId),
    );
    setState(() {
      _fileName = name;
      _sheet = sheet;
      _error = sheet.error;
    });
  }

  Future<void> _save(AppState state, List<MemberImportRow> rows) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _done = 0;
      _error = null;
    });
    final result = await state.importAthletes(widget.clubId, rows, withoutPicture: _dropped, onProgress: (done) {
      if (mounted) setState(() => _done = done);
    });
    if (!mounted) return;
    final (:saved, :portraits, :birthDates, :failed, :noPicture) = result;
    final did = 'Đã lưu $saved hồ sơ${portraits > 0 ? ', $portraits ảnh chân dung' : ''}'
        '${birthDates > 0 ? ', bổ sung $birthDates ngày sinh' : ''}';
    if (failed.isEmpty && noPicture.isEmpty) {
      navigator.pop();
      messenger.showSnackBar(SnackBar(
        content: Text('$did. ${portraits > 0 ? 'Giấy tờ' : 'Ảnh chân dung và giấy tờ'} bổ sung trong từng hồ sơ.'),
      ));
      return;
    }
    final first = failed.entries.firstOrNull;
    setState(() {
      _saving = false;
      // the ones saved are now "Đã có hồ sơ" when the file is read again
      _sheet = null;
      _error = [
        '$did.',
        if (first != null)
          '${failed.length} dòng không lưu được (${first.key}: ${AppException.from(first.value).message}). Chọn lại tệp để xem các dòng còn lại.',
        if (noPicture.isNotEmpty)
          'Không lấy được ảnh của ${noPicture.length} người, hãy thêm ảnh trong hồ sơ: '
              '${noPicture.take(10).join(', ')}${noPicture.length > 10 ? ' ...' : ''}.',
      ].join(' ');
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sheet = _sheet;
    final rows = sheet?.rows ?? const <MemberImportRow>[];
    final ready = [for (final r in rows) if (r.ready) r];
    bool usesPicture(MemberImportRow r) => r.picture != null && !_dropped.contains(r.row);
    bool completes(MemberImportRow r) => r.addsBirthDate || (r.addsPortrait && usesPicture(r));
    final toSave = [for (final r in rows) if (r.ready || completes(r)) r];
    final added = toSave.length - ready.length;
    final pictures = toSave.where(usesPicture).length;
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
          '${compact ? 'Hồ sơ đơn vị ngoài liên đoàn chỉ lưu ảnh và thông tin thi đấu.' : 'Giấy tờ bổ sung sau trong từng hồ sơ.'}\n'
          'Năm sinh: có đủ ngày/tháng/năm (dd/mm/yyyy) thì web lưu đủ, không thì chỉ lưu năm.\n'
          'Ảnh chân dung: chèn ảnh vào cột "Ảnh chân dung", mỗi dòng một ảnh, nằm gọn trong ô. Tệp tối đa 60 MB, danh sách dài nên chia nhiều tệp.',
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
            '${existing > 0 ? ', $existing đã có hồ sơ (${added > 0 ? 'bổ sung ảnh, ngày sinh cho $added người' : 'bỏ qua'})' : ''}'
            '${invalid > 0 ? ', $invalid dòng cần sửa trong tệp' : ''}.',
            style: AppTextStyle.body.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          if (pictures > 0) ...[
            AppNotice(
              key: const ValueKey('member-import-pictures'),
              'Có $pictures ảnh chân dung sẽ được lưu. Hãy xem từng ảnh đã đúng người chưa, ảnh sai thì bấm "Bỏ ảnh".',
            ),
            const SizedBox(height: 10),
          ],
          if (sheet!.strayPictures > 0) ...[
            Text('${sheet.strayPictures} ảnh không nằm ở dòng của ai nên không dùng.',
                key: const ValueKey('member-import-stray'), style: AppTextStyle.small.copyWith(color: UIColor.redText)),
            const SizedBox(height: 10),
          ],
          PagedItems<MemberImportRow>(
            key: ObjectKey(sheet),
            id: 'member-import',
            unit: 'dòng',
            items: rows,
            perPage: 20,
            builder: (shown) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final r in shown)
                _RowTile(
                  r,
                  usesPicture: usesPicture(r),
                  onPicture: _saving ? null : () => setState(() => _dropped.contains(r.row) ? _dropped.remove(r.row) : _dropped.add(r.row)),
                ),
            ]),
          ),
          if (_saving) ...[
            const SizedBox(height: 10),
            Text('Đang lưu $_done/${toSave.length}. Giữ cửa sổ này mở đến khi xong.', style: AppTextStyle.small),
          ],
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (sheet != null)
          AppButton(
            key: const ValueKey('member-import-save'),
            label: ready.isEmpty && added > 0
                ? 'Bổ sung $added hồ sơ'
                : 'Lưu ${ready.length} hồ sơ${added > 0 ? ', bổ sung $added' : ''}',
            icon: Icons.save_alt_rounded,
            loading: _saving,
            onPressed: toSave.isEmpty || _saving ? null : () => _save(state, toSave),
          ),
      ],
    );
  }
}

/// One row read from the file: who, what was read, and its state.
class _RowTile extends StatelessWidget {
  final MemberImportRow row;

  /// The picture will be saved; [onPicture] leaves it out or takes it back.
  final bool usesPicture;
  final VoidCallback? onPicture;

  const _RowTile(this.row, {required this.usesPicture, required this.onPicture});

  @override
  Widget build(BuildContext context) {
    final r = row;
    final details = [
      if (r.birthDate != null) 'Sinh ${formatDate(r.birthDate)}' else if (r.birthYear != null) 'Sinh ${r.birthYear}',
      ?r.gender,
      r.position == MemberPosition.other ? (r.positionOther ?? r.position.label) : r.position.label,
      ?r.beltRank,
      if (r.beltCertificateNo != null) 'Số CN ${r.beltCertificateNo}',
      if (r.federationCertNo != null) 'GCN LĐ ${r.federationCertNo}',
      ?r.phone,
      if (r.parentName != null || r.parentPhone != null) 'Phụ huynh: ${[?r.parentName, ?r.parentPhone].join(' ')}',
    ].join(' · ');
    final completes = [if (r.addsPortrait && usesPicture) 'ảnh', if (r.addsBirthDate) 'ngày sinh'].join(', ');
    final (label, red) = switch (r.status) {
      MemberImportStatus.ready => ('Mới', false),
      MemberImportStatus.existing => (completes.isEmpty ? 'Đã có hồ sơ' : 'Bổ sung', false),
      MemberImportStatus.invalid => ('Cần sửa', true),
    };
    final lines = [...r.problems, if (completes.isNotEmpty) 'Bổ sung $completes cho hồ sơ đang có.', ...r.notes];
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
        if (r.picture != null && r.status != MemberImportStatus.invalid) ...[
          Column(children: [
            Opacity(
              opacity: usesPicture ? 1 : 0.3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  key: ValueKey('member-import-picture:${r.row}'),
                  width: 60,
                  height: 80,
                  child: switch (r.picture!.bytes) {
                    final bytes? => Image.memory(bytes, cacheWidth: 180, fit: BoxFit.cover, errorBuilder: (_, _, _) => const _NoPicture()),
                    null => const _NoPicture(),
                  },
                ),
              ),
            ),
            const SizedBox(height: 4),
            InkWell(
              key: ValueKey('member-import-picture-toggle:${r.row}'),
              onTap: onPicture,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(usesPicture ? 'Bỏ ảnh' : 'Dùng ảnh', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
              ),
            ),
          ]),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.fullName.isEmpty ? '(không có tên)' : r.fullName, style: AppTextStyle.body.copyWith(fontWeight: FontWeight.w600)),
            if (details.isNotEmpty) Text(details, style: AppTextStyle.small),
            for (final l in lines)
              Text(l, style: AppTextStyle.small.copyWith(color: r.problems.contains(l) ? UIColor.redText : UIColor.textMuted)),
          ]),
        ),
        const SizedBox(width: 8),
        r.status == MemberImportStatus.existing && completes.isEmpty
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

/// In place of a picture that cannot be read.
class _NoPicture extends StatelessWidget {
  const _NoPicture();

  @override
  Widget build(BuildContext context) =>
      Container(color: UIColor.iconBg, child: const Icon(Icons.broken_image_outlined, color: UIColor.textMuted));
}
