import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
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

class _JudgeRow {
  String salutation;
  String role;
  final TextEditingController name;
  final TextEditingController position;

  _JudgeRow(ExamJudge j)
      : salutation = j.salutation,
        role = j.role,
        name = TextEditingController(text: j.name),
        position = TextEditingController(text: j.position);

  ExamJudge get value => ExamJudge(salutation: salutation, name: name.text.trim(), position: position.text.trim(), role: role.trim());
  bool get blank => name.text.trim().isEmpty && position.text.trim().isEmpty;

  void dispose() {
    name.dispose();
    position.dispose();
  }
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
  late final List<_JudgeRow> _rows = [
    for (final j in _exam.judges.isEmpty
        ? [for (final role in ExamJudge.standardBoard) ExamJudge(name: '', role: role)]
        : _exam.judges)
      _JudgeRow(j),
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

  /// Fills the first empty row with a board member, or adds a row.
  void _pickBoard(BoardMember m) {
    setState(() {
      var row = _rows.where((r) => r.name.text.trim().isEmpty).firstOrNull;
      if (row == null) {
        row = _JudgeRow(const ExamJudge(name: ''));
        _rows.add(row);
      }
      row.name.text = m.fullName.trim();
      if (row.position.text.trim().isEmpty) row.position.text = m.title?.trim() ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final board = [for (final m in state.board) if (m.fullName.trim().isNotEmpty) m];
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
          Row(children: [
            Expanded(child: Text('Thành viên Ban giám khảo', style: AppTextStyle.label)),
            if (board.isNotEmpty)
              PopupMenuButton<BoardMember>(
                key: const ValueKey('exam-board-pick'),
                tooltip: 'Chọn từ Ban chấp hành',
                onSelected: _pickBoard,
                itemBuilder: (_) => [
                  for (final m in board)
                    PopupMenuItem(
                      value: m,
                      child: Text('${m.fullName}${(m.title ?? '').trim().isEmpty ? '' : ' · ${m.title!.trim()}'}', style: AppTextStyle.body),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.groups_rounded, size: 18, color: UIColor.red),
                    const SizedBox(width: 6),
                    Text('Chọn từ BCH', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.red)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          for (final (i, r) in _rows.indexed) _judgeEditor(i, r),
          Align(
            alignment: Alignment.centerLeft,
            child: AppOutlineButton(
              key: const ValueKey('exam-board-add'),
              label: 'Thêm thành viên',
              icon: Icons.person_add_alt_rounded,
              compact: true,
              onPressed: _rows.length >= 15 ? null : () => setState(() => _rows.add(_JudgeRow(const ExamJudge(name: '')))),
            ),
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

  Widget _judgeEditor(int i, _JudgeRow r) {
    final phone = isPhone(context);
    final salutation = SizedBox(
      width: 96,
      child: AppDropdown<String>(
        key: ValueKey('exam-board-salutation:$i'),
        value: r.salutation,
        items: [for (final s in ExamJudge.salutations) (s, s)],
        onChanged: (v) => setState(() => r.salutation = v ?? r.salutation),
      ),
    );
    final name = AppTextField(
      key: ValueKey('exam-board-name:$i'),
      hint: 'Họ và tên',
      controller: r.name,
      maxLength: 80,
      onChanged: (_) => setState(() {}),
    );
    final position = AppTextField(
      key: ValueKey('exam-board-position:$i'),
      hint: 'Chức vụ (VD: Phó Chủ tịch Liên đoàn, HLV Karate)',
      controller: r.position,
      maxLength: 80,
      onChanged: (_) => setState(() {}),
    );
    final roles = [...ExamJudge.roles, if (r.role.isNotEmpty && !ExamJudge.roles.contains(r.role)) r.role];
    final role = SizedBox(
      width: 140,
      child: AppDropdown<String>(
        key: ValueKey('exam-board-role:$i'),
        value: r.role.isEmpty ? null : r.role,
        hint: 'Nhiệm vụ',
        items: [for (final x in roles) (x, x)],
        onChanged: (v) => setState(() => r.role = v ?? r.role),
      ),
    );
    final remove = AppIconButton(
      key: ValueKey('exam-board-remove:$i'),
      icon: Icons.delete_outline_rounded,
      tooltip: 'Xóa dòng',
      onPressed: () => setState(() => _rows.removeAt(i).dispose()),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 2),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 14, right: 8), child: Text('${i + 1}.', style: AppTextStyle.label)),
                salutation,
                const SizedBox(width: 8),
                Expanded(child: name),
              ]),
              position,
              Row(children: [role, const Spacer(), remove]),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 14, right: 8), child: Text('${i + 1}.', style: AppTextStyle.label)),
              salutation,
              const SizedBox(width: 8),
              Expanded(flex: 4, child: name),
              const SizedBox(width: 8),
              Expanded(flex: 5, child: position),
              const SizedBox(width: 8),
              role,
              remove,
            ]),
    );
  }
}

