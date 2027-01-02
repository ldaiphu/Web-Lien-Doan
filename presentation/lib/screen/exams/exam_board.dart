import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/exams/judge_rows.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/decision_number_button.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Quyết định thành lập Ban giám khảo": the kế toán enters the judging board of [exam] and the
/// decision's number, saves them with the exam, and makes the decision (Word / PDF) on the
/// federation's form. The unsigned copy can be sent as the exam's "Quyết định tổ chức kỳ thi".
Future<void> showExamBoardDialog(BuildContext context, BeltExam exam) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => ExamBoardDialog(exam: exam));

class ExamBoardDialog extends StatefulWidget {
  final BeltExam exam;

  const ExamBoardDialog({super.key, required this.exam});

  @override
  State<ExamBoardDialog> createState() => _ExamBoardDialogState();
}

class _ExamBoardDialogState extends State<ExamBoardDialog> {
  late final BeltExam _exam = AppScope.read(context).examById(widget.exam.id) ?? widget.exam;
  late final _number = TextEditingController(text: _exam.decisionNo ?? '');

  /// The day the decision is issued (today unless changed) and the date of the club's request: the
  /// organizer's latest request sent for this exam, else the day it opened the exam. Neither is saved.
  late final _decisionDate = TextEditingController(text: formatDate(DateTime.now()));
  late final _requestDate = TextEditingController(text: _requestDay == null ? '' : formatDate(_requestDay));
  late final DateTime? _requestDay = () {
    final club = _exam.clubId;
    if (club == null) return null;
    DateTime? sent;
    for (final d in AppScope.read(context).documents) {
      if (d.kind != DocumentKind.examApplication || d.examId != _exam.id || d.clubId != club) continue;
      final at = d.createdAt;
      if (at != null && (sent == null || at.isAfter(sent))) sent = at;
    }
    return (sent ?? _exam.createdAt)?.toLocal();
  }();
  late final List<JudgeRow> _rows = [
    for (final j in _exam.judges.isEmpty
        ? [for (final role in ExamJudge.standardBoard) ExamJudge(name: '', role: role)]
        : _exam.judges)
      JudgeRow(j),
  ];
  late final List<ExamJudge> _saved = _exam.judges;
  late final String _savedNumber = _exam.decisionNo ?? '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _decisionDate.dispose();
    _requestDate.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  List<ExamJudge> get _judges => [for (final r in _rows) if (!r.blank) r.value];

  bool get _dirty {
    final now = _judges;
    if (_number.text.trim() != _savedNumber.trim() || now.length != _saved.length) return true;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != _saved[i]) return true;
    }
    return false;
  }

  /// The judges to print, or null after naming what is missing.
  List<ExamJudge>? _validJudges() {
    final judges = _judges;
    String? error;
    if (judges.isEmpty) {
      error = 'Nhập ít nhất một thành viên Ban giám khảo.';
    } else if (judges.any((j) => j.name.isEmpty)) {
      error = 'Điền họ và tên cho mỗi thành viên (hoặc xóa dòng còn trống).';
    } else if (judges.any((j) => j.role.isEmpty)) {
      error = 'Chọn nhiệm vụ (Trưởng ban, Phó ban, Ủy viên…) cho mỗi thành viên.';
    } else if (_decisionDate.text.trim().isNotEmpty && parseDate(_decisionDate.text) == null) {
      error = 'Ngày ra quyết định chưa đúng (dd/mm/yyyy).';
    } else if (_requestDate.text.trim().isNotEmpty && parseDate(_requestDate.text) == null) {
      error = 'Ngày tờ trình chưa đúng (dd/mm/yyyy).';
    }
    setState(() => _error = error);
    return error == null ? judges : null;
  }

  Future<bool> _save(List<ExamJudge> judges) async {
    if (!_dirty) return true;
    setState(() => _busy = true);
    try {
      await AppScope.read(context).saveExamBoard(_exam, judges, _number.text);
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAndClose() async {
    final judges = _validJudges();
    if (judges == null) return;
    if (await _save(judges) && mounted) Navigator.of(context).pop();
  }

  Future<void> _preview() async {
    final judges = _validJudges();
    if (judges == null || !await _save(judges) || !mounted) return;
    final state = AppScope.read(context);
    final exam = state.examById(_exam.id) ?? _exam;
    final decision = examBoardDecision(state, exam, judges: judges, number: _number.text)
        .withDates(decisionDate: parseDate(_decisionDate.text), requestDate: parseDate(_requestDate.text));
    final clubId = state.activeClubId;
    await showExamBoardPreview(
      context,
      decision: decision,
      fileName: exportFileName(['quyet dinh ban giam khao', exam.name]),
      send: (Uint8List pdf) => state.sendDocument(
        ClubDocument(
          clubId: clubId,
          toFederation: false,
          kind: DocumentKind.examPlan,
          examId: exam.id,
          title: 'Quyết định thành lập Ban giám khảo (bản tự tạo, chưa ký) – ${exam.name}',
          fileName: '',
        ),
        PickedFile(pdf, '${exportFileName(['quyet dinh ban giam khao', exam.name])}.pdf', kPdfMime),
      ),
    );
  }

  Future<void> _close() async {
    if (_busy) return;
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ các thay đổi?',
        message: 'Ban giám khảo và số quyết định vừa sửa chưa được lưu sẽ mất.',
        confirmLabel: 'Bỏ thay đổi',
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  /// The board the club proposed: takes the place of a board not typed yet, else adds who is missing.
  void _takeProposal() => setState(() {
        if (_rows.every((r) => r.blank)) {
          for (final r in _rows) {
            r.dispose();
          }
          _rows
            ..clear()
            ..addAll([for (final j in _exam.proposedJudges) JudgeRow(j)]);
          return;
        }
        final names = {for (final r in _rows) nameKey(r.name.text)};
        for (final j in _exam.proposedJudges) {
          if (_rows.length < 15 && !names.contains(nameKey(j.name))) _rows.add(JudgeRow(j));
        }
      });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('exam-board-dialog'),
        title: 'Quyết định thành lập Ban giám khảo',
        subtitle: '${_exam.name} · ngày ${_exam.examDate.day}/${_exam.examDate.month}/${_exam.examDate.year}',
        maxWidth: 760,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 10)],
          _headFields(),
          const SizedBox(height: 14),
          if (_exam.proposedJudges.isNotEmpty) ...[
            _proposal(),
            const SizedBox(height: 14),
          ],
          JudgeRowsEditor(
            rows: _rows,
            title: 'Thành viên Ban giám khảo',
            keyPrefix: 'exam-board',
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 10),
          Text(
            'Quyết định lấy ngày giờ, xã/phường và địa điểm của kỳ thi, số tờ trình của câu lạc bộ, và tên người ký ở trang Liên hệ. '
            'Ngày Tờ trình lấy theo tờ trình câu lạc bộ đã gửi (chưa gửi: ngày câu lạc bộ mở kỳ thi). Con dấu và chữ ký không in sẵn.',
            style: AppTextStyle.small,
          ),
        ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppOutlineButton(
            key: const ValueKey('exam-board-save'),
            label: 'Lưu',
            icon: Icons.save_outlined,
            onPressed: _busy ? null : _saveAndClose,
          ),
          AppButton(
            key: const ValueKey('exam-board-preview'),
            label: 'Lưu & tạo quyết định',
            icon: Icons.description_outlined,
            loading: _busy,
            onPressed: _busy ? null : _preview,
          ),
        ],
      ),
    );
  }

  Widget _proposal() => Container(
        key: const ValueKey('exam-board-proposal'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Câu lạc bộ đề xuất', style: AppTextStyle.label),
          const SizedBox(height: 4),
          for (final j in _exam.proposedJudges) Text(j.line, style: AppTextStyle.body),
          const SizedBox(height: 8),
          AppOutlineButton(
            key: const ValueKey('exam-board-take-proposal'),
            label: 'Lấy theo đề xuất',
            icon: Icons.playlist_add_check_rounded,
            compact: true,
            onPressed: _busy ? null : _takeProposal,
          ),
        ]),
      );

  /// Number, day of the decision and date of the club's request: side by side on wide screens.
  Widget _headFields() {
    final fields = <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppTextField(
          key: const ValueKey('exam-board-number'),
          label: 'Số quyết định',
          hint: 'VD: 105 (trống: văn phòng điền)',
          controller: _number,
          maxLength: 40,
          onChanged: (_) => setState(() {}),
        ),
        DecisionNumberButton(
          kind: DecisionKind.examBoard,
          refId: _exam.id,
          title: 'Thành lập Ban giám khảo – ${_exam.name}',
          controller: _number,
          date: _decisionDate,
          onIssued: () => setState(() {}),
        ),
      ]),
      DateField(key: const ValueKey('exam-board-date'), label: 'Ngày ra quyết định', controller: _decisionDate),
      if (_exam.clubId != null)
        DateField(key: const ValueKey('exam-board-request-date'), label: 'Ngày Tờ trình của CLB', controller: _requestDate),
    ];
    if (isPhone(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(height: 10), f],
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: f)],
    ]);
  }
}
