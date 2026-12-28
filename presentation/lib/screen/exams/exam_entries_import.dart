// "Nhập danh sách từ Excel" in "Danh sách dự thi", for the Văn phòng Liên đoàn: a club that sent its
// request on paper sends its candidate list as an Excel file (or the template filled in), and the
// office reads it here, checks the rows and adds the ready ones to the exam for that club. Names and
// birth years matching one of the club's member profiles are linked to it.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

const _maxFileBytes = 5 * 1024 * 1024;

/// Opens "Nhập danh sách dự thi từ Excel" for [clubId]'s candidates in [exam].
Future<void> showExamEntriesImport(BuildContext context, BeltExam exam, String clubId) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExamEntriesImportDialog(exam: exam, clubId: clubId),
    );

/// The template: the columns the reader looks for, 40 empty rows.
ExportTable examEntryImportTemplate(AppState s, BeltExam exam, String clubId) => ExportTable(
      issuer: [kFederationName, s.clubName(clubId)],
      title: 'Danh sách đăng ký thi thăng đai (mẫu nhập)',
      subtitle: '${exam.name} · ngày thi ${formatDate(exam.examDate)}. Mỗi người một dòng, ngay dưới dòng tiêu đề. '
          'Giới tính: Nam hoặc Nữ. Đai hiện tại và Cấp đai thi: VD Đai trắng, Đai vàng, Đai xanh lá, Đai đen (Huyền đai Nhất đẳng), '
          'Kiểm tra đai đỏ. Năm sinh: VD 2014, hoặc ngày sinh dd/mm/yyyy.',
      columns: [
        for (final c in kExamEntryImportColumns)
          ExportColumn(c, width: switch (c) { 'STT' => 6, 'Họ và tên' => 28, 'Năm sinh' || 'Giới tính' => 11, _ => 20 }),
      ],
      rows: [
        for (var i = 0; i < 40; i++) ['${i + 1}', for (final _ in kExamEntryImportColumns.skip(1)) ''],
      ],
    );

class ExamEntriesImportDialog extends StatefulWidget {
  final BeltExam exam;
  final String clubId;

  const ExamEntriesImportDialog({super.key, required this.exam, required this.clubId});

  @override
  State<ExamEntriesImportDialog> createState() => _ExamEntriesImportDialogState();
}

class _ExamEntriesImportDialogState extends State<ExamEntriesImportDialog> {
  List<ExamEntryImportRow>? _rows;
  String? _fileName;
  var _saving = false;
  var _done = 0;
  String? _error;

  void _template(AppState state) {
    final t = examEntryImportTemplate(state, widget.exam, widget.clubId);
    downloadBytes(t.toXlsx(), '${exportFileName(['mau danh sach thi dai', state.clubName(widget.clubId)])}.xlsx', kXlsxMime);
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
    final rows = readExamEntrySheet(
      file.bytes,
      profiles: [for (final a in state.athletes) if (a.clubId == widget.clubId) a],
      existing: [for (final e in state.examEntries) if (e.examId == widget.exam.id && e.clubId == widget.clubId) e],
    );
    setState(() {
      _fileName = file!.name;
      _rows = rows;
      _error = rows == null
          ? 'Không đọc được tệp: cần tệp Excel (.xlsx) có một dòng tiêu đề ghi "Họ và tên" và "Năm sinh". Tải tệp mẫu để xem.'
          : rows.isEmpty
              ? 'Tệp không có thí sinh nào dưới dòng tiêu đề.'
              : null;
    });
  }

  Future<void> _save(AppState state, List<ExamEntryImportRow> ready) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _done = 0;
      _error = null;
    });
    final failed = <String, Object>{};
    for (final r in ready) {
      try {
        await state.repo.saveBeltExamEntry(r.toEntry(widget.exam.id!, widget.clubId));
      } catch (e) {
        failed['${r.name} (dòng ${r.row})'] = e;
      }
      if (mounted) setState(() => _done++);
    }
    await state.refresh(quiet: true);
    if (!mounted) return;
    final saved = ready.length - failed.length;
    if (failed.isEmpty) {
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text('Đã thêm $saved thí sinh của ${state.clubName(widget.clubId)}.')));
      return;
    }
    final first = failed.entries.first;
    setState(() {
      _saving = false;
      _rows = null;
      _error = 'Đã thêm $saved thí sinh. ${failed.length} dòng không thêm được (${first.key}: '
          '${AppException.from(first.value).message}). Chọn lại tệp để xem các dòng còn lại.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final rows = _rows ?? const <ExamEntryImportRow>[];
    final ready = [for (final r in rows) if (r.ok) r];
    final linked = ready.where((r) => r.athleteId != null).length;
    return AppDialog(
      key: const ValueKey('exam-entries-import'),
      title: 'Nhập danh sách dự thi từ Excel',
      subtitle: '${state.clubName(widget.clubId)} · ${widget.exam.name}',
      maxWidth: 820,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Dùng khi câu lạc bộ gửi danh sách ngoài web. 1. Tải tệp mẫu, hoặc dùng tệp của câu lạc bộ có cột "Họ và tên", '
          '"Năm sinh", "Cấp đai thi" (thêm "Giới tính", "Đai hiện tại" nếu có). 2. Chọn tệp. 3. Kiểm tra rồi bấm "Thêm". '
          'Người trùng tên và năm sinh với hồ sơ của câu lạc bộ được gắn với hồ sơ đó, để cập nhật đai sau kỳ thi.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('exam-entries-import-template'),
            label: 'Tải tệp mẫu',
            icon: Icons.download_rounded,
            onPressed: () => _template(state),
          ),
          AppButton(
            key: const ValueKey('exam-entries-import-pick'),
            label: _fileName == null ? 'Chọn tệp Excel' : 'Chọn tệp khác',
            icon: Icons.upload_file_rounded,
            onPressed: _saving ? null : () => _pick(state),
          ),
          if (_fileName != null) Text(_fileName!, style: AppTextStyle.muted),
        ]),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            key: const ValueKey('exam-entries-import-summary'),
            '${rows.length} dòng: ${ready.length} thêm được'
            '${linked > 0 ? ' ($linked gắn với hồ sơ)' : ''}'
            '${rows.length > ready.length ? ', ${rows.length - ready.length} cần sửa trong tệp' : ''}.',
            style: AppTextStyle.bodyStrong,
          ),
          const SizedBox(height: 8),
          PagedItems<ExamEntryImportRow>(
            key: ValueKey('exam-entries-import-rows:$_fileName'),
            id: 'exam-entries-import',
            unit: 'dòng',
            searchHint: 'Tìm theo tên',
            items: rows,
            perPage: 20,
            searchOf: (r) => r.name,
            builder: (shown) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final r in shown) _row(r)]),
          ),
        ],
        if (_saving) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: ready.isEmpty ? null : _done / ready.length),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('exam-entries-import-save'),
          label: ready.isEmpty ? 'Thêm thí sinh' : 'Thêm ${ready.length} thí sinh',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: ready.isEmpty ? null : () => _save(state, ready),
        ),
      ],
    );
  }

  Widget _row(ExamEntryImportRow r) {
    final facts = [
      if (r.birthYear != null) '${r.birthYear}',
      if (r.gender != null) r.gender!,
      if (r.currentBelt != null) r.currentBelt!,
      if (r.targetBelt != null) 'thi ${examLevelName(r.targetBelt!)}',
    ].join(' · ');
    return Container(
      key: ValueKey('exam-entries-import-row:${r.row}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: r.ok ? UIColor.white : UIColor.redSoft,
        border: Border.all(color: r.ok ? UIColor.line : UIColor.redLine),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Dòng ${r.row}', style: AppTextStyle.small),
          Text(r.name, style: AppTextStyle.bodyStrong),
          if (facts.isNotEmpty) Text(facts, style: AppTextStyle.muted),
          if (r.athleteId != null) const AppPill('Có hồ sơ'),
          if (!r.ok) const AppPill('Cần sửa', red: true),
        ]),
        if (r.error != null) Text(r.error!, style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        for (final n in r.notes) Text(n, style: AppTextStyle.small),
      ]),
    );
  }
}
