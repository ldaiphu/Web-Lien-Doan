import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

/// One person of a judging board while it is being typed.
class JudgeRow {
  String salutation;
  String role;
  final TextEditingController name;
  final TextEditingController position;

  JudgeRow(ExamJudge j)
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

/// The rows of a judging board, with "Chọn từ BCH" and "Thêm thành viên". The owner keeps [rows] and
/// disposes them; keys start with [keyPrefix]. Used by the federation's decision and by the board a
/// club proposes when it opens an exam.
class JudgeRowsEditor extends StatefulWidget {
  final List<JudgeRow> rows;
  final String title;
  final String keyPrefix;
  final VoidCallback onChanged;

  /// Name and position on lines of their own, for narrow dialogs (always so on phones).
  final bool stacked;

  const JudgeRowsEditor({
    super.key,
    required this.rows,
    required this.title,
    required this.keyPrefix,
    required this.onChanged,
    this.stacked = false,
  });

  @override
  State<JudgeRowsEditor> createState() => _JudgeRowsEditorState();
}

class _JudgeRowsEditorState extends State<JudgeRowsEditor> {
  List<JudgeRow> get _rows => widget.rows;

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged();
  }

  /// The next role of the usual board: a head, a deputy, then members.
  String get _nextRole {
    final taken = {for (final r in _rows) r.role};
    return ExamJudge.standardBoard.firstWhere((r) => !taken.contains(r), orElse: () => ExamJudge.standardBoard.last);
  }

  /// Fills the first empty row with a member of the federation's board, or adds a row.
  void _pickBoard(BoardMember m) => _change(() {
        var row = _rows.where((r) => r.name.text.trim().isEmpty).firstOrNull;
        if (row == null) {
          if (_rows.length >= 15) return;
          _rows.add(row = JudgeRow(ExamJudge(name: '', role: _nextRole)));
        }
        row.name.text = m.fullName.trim();
        if (row.position.text.trim().isEmpty) row.position.text = m.title?.trim() ?? '';
      });

  @override
  Widget build(BuildContext context) {
    final board = [for (final m in AppScope.of(context).board) if (m.fullName.trim().isNotEmpty) m];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(widget.title, style: AppTextStyle.label)),
        if (board.isNotEmpty)
          PopupMenuButton<BoardMember>(
            key: ValueKey('${widget.keyPrefix}-pick'),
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
      for (final (i, r) in _rows.indexed) _editor(i, r),
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlineButton(
          key: ValueKey('${widget.keyPrefix}-add'),
          label: 'Thêm thành viên',
          icon: Icons.person_add_alt_rounded,
          compact: true,
          onPressed: _rows.length >= 15 ? null : () => _change(() => _rows.add(JudgeRow(ExamJudge(name: '', role: _nextRole)))),
        ),
      ),
    ]);
  }

  Widget _editor(int i, JudgeRow r) {
    final salutation = SizedBox(
      width: 96,
      child: AppDropdown<String>(
        key: ValueKey('${widget.keyPrefix}-salutation:$i'),
        value: r.salutation,
        items: [for (final s in ExamJudge.salutations) (s, s)],
        onChanged: (v) => _change(() => r.salutation = v ?? r.salutation),
      ),
    );
    final name = AppTextField(
      key: ValueKey('${widget.keyPrefix}-name:$i'),
      hint: 'Họ và tên',
      controller: r.name,
      maxLength: 80,
      onChanged: (_) => _change(() {}),
    );
    final position = AppTextField(
      key: ValueKey('${widget.keyPrefix}-position:$i'),
      hint: 'Chức vụ (VD: Phó Chủ tịch Liên đoàn, HLV Karate)',
      controller: r.position,
      maxLength: 80,
      onChanged: (_) => _change(() {}),
    );
    final roles = [...ExamJudge.roles, if (r.role.isNotEmpty && !ExamJudge.roles.contains(r.role)) r.role];
    final role = SizedBox(
      width: 140,
      child: AppDropdown<String>(
        key: ValueKey('${widget.keyPrefix}-role:$i'),
        value: r.role.isEmpty ? null : r.role,
        hint: 'Nhiệm vụ',
        items: [for (final x in roles) (x, x)],
        onChanged: (v) => _change(() => r.role = v ?? r.role),
      ),
    );
    final remove = AppIconButton(
      key: ValueKey('${widget.keyPrefix}-remove:$i'),
      icon: Icons.delete_outline_rounded,
      tooltip: 'Xóa dòng',
      onPressed: () => _change(() => _rows.removeAt(i).dispose()),
    );
    final number = Padding(padding: const EdgeInsets.only(top: 14, right: 8), child: Text('${i + 1}.', style: AppTextStyle.label));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 2),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: widget.stacked || isPhone(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                number,
                salutation,
                const SizedBox(width: 8),
                Expanded(child: name),
              ]),
              position,
              Row(children: [role, const Spacer(), remove]),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              number,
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
