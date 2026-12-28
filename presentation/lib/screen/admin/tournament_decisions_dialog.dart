import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/decision_number_button.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Quyết định của giải" for a tournament the federation holds: the decision organising it and the
/// one forming its organising committee, each numbered from the book of decisions ("Cấp số từ
/// sổ") and made as Word / PDF. Masters and the tournament's thư ký giải keep them.
Future<void> showTournamentDecisionsDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => _TournamentDecisionsDialog(tournament: t));

class _MemberRow {
  String salutation;
  String role;
  final TextEditingController name;
  final TextEditingController position;

  _MemberRow(ExamJudge m)
      : salutation = m.salutation,
        role = m.role.isEmpty ? 'Ủy viên' : m.role,
        name = TextEditingController(text: m.name),
        position = TextEditingController(text: m.position);

  ExamJudge get member => ExamJudge(salutation: salutation, name: name.text.trim(), position: position.text.trim(), role: role);

  void dispose() {
    name.dispose();
    position.dispose();
  }
}

class _TournamentDecisionsDialog extends StatefulWidget {
  final Tournament tournament;

  const _TournamentDecisionsDialog({required this.tournament});

  @override
  State<_TournamentDecisionsDialog> createState() => _TournamentDecisionsDialogState();
}

class _TournamentDecisionsDialogState extends State<_TournamentDecisionsDialog> {
  final _planNo = TextEditingController();
  final _planDate = TextEditingController(text: formatDate(DateTime.now()));
  final _committeeNo = TextEditingController();
  final _committeeDate = TextEditingController(text: formatDate(DateTime.now()));
  final _rows = <_MemberRow>[];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _saved = '';

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await AppScope.read(context).tournamentDecisionsOf(t.id!);
      _planNo.text = d.planNo ?? '';
      _committeeNo.text = d.committeeNo ?? '';
      final members = d.committee.isEmpty ? [for (final r in TournamentDecisions.standard) ExamJudge(name: '', role: r)] : d.committee;
      _rows.addAll([for (final m in members) _MemberRow(m)]);
    } catch (e) {
      _error = AppException.from(e).message;
      _rows.addAll([for (final r in TournamentDecisions.standard) _MemberRow(ExamJudge(name: '', role: r))]);
    }
    _saved = _snapshot();
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_planNo, _planDate, _committeeNo, _committeeDate]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  TournamentDecisions get _draft => TournamentDecisions(
        planNo: _planNo.text,
        committee: [for (final r in _rows) if (r.name.text.trim().isNotEmpty) r.member],
        committeeNo: _committeeNo.text,
      );

  String _snapshot() => [_planNo.text, _committeeNo.text, for (final r in _rows) '${r.salutation}|${r.name.text}|${r.position.text}|${r.role}'].join('\u0000');

  bool get _dirty => _snapshot() != _saved;

  Future<bool> _save({bool quiet = false}) async {
    final state = AppScope.read(context);
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () => state.saveTournamentDecisions(t.id!, _draft), success: quiet ? null : 'Đã lưu quyết định của giải.');
    if (!mounted) return false;
    setState(() {
      _saving = false;
      if (ok) _saved = _snapshot();
    });
    return ok;
  }

  Future<void> _close() async {
    if (_dirty) {
      final ok = await confirmDialog(context, title: 'Bỏ các thay đổi?', message: 'Số quyết định và Ban tổ chức vừa sửa chưa được lưu sẽ mất.',
          confirmLabel: 'Bỏ thay đổi');
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _previewPlan(AppState state) async {
    if (_dirty && !await _save(quiet: true)) return;
    if (!mounted) return;
    await showLetterPreview(
      context,
      letter: tournamentPlanDecision(
        tournamentName: t.name,
        startDate: t.startDate,
        days: t.days,
        location: t.location ?? '',
        number: _planNo.text,
        decisionDate: parseDate(_planDate.text),
        signerTitle: state.federation.signerTitle?.trim() ?? '',
        signerName: state.federation.signerName?.trim() ?? '',
        wording: state.formWording,
      ),
      fileName: exportFileName(['quyet dinh to chuc giai', t.name]),
      keyPrefix: 'tdec-plan',
      note: 'Khổ A4 đứng. Con dấu và chữ ký không in sẵn: in ra, ký và đóng dấu. Tệp Word sửa được trước khi in.',
    );
  }

  Future<void> _previewCommittee(AppState state) async {
    final members = _draft.committee;
    if (members.isEmpty) {
      setState(() => _error = 'Nhập ít nhất một thành viên Ban tổ chức.');
      return;
    }
    if (_dirty && !await _save(quiet: true)) return;
    if (!mounted) return;
    await showLetterPreview(
      context,
      letter: tournamentCommitteeDecision(
        tournamentName: t.name,
        members: members,
        planNumber: _planNo.text,
        planDate: parseDate(_planDate.text),
        number: _committeeNo.text,
        decisionDate: parseDate(_committeeDate.text),
        signerTitle: state.federation.signerTitle?.trim() ?? '',
        signerName: state.federation.signerName?.trim() ?? '',
        wording: state.formWording,
      ),
      fileName: exportFileName(['quyet dinh thanh lap ban to chuc', t.name]),
      keyPrefix: 'tdec-committee',
      note: 'Khổ A4 đứng. Con dấu và chữ ký không in sẵn: in ra, ký và đóng dấu. Tệp Word sửa được trước khi in.',
    );
  }

  void _pickBoard(BoardMember m) => setState(() {
        var row = _rows.where((r) => r.name.text.trim().isEmpty).firstOrNull;
        if (row == null) {
          row = _MemberRow(const ExamJudge(name: ''));
          _rows.add(row);
        }
        row.name.text = m.fullName.trim();
        row.position.text = (m.title ?? '').trim();
      });

  Widget _numberRow(String keyPrefix, String label, TextEditingController number, TextEditingController date, String kind, String title) {
    final state = AppScope.of(context);
    final fields = [
      AppTextField(key: ValueKey('$keyPrefix-number'), label: 'Số quyết định', controller: number, maxLength: 40, hint: 'VD: 25'),
      DateField(key: ValueKey('$keyPrefix-date'), label: 'Ngày ra quyết định', controller: date),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: AppTextStyle.h3),
      const SizedBox(height: 8),
      if (isPhone(context))
        ...[for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(height: 10), f]]
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: f)],
        ]),
      Align(
        alignment: Alignment.centerLeft,
        child: DecisionNumberButton(
          kind: kind,
          refId: t.id,
          title: title,
          controller: number,
          date: date,
          allowed: state.ownsTournament(t.id),
          onIssued: () => setState(() {}),
        ),
      ),
    ]);
  }

  Widget _memberEditor(int i, _MemberRow r) {
    final phone = isPhone(context);
    final salutation = SizedBox(
      width: 96,
      child: AppDropdown<String>(
        key: ValueKey('tdec-member-salutation:$i'),
        label: 'Danh xưng',
        value: r.salutation,
        items: [for (final s in ExamJudge.salutations) (s, s)],
        onChanged: (v) => setState(() => r.salutation = v ?? r.salutation),
      ),
    );
    final name = AppTextField(key: ValueKey('tdec-member-name:$i'), label: 'Họ và tên', controller: r.name, maxLength: 80);
    final position = AppTextField(key: ValueKey('tdec-member-position:$i'), label: 'Chức vụ', controller: r.position, maxLength: 120);
    final roles = {...TournamentDecisions.roles, r.role}.toList();
    final role = SizedBox(
      width: phone ? double.infinity : 170,
      child: AppDropdown<String>(
        key: ValueKey('tdec-member-role:$i'),
        label: 'Nhiệm vụ',
        value: r.role,
        items: [for (final x in roles) (x, x)],
        onChanged: (v) => setState(() => r.role = v ?? r.role),
      ),
    );
    final remove = IconButton(
      key: ValueKey('tdec-member-remove:$i'),
      tooltip: 'Bỏ dòng này',
      icon: const Icon(Icons.close_rounded, size: 18, color: UIColor.iconMuted),
      onPressed: () => setState(() => _rows.removeAt(i).dispose()),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [salutation, const SizedBox(width: 8), Expanded(child: name), remove]),
              const SizedBox(height: 6),
              position,
              const SizedBox(height: 6),
              role,
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              salutation,
              const SizedBox(width: 8),
              Expanded(flex: 3, child: name),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: position),
              const SizedBox(width: 8),
              role,
              remove,
            ]),
    );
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
        key: const ValueKey('tournament-decisions-dialog'),
        title: 'Quyết định của giải',
        subtitle: t.name,
        maxWidth: 860,
        body: _loading
            ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 10)],
                Text(
                  'Giải do liên đoàn tổ chức: cấp số từ sổ quyết định chung (…/QĐ-LĐKRT), tạo quyết định để in, ký và đóng dấu. '
                  'Số của quyết định tổ chức giải cũng là "Số quyết định tổ chức" của giải.',
                  style: AppTextStyle.muted,
                ),
                const SizedBox(height: 16),
                _numberRow('tdec-plan', '1. Quyết định tổ chức giải', _planNo, _planDate, DecisionKind.tournamentPlan, 'Tổ chức ${t.name}'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppOutlineButton(
                    key: const ValueKey('tdec-plan-preview'),
                    label: 'Xem quyết định tổ chức giải',
                    icon: Icons.description_outlined,
                    onPressed: _saving ? null : () => _previewPlan(state),
                  ),
                ),
                const SizedBox(height: 20),
                _numberRow('tdec-committee', '2. Quyết định thành lập Ban tổ chức', _committeeNo, _committeeDate,
                    DecisionKind.tournamentCommittee, 'Thành lập Ban tổ chức ${t.name}'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text('Thành viên Ban tổ chức', style: AppTextStyle.label)),
                  if (board.isNotEmpty)
                    PopupMenuButton<BoardMember>(
                      key: const ValueKey('tdec-member-pick'),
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
                for (final (i, r) in _rows.indexed) _memberEditor(i, r),
                Wrap(spacing: 10, runSpacing: 8, children: [
                  if (_rows.length < 30)
                    AppOutlineButton(
                      key: const ValueKey('tdec-member-add'),
                      label: 'Thêm thành viên',
                      icon: Icons.add_rounded,
                      compact: true,
                      onPressed: () => setState(() => _rows.add(_MemberRow(const ExamJudge(name: '')))),
                    ),
                  AppOutlineButton(
                    key: const ValueKey('tdec-committee-preview'),
                    label: 'Xem quyết định thành lập Ban tổ chức',
                    icon: Icons.description_outlined,
                    onPressed: _saving ? null : () => _previewCommittee(state),
                  ),
                ]),
              ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : _close),
          AppButton(key: const ValueKey('tdec-save'), label: 'Lưu', loading: _saving, onPressed: _saving || _loading ? null : () => _save()),
        ],
      ),
    );
  }
}
