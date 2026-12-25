import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/e_certificate.dart' show makeECertificateViews;
import 'package:presentation/screen/exams/exam_certificate_print.dart';
import 'package:presentation/screen/exams/exam_mark_sheet.dart';
import 'package:presentation/screen/exams/exam_widgets.dart';
import 'package:presentation/screen/exams/exams_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/decision_number_button.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Opens the grading window of a belt exam. Those who manage exams (kế toán, masters) mark it
/// while the exam is confirmed; anyone else, or a completed exam, only reads it.
Future<void> showExamGradingDialog(BuildContext context, BeltExam exam) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => ExamGradingDialog(exam: exam));

/// "Chấm kết quả": the result files the clubs sent from the exam venue next to the list of
/// candidates. Results picked here stay a draft until "Lưu kết quả" saves them all at once. Then the
/// steps after marking: the recognition decision to print, sign and stamp; sending the signed copy
/// to the club that held the exam; writing the new belts into the profiles.
class ExamGradingDialog extends StatefulWidget {
  final BeltExam exam;

  const ExamGradingDialog({super.key, required this.exam});

  @override
  State<ExamGradingDialog> createState() => _ExamGradingDialogState();
}

class _ExamGradingDialogState extends State<ExamGradingDialog> {
  /// Results picked here and not saved yet, by entry id.
  final Map<String, ExamResult> _draft = {};
  final _search = TextEditingController();
  String? _club;
  ExamResult? _show;
  bool _saving = false;
  String? _error;

  /// The marks the club typed in and sent ("Bảng chấm thi"), and the picks they filled in.
  ExamMarkSheet _marks = const ExamMarkSheet();
  Map<String, ExamResult> _filled = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMarks());
  }

  /// Reads the club's marks. Once sent, they fill in the candidates still waiting for a result, as
  /// unsaved picks to compare with the signed paper sheet.
  Future<void> _loadMarks() async {
    final state = AppScope.read(context);
    final exam = state.examById(widget.exam.id) ?? widget.exam;
    if (!exam.isClubExam) return;
    final ExamMarkSheet sheet;
    try {
      sheet = await state.loadExamMarks(exam.id!);
    } catch (_) {
      return; // the window works without them
    }
    if (!mounted) return;
    final fill = {
      if (sheet.submitted && state.canManageExams && exam.status == ExamStatus.confirmed)
        for (final e in state.examEntries)
          if (e.examId == exam.id && e.result == ExamResult.pending && !_draft.containsKey(e.id))
            if (sheet.rows[e.id] case final m? when m.graded) e.id!: m.result,
    };
    setState(() {
      _marks = sheet;
      _filled = fill;
      _draft.addAll(fill);
    });
  }

  Future<void> _reopenMarks() async {
    final ok = await confirmDialog(
      context,
      title: 'Mở lại bảng chấm',
      message: 'Câu lạc bộ sẽ sửa được điểm và phải gửi lại. Kết quả đã lưu ở đây không đổi.',
      confirmLabel: 'Mở lại',
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    final done = await runWithFeedback(context, () => state.reopenExamMarks(widget.exam.id!), success: 'Đã mở lại bảng chấm cho câu lạc bộ.');
    if (!done || !mounted) return;
    setState(() {
      _draft.removeWhere((id, r) => _filled[id] == r);
      _filled = const {};
    });
    await _loadMarks();
  }

  /// The results a candidate can get; picking the chosen one again sets it back to "Chờ kết quả".
  static const _choices = [ExamResult.passed, ExamResult.failed, ExamResult.top, ExamResult.runnerUp];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ExamResult _resultOf(BeltExamEntry e) => _draft[e.id] ?? e.result;

  void _pick(BeltExamEntry e, ExamResult r) => setState(() {
        if (r == e.result) {
          _draft.remove(e.id);
        } else {
          _draft[e.id!] = r;
        }
      });

  Future<void> _save() async {
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final byId = {for (final e in state.examEntries) e.id: e};
    final changes = {
      for (final MapEntry(:key, :value) in _draft.entries) ?byId[key]: value,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.setExamResults(changes);
      if (!mounted) return;
      setState(_draft.clear);
      messenger.showSnackBar(SnackBar(content: Text('Đã lưu ${changes.length} kết quả.')));
    } catch (e) {
      if (!mounted) return;
      // Keep only what did not reach the server: the list was reloaded after the failure.
      final saved = {for (final x in state.examEntries) x.id: x.result};
      setState(() {
        _draft.removeWhere((id, r) => saved[id] == r);
        _error = AppException.from(e).message;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  /// Whether [d] is an Excel workbook the grading sheet reader can open.
  static bool _isXlsx(ClubDocument d) =>
      d.fileName.toLowerCase().endsWith('.xlsx') || (d.mimeType ?? '').contains('spreadsheetml');

  /// Reads a filled-in grading sheet and puts its results on the candidates as unsaved picks, then
  /// says what it did and which rows it could not place.
  Future<void> _readSheet(Future<Uint8List?> Function() load, String source) async {
    final state = AppScope.read(context);
    setState(() => _error = null);
    Uint8List? bytes;
    try {
      bytes = await load();
    } catch (_) {
      bytes = null;
    }
    if (!mounted) return;
    if (bytes == null) {
      setState(() => _error = 'Không tải được file "$source". Vui lòng thử lại.');
      return;
    }
    final rows = readGradingSheet(bytes);
    if (rows == null) {
      setState(() => _error = 'Không đọc được "$source": web chỉ đọc file Excel (.xlsx) có cột "Họ và tên", "Năm sinh" và '
          '"Ghi chú". Với ảnh chụp, bản quét hoặc file .xls, hãy mở xem và chấm tay.');
      return;
    }
    final all = state.examEntries.where((e) => e.examId == widget.exam.id).toList();
    final match = matchGradingRows(rows, all, clubName: state.clubName);
    final byId = {for (final e in all) e.id: e};
    setState(() {
      for (final MapEntry(:key, :value) in match.results.entries) {
        if (value == byId[key]?.result) {
          _draft.remove(key);
        } else {
          _draft[key] = value;
        }
      }
    });
    await showDialog<void>(context: context, builder: (_) => _ReadSummary(source: source, match: match, state: state));
  }

  Future<void> _close() async {
    // picks the club's marks filled in come back by themselves
    final own = _draft.entries.where((e) => _filled[e.key] != e.value).length;
    if (own > 0) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ kết quả chưa lưu',
        message: 'Có $own kết quả chưa lưu. Đóng cửa sổ và bỏ các kết quả này?',
        confirmLabel: 'Bỏ và đóng',
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: AppTextStyle.h3),
      );

  Widget _filter(ExamResult? value, String label, int count) {
    final on = _show == value;
    return ChoiceChip(
      key: ValueKey('grade-filter:${value?.name ?? 'all'}'),
      label: Text('$label ($count)', style: AppTextStyle.label.copyWith(color: on ? UIColor.white : UIColor.textLabel)),
      selected: on,
      showCheckmark: false,
      selectedColor: UIColor.ink,
      backgroundColor: UIColor.white,
      side: const BorderSide(color: UIColor.line),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _show = value),
    );
  }

  static Color _tone(ExamResult r) => switch (r) {
        ExamResult.passed => UIColor.success,
        ExamResult.failed => UIColor.red,
        ExamResult.top => UIColor.warning,
        ExamResult.runnerUp => UIColor.ink,
        ExamResult.pending => UIColor.textMuted,
      };

  Widget _choice(BeltExamEntry e, ExamResult r, bool on) => ChoiceChip(
        key: ValueKey('grade:${e.id}:${r.name}'),
        label: Text(r.label, style: AppTextStyle.label.copyWith(color: on ? UIColor.white : UIColor.textLabel)),
        selected: on,
        showCheckmark: false,
        selectedColor: _tone(r),
        backgroundColor: UIColor.white,
        side: BorderSide(color: on ? _tone(r) : UIColor.fieldLine),
        visualDensity: VisualDensity.compact,
        onSelected: (_) => _pick(e, on ? ExamResult.pending : r),
      );

  Widget _row(AppState state, BeltExamEntry e, {required bool canEdit, required bool wide}) {
    final r = _resultOf(e);
    final changed = _draft.containsKey(e.id);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(e.fullName, style: AppTextStyle.bodyStrong),
        if (changed) Text('chưa lưu', style: AppTextStyle.small.copyWith(color: UIColor.deadlineText)),
      ]),
      Text(['${e.birthYear}', ?e.gender, state.clubName(e.clubId)].join(' · '), style: AppTextStyle.small),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        BeltBadge(e.currentBelt),
        const Icon(Icons.arrow_forward_rounded, size: 14, color: UIColor.iconMuted),
        BeltBadge(e.targetBelt),
      ]),
      if (_marks.submitted && (_marks.rows[e.id]?.summary ?? '').isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'CLB chấm: ${_marks.rows[e.id]!.result.label} (${_marks.rows[e.id]!.summary})',
          key: ValueKey('grade-marks:${e.id}'),
          style: AppTextStyle.small.copyWith(color: UIColor.textBody),
        ),
      ],
    ]);
    final pick = canEdit
        ? Wrap(spacing: 6, runSpacing: 6, children: [for (final x in _choices) _choice(e, x, r == x)])
        : ResultPill(r);
    return Container(
      key: ValueKey('grade-row:${e.id}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: changed ? UIColor.deadlineBg : UIColor.white,
        border: Border.all(color: changed ? UIColor.deadlineLine : UIColor.line),
        borderRadius: BorderRadius.circular(9),
      ),
      child: wide
          ? Row(children: [Expanded(child: info), const SizedBox(width: 12), pick])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), pick]),
    );
  }

  /// Undoes "Cập nhật thành tích vào hồ sơ" (a mistake or a test): belts back, certificates revoked,
  /// and the window opens for grading again. [certified] counts the exam's valid belt certificates:
  /// the members the update gave a belt, whatever their result says now (check levels get none).
  Future<void> _unpublish(AppState state, BeltExam exam, int certified) async {
    final ok = await confirmDialog(
      context,
      title: 'Hủy cập nhật vào hồ sơ',
      message: 'Dùng khi cập nhật nhầm hoặc thử nghiệm.\n\n'
          '• Cấp đai của $certified võ sinh trở về như trước kỳ thi (trừ hồ sơ đã được đổi đai sau đó).\n'
          '• $certified giấy chứng nhận có mã QR bị thu hồi.\n'
          '• Kỳ thi mở lại để chấm; sửa xong thì cập nhật lại vào hồ sơ.',
      confirmLabel: 'Hủy cập nhật',
    );
    if (!ok || !mounted) return;
    var n = 0;
    final done = await runWithFeedback(context, () async => n = await state.unpublishExamResults(exam.id!));
    if (!done || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Đã hủy cập nhật: $n hồ sơ trở về cấp đai trước kỳ thi, giấy chứng nhận đã thu hồi.'),
    ));
  }

  /// Steps 2 to 5, which work on saved results only.
  Widget _steps(AppState state, BeltExam exam,
      {required int passed, required int certified, required bool canEdit, required String organizer}) {
    final dirty = _draft.isNotEmpty;
    final decisions = state.documents.where((d) => d.kind == DocumentKind.examDecision && d.examId == exam.id).toList();
    final canSend = state.canManageExams && exam.status != ExamStatus.rejected;
    const blocked = 'Lưu kết quả trước khi làm các bước sau.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        border: Border.all(color: UIColor.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading('Các bước'),
        Text(
          '1. Chấm kết quả từng võ sinh bên dưới, đối chiếu với file câu lạc bộ gửi, rồi bấm "Lưu kết quả".\n'
          '2. Xuất quyết định công nhận kết quả (Word hoặc PDF), in ra, ký tên và đóng dấu.\n'
          '3. Gửi quyết định cho $organizer: bản đã ký và đóng dấu, hoặc file tự tạo chưa ký; quyết định hiện ở mục 4 '
          'trang Thi thăng đai.\n'
          '4. Cập nhật thành tích vào hồ sơ: ghi đai mới, cấp giấy chứng nhận có mã QR và kết thúc kỳ thi.\n'
          '5. In giấy chứng nhận thăng đai và giấy khen thủ khoa lên phôi của liên đoàn.',
          style: AppTextStyle.small.copyWith(color: UIColor.textBody),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('grade-export-decision'),
            label: '2. Xuất quyết định',
            icon: Icons.description_outlined,
            onPressed: dirty || passed == 0
                ? null
                : () => showDecisionPreview(
                      context,
                      decision: examDecision(state, exam),
                      fileName: exportFileName(['quyet dinh cong nhan ket qua', exam.name]),
                    ),
          ),
          if (canSend)
            AppOutlineButton(
              key: const ValueKey('grade-send-decision'),
              label: '3. Gửi quyết định',
              icon: Icons.upload_file_rounded,
              onPressed: dirty || passed == 0 ? null : () => showSendExamDecisionDialog(context, exam, clubId: exam.clubId),
            ),
          if (canEdit)
            AppButton(
              key: const ValueKey('grade-publish'),
              label: '4. Cập nhật thành tích vào hồ sơ',
              icon: Icons.upgrade_rounded,
              onPressed: dirty || passed == 0 ? null : () => publishExamAndExport(context, exam),
            )
          else if (exam.status == ExamStatus.completed)
            AppOutlineButton(
              label: 'Giấy chứng nhận (QR)',
              icon: Icons.qr_code_2_rounded,
              onPressed: () => showExamCertificates(context, exam),
            ),
          if (exam.status == ExamStatus.completed && state.canManageExams)
            AppOutlineButton(
              key: const ValueKey('grade-unpublish'),
              label: 'Hủy cập nhật vào hồ sơ',
              icon: Icons.undo_rounded,
              onPressed: () => _unpublish(state, exam, certified),
            ),
          if (exam.status == ExamStatus.completed && state.canManageExams) ...[
            AppOutlineButton(
              key: const ValueKey('grade-print-certs'),
              label: '5. In giấy chứng nhận',
              icon: Icons.print_outlined,
              onPressed: certified == 0 ? null : () => showExamCertificatePrintDialog(context, exam, CertificateFormKind.belt),
            ),
            if (state.examEntries.any((e) => e.examId == exam.id && e.result == ExamResult.top))
              AppOutlineButton(
                key: const ValueKey('grade-print-honors'),
                label: 'In giấy khen thủ khoa',
                icon: Icons.emoji_events_outlined,
                onPressed: () => showExamCertificatePrintDialog(context, exam, CertificateFormKind.beltHonor),
              ),
            AppOutlineButton(
              key: const ValueKey('grade-ecert-views'),
              label: '6. Tạo bản xem cho CLB',
              icon: Icons.visibility_outlined,
              onPressed: certified == 0 ? null : () => makeECertificateViews(context, exam),
            ),
          ],
        ]),
        if (dirty) ...[const SizedBox(height: 8), Text(blocked, style: AppTextStyle.small.copyWith(color: UIColor.deadlineText))]
        else if (passed == 0) ...[const SizedBox(height: 8), Text('Chưa có võ sinh nào đạt.', style: AppTextStyle.small)],
        for (final d in decisions) DocumentTile(doc: d),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final exam = state.examById(widget.exam.id) ?? widget.exam;
    final canEdit = state.canManageExams && exam.status == ExamStatus.confirmed;
    final all = state.examEntries.where((e) => e.examId == exam.id).toList()..sort(state.compareExamEntries);
    final clubs = {for (final e in all) e.clubId}.toList()..sort((a, b) => compareVi(state.clubName(a), state.clubName(b)));
    final club = clubs.contains(_club) ? _club : null;
    final inClub = all.where((e) => club == null || e.clubId == club).toList();
    final shown = inClub.where((e) => (_show == null || _resultOf(e) == _show) && searchMatches(e.fullName, _search.text)).toList();
    int count(ExamResult r) => inClub.where((e) => _resultOf(e) == r).length;
    final passed = all.where((e) => e.result.passes).length;
    final ids = {for (final e in all) e.id};
    final certified = state.certificates.where((c) => c.forBelt && !c.revoked && ids.contains(c.sourceId)).length;
    final waiting = shown.where((e) => _resultOf(e) == ExamResult.pending).toList();
    final files = state.documents.where((d) => d.kind == DocumentKind.examResult && d.examId == exam.id).toList();
    final organizer = exam.clubId == null ? 'các câu lạc bộ' : state.clubName(exam.clubId);
    final where = exam.location == null || exam.location!.trim().isEmpty ? '' : ' · ${exam.location!.trim()}';
    final phone = isPhone(context);

    return AppDialog(
      title: 'Chấm kết quả thi đai',
      subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}$where · '
          '${exam.clubId == null ? 'Liên đoàn tổ chức' : 'Đơn vị tổ chức: ${state.clubName(exam.clubId)}'}',
      maxWidth: 920,
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 620;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!canEdit) ...[
            AppNotice(switch (exam.status) {
              ExamStatus.completed when state.canManageExams =>
                'Kỳ thi đã kết thúc: kết quả đã được cập nhật vào hồ sơ và cấp giấy chứng nhận. '
                    'Nếu cập nhật nhầm, bấm "Hủy cập nhật vào hồ sơ".',
              ExamStatus.completed => 'Kỳ thi đã kết thúc: kết quả đã được cập nhật vào hồ sơ và cấp giấy chứng nhận.',
              _ when !state.canManageExams => 'Chỉ Văn phòng Liên đoàn và admin Liên đoàn chấm kết quả.',
              _ => 'Chỉ chấm được kết quả khi kỳ thi đã được xác nhận.',
            }),
            const SizedBox(height: 14),
          ],
          _steps(state, exam, passed: passed, certified: certified, canEdit: canEdit, organizer: organizer),
          if (exam.isClubExam) ...[
            const SizedBox(height: 18),
            _heading('Bảng chấm câu lạc bộ nhập trên web'),
            Text(
              _marks.submitted
                  ? 'Đã gửi lúc ${formatDateTime(_marks.submittedAt)}.${_filled.isEmpty ? '' : ' Kết quả đã điền sẵn bên dưới nhưng '
                      'chưa lưu: đối chiếu với ảnh bảng giấy có chữ ký giám khảo rồi bấm "Lưu".'}'
                  : _marks.rows.isEmpty
                      ? 'Câu lạc bộ chưa nhập bảng chấm.'
                      : 'Câu lạc bộ đang nhập (${_marks.rows.values.where((m) => m.graded).length}/${all.length} thí sinh), chưa gửi.',
              key: const ValueKey('grade-marks-status'),
              style: AppTextStyle.muted,
            ),
            if (_marks.submitted) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                AppOutlineButton(
                  key: const ValueKey('grade-marks-open'),
                  label: 'Xem bảng chấm',
                  icon: Icons.table_chart_outlined,
                  compact: true,
                  onPressed: () => showExamMarkSheet(context, exam),
                ),
                if (canEdit)
                  AppOutlineButton(
                    key: const ValueKey('grade-marks-reopen'),
                    label: 'Mở lại cho CLB sửa',
                    icon: Icons.lock_open_rounded,
                    compact: true,
                    onPressed: _reopenMarks,
                  ),
              ]),
            ],
          ],
          const SizedBox(height: 18),
          _heading('File kết quả câu lạc bộ gửi (${files.length})'),
          if (files.isEmpty)
            Text('Chưa có file kết quả nào. Câu lạc bộ gửi ở mục 3 trang Thi thăng đai.', style: AppTextStyle.muted)
          else
            for (final d in files) DocumentTile(doc: d),
          if (canEdit) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in files.where(_isXlsx))
                AppOutlineButton(
                  key: ValueKey('grade-read:${d.id}'),
                  label: 'Đọc kết quả: ${d.fileName.length > 28 ? '${d.fileName.substring(0, 25)}...' : d.fileName}',
                  icon: Icons.fact_check_outlined,
                  compact: true,
                  onPressed: () => _readSheet(() async {
                    final url = await state.documentUrl(d);
                    return url == null ? null : fetchBytes(url);
                  }, d.fileName),
                ),
              AppOutlineButton(
                key: const ValueKey('grade-read-local'),
                label: 'Đọc file Excel trên máy',
                icon: Icons.upload_file_outlined,
                compact: true,
                onPressed: () async {
                  final file = await pickFile(accept: '.xlsx');
                  if (file == null || !mounted) return;
                  await _readSheet(() async => file.bytes, file.name);
                },
              ),
            ]),
            const SizedBox(height: 4),
            Text(
              'Web đọc file Excel bảng chấm: "Không đạt" (hoặc "Rớt", "Vắng") ở ghi chú là không đạt, "Thủ khoa" / "Á khoa" '
              'là danh hiệu, còn lại là Đạt. Kết quả chỉ điền sẵn, chưa lưu: kiểm tra rồi bấm "Lưu".',
              style: AppTextStyle.small,
            ),
          ],
          const SizedBox(height: 18),
          _heading('Danh sách dự thi (${all.length})'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: phone ? double.infinity : 260,
              child: AppTextField(
                controller: _search,
                hint: 'Tìm theo tên',
                prefixIcon: Icons.search_rounded,
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (clubs.length > 1)
              SizedBox(
                width: phone ? double.infinity : 260,
                child: AppDropdown<String?>(
                  key: const ValueKey('grade-club'),
                  value: club,
                  items: [(null, 'Tất cả câu lạc bộ'), for (final id in clubs) (id, state.clubName(id))],
                  onChanged: (v) => setState(() => _club = v),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _filter(null, 'Tất cả', inClub.length),
            for (final r in [ExamResult.pending, ..._choices])
              if (count(r) > 0 || _show == r) _filter(r, r.label, count(r)),
          ]),
          if (canEdit && waiting.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: AppOutlineButton(
                key: const ValueKey('grade-all-passed'),
                label: 'Đánh dấu "Đạt" cho ${waiting.length} thí sinh chờ kết quả',
                icon: Icons.done_all_rounded,
                compact: true,
                onPressed: () => setState(() {
                  for (final e in waiting) {
                    _draft[e.id!] = ExamResult.passed;
                  }
                }),
              ),
            ),
          ],
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                all.isEmpty ? 'Kỳ thi chưa có thí sinh.' : 'Không có thí sinh phù hợp.',
                style: AppTextStyle.muted,
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final e in shown) _row(state, e, canEdit: canEdit, wide: wide),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]);
      }),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : _close),
        if (canEdit)
          AppButton(
            key: const ValueKey('grade-save'),
            label: _draft.isEmpty ? 'Lưu kết quả' : 'Lưu ${_draft.length} kết quả',
            icon: Icons.save_outlined,
            loading: _saving,
            onPressed: _draft.isEmpty ? null : _save,
          ),
      ],
    );
  }
}

/// What reading a grading sheet did: the results filled in, and the rows to check by hand.
class _ReadSummary extends StatelessWidget {
  final String source;
  final GradingMatch match;
  final AppState state;

  const _ReadSummary({required this.source, required this.match, required this.state});

  @override
  Widget build(BuildContext context) {
    int count(ExamResult r) => match.results.values.where((x) => x == r).length;
    final parts = [
      for (final r in [ExamResult.passed, ExamResult.top, ExamResult.runnerUp, ExamResult.failed])
        if (count(r) > 0) '${count(r)} ${r.label}',
      if (count(ExamResult.pending) > 0) '${count(ExamResult.pending)} chưa có điểm (giữ "Chờ kết quả")',
    ];
    Widget list(String key, String title, List<String> lines) => Padding(
          key: ValueKey(key),
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$title (${lines.length})', style: AppTextStyle.label),
            const SizedBox(height: 4),
            for (final l in lines) Text('• $l', style: AppTextStyle.body),
          ]),
        );
    return AppDialog(
      key: const ValueKey('grade-read-summary'),
      title: 'Đã đọc file kết quả',
      subtitle: source,
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(
          match.results.isEmpty
              ? 'Không ghép được dòng nào của file với danh sách dự thi.'
              : 'Đã điền kết quả cho ${match.results.length} thí sinh: ${parts.join(', ')}.',
          style: AppTextStyle.body,
        ),
        if (match.results.isNotEmpty) ...[
          const SizedBox(height: 10),
          const AppNotice('Kết quả chưa được lưu. Kiểm tra các dòng màu vàng trong danh sách rồi bấm "Lưu".'),
        ],
        if (match.unknown.isNotEmpty)
          list('grade-read-unknown', 'Không có trong danh sách dự thi, cần chấm tay', [for (final r in match.unknown) r.label]),
        if (match.doubtful.isNotEmpty)
          list('grade-read-doubtful', 'Trùng tên, cần chấm tay', [for (final r in match.doubtful) r.label]),
        if (match.missing.isNotEmpty)
          list('grade-read-missing', 'Thí sinh không có trong file',
              [for (final e in match.missing) '${e.fullName} (${e.birthYear}) · ${state.clubName(e.clubId)}']),
      ]),
      actions: [AppButton(key: const ValueKey('grade-read-ok'), label: 'Đã hiểu', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

// ------------------------------------------------------------------ sending the decision

/// What the kế toán sends as the recognition decision.
enum DecisionCopy {
  /// A scan or photo of the paper the signer signed and stamped.
  signed,

  /// The PDF the site builds from the saved results, without signature or stamp.
  generated,
}

/// Sends the recognition decision of [exam] to [clubId] (null = every club): the signed copy the
/// kế toán picks, or the decision the site builds, sent as it is.
Future<void> showSendExamDecisionDialog(BuildContext context, BeltExam exam, {String? clubId}) =>
    showDialog(context: context, builder: (_) => _SendDecisionDialog(exam: exam, clubId: clubId));

/// Builds the recognition decision from the saved results as a PDF and sends it, marked unsigned in
/// its title so clubs can tell it from a signed copy.
Future<void> sendGeneratedExamDecision(AppState state, BeltExam exam, {String? clubId}) async {
  final decision = examDecision(state, exam);
  if (!decision.rows.any((r) => r.passed)) throw const AppException('Chưa có võ sinh nào đạt, chưa tạo được quyết định.');
  final pdf = await decisionPdf(decision);
  await state.sendDocument(
    _decisionMeta(exam, clubId, unsigned: true),
    PickedFile(pdf, '${exportFileName(['quyet dinh cong nhan ket qua', exam.name])}.pdf', kPdfMime),
  );
}

ClubDocument _decisionMeta(BeltExam exam, String? clubId, {bool unsigned = false}) => ClubDocument(
      clubId: clubId,
      toFederation: false,
      kind: DocumentKind.examDecision,
      examId: exam.id,
      title: 'Quyết định công nhận kết quả thi${unsigned ? ' (bản tự tạo, chưa ký)' : ''} – ${exam.name}',
      fileName: '',
    );

class _SendDecisionDialog extends StatefulWidget {
  final BeltExam exam;
  final String? clubId;

  const _SendDecisionDialog({required this.exam, this.clubId});

  @override
  State<_SendDecisionDialog> createState() => _SendDecisionDialogState();
}

class _SendDecisionDialogState extends State<_SendDecisionDialog> {
  DecisionCopy _copy = DecisionCopy.signed;
  bool _busy = false;
  String? _error;
  final _form = GlobalKey<FormState>();

  /// The number and date written on the signed decision: kept with the exam, they fill in "Quyết
  /// định số" and "Ngày" on the belt certificates and show in the members' profiles.
  late final BeltExam _exam = AppScope.read(context).examById(widget.exam.id) ?? widget.exam;
  late final _number = TextEditingController(text: _exam.recognitionNo ?? '');
  late final _date = TextEditingController(text: _exam.recognitionDate == null ? '' : formatDate(_exam.recognitionDate));

  @override
  void dispose() {
    _number.dispose();
    _date.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    PickedFile? file;
    if (_copy == DecisionCopy.signed) {
      if (!_form.currentState!.validate()) return;
      file = await pickFile(accept: kDocumentAccept);
      if (file == null || !mounted) return;
      if (file.bytes.length > kDocumentMaxBytes) {
        setState(() => _error = 'Tệp quá lớn (tối đa 10 MB).');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (file != null) {
        await state.sendDocument(_decisionMeta(widget.exam, widget.clubId), file);
        await state.saveExamRecognition(_exam, _number.text.trim(), parseDate(_date.text));
      } else {
        await sendGeneratedExamDecision(state, widget.exam, clubId: widget.clubId);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(
        content: Text(file != null ? 'Đã gửi "${file.name}".' : 'Đã gửi quyết định tự tạo (chưa ký).'),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _option(DecisionCopy value, String title, String note) {
    final on = _copy == value;
    return InkWell(
      key: ValueKey('decision-copy:${value.name}'),
      borderRadius: BorderRadius.circular(10),
      onTap: _busy ? null : () => setState(() => _copy = value),
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
        decoration: BoxDecoration(
          color: on ? UIColor.redSoft : UIColor.white,
          border: Border.all(color: on ? UIColor.red : UIColor.line),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Radio<DecisionCopy>(value: value, enabled: !_busy, activeColor: UIColor.red, visualDensity: VisualDensity.compact),
          const SizedBox(width: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppTextStyle.bodyStrong),
                const SizedBox(height: 2),
                Text(note, style: AppTextStyle.small),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final to = widget.clubId == null ? 'tất cả câu lạc bộ' : state.clubName(widget.clubId);
    return AppDialog(
      title: 'Gửi quyết định công nhận kết quả',
      subtitle: '${widget.exam.name} · gửi cho $to',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Chọn bản quyết định sẽ gửi:', style: AppTextStyle.body),
        RadioGroup<DecisionCopy>(
          groupValue: _copy,
          onChanged: (v) => setState(() => _copy = v ?? _copy),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _option(
              DecisionCopy.signed,
              'Bản đã ký và đóng dấu',
              'Chọn file bản quét hoặc ảnh chụp quyết định đã in, ký tên và đóng dấu (PDF, ảnh, Word; tối đa 10 MB). '
                  'Đây là bản chính thức.',
            ),
            _option(
              DecisionCopy.generated,
              'File quyết định tự tạo (chưa ký)',
              'Web tạo file PDF từ kết quả đã lưu và gửi ngay, không có chữ ký và con dấu. Tên văn bản ghi rõ "bản tự tạo, '
                  'chưa ký".',
            ),
          ]),
        ),
        if (_copy == DecisionCopy.signed) ...[
          const SizedBox(height: 14),
          Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                'Số và ngày ghi trên bản đã ký: web tự điền vào "Quyết định số" và "Ngày" khi in giấy chứng nhận thăng đai, '
                'và hiện trong hồ sơ võ sinh.',
                style: AppTextStyle.small.copyWith(color: UIColor.textBody),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 12, children: [
                SizedBox(
                  width: 220,
                  child: AppField(
                    label: 'Số quyết định',
                    child: TextFormField(
                      key: const ValueKey('decision-no'),
                      controller: _number,
                      style: AppTextStyle.input,
                      maxLength: 40,
                      decoration: const InputDecoration(counterText: '', hintText: 'VD: 125'),
                    ),
                  ),
                ),
                DecisionNumberButton(
                  kind: DecisionKind.examRecognition,
                  refId: widget.exam.id,
                  title: 'Công nhận kết quả thi – ${widget.exam.name}',
                  controller: _number,
                  date: _date,
                ),
                SizedBox(
                  width: 220,
                  child: DateField(key: const ValueKey('decision-date'), label: 'Ngày ký', controller: _date),
                ),
              ]),
            ]),
          ),
        ],
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _busy ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('decision-send'),
          label: _copy == DecisionCopy.signed ? 'Chọn file và gửi' : 'Gửi file tự tạo',
          icon: _copy == DecisionCopy.signed ? Icons.upload_file_rounded : Icons.send_rounded,
          loading: _busy,
          onPressed: _send,
        ),
      ],
    );
  }
}
