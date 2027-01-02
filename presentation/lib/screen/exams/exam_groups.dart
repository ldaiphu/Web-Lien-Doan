import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Nhóm 3 · Đai vàng · Sàn 1"; the mat only when there are several.
String examGroupLabel(ExamGrouping g, ExamGroup x) =>
    ['Nhóm ${x.no}', examLevelName(x.level), if (g.mats > 1) 'Sàn ${x.mat}'].join(' · ');

/// The candidates in calling order with their numbers; without groups, the grading sheet's order.
List<(int, BeltExamEntry)> examCallOrder(ExamGrouping g, List<BeltExamEntry> entries) {
  if (g.isEmpty) return [for (final (i, e) in examSheetOrder(entries).indexed) (i + 1, e)];
  final byId = {for (final e in entries) e.id: e};
  return [
    for (final x in g.groups)
      for (final s in x.seats)
        if (byId[s.entryId] case final e?) (s.number, e),
  ];
}

/// The heading a candidate comes under: the group, or the level without groups.
String examHeading(ExamGrouping g, BeltExamEntry e) {
  final x = g.groupOf(e.id);
  return x == null ? examLevelName(e.targetBelt) : examGroupLabel(g, x);
}

/// Opens "Chia nhóm thi"; answers the saved groups, or null when nothing was saved.
Future<ExamGrouping?> showExamGroups(BuildContext context, BeltExam exam, List<BeltExamEntry> entries) =>
    showDialog<ExamGrouping>(context: context, barrierDismissible: false, builder: (_) => ExamGroupsDialog(exam: exam, entries: entries));

/// "Chia nhóm thi": divides the candidates into groups of one level, for the club to change by hand.
class ExamGroupsDialog extends StatefulWidget {
  final BeltExam exam;
  final List<BeltExamEntry> entries;

  const ExamGroupsDialog({super.key, required this.exam, required this.entries});

  @override
  State<ExamGroupsDialog> createState() => _ExamGroupsDialogState();
}

class _ExamGroupsDialogState extends State<ExamGroupsDialog> {
  ExamGrouping? _groups;
  String _saved = '';
  int _size = 6;
  int _mats = 1;

  /// The group to print; 0 = all.
  int _print = 0;
  bool _late = false;
  bool _busy = false;
  String? _error;

  late final _repo = AppScope.read(context).repo;
  late final _byId = {for (final e in widget.entries) e.id: e};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await _repo.examGrouping(widget.exam.id!);
      if (!mounted) return;
      setState(() {
        _saved = jsonEncode(g.toJson());
        _groups = g.synced(widget.entries);
        _late = _dirty;
        _size = g.size;
        _mats = g.mats;
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  bool get _dirty => _groups != null && jsonEncode(_groups!.toJson()) != _saved;

  Future<void> _divide() async {
    if (!_groups!.isEmpty) {
      final ok = await confirmDialog(
        context,
        title: 'Chia lại nhóm',
        message: 'Nhóm và số báo danh sẽ đổi hết. Danh sách đã in trước đó không còn đúng.',
        confirmLabel: 'Chia lại',
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _groups = ExamGrouping.divide(widget.entries, size: _size, mats: _mats);
      _late = false;
      _print = 0;
    });
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repo.saveExamGrouping(widget.exam.id!, _groups!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu nhóm thi.')));
      Navigator.of(context).pop(_groups);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  Future<void> _close() async {
    if (_dirty && !await confirmDialog(context, title: 'Bỏ thay đổi', message: 'Nhóm vừa chia chưa lưu. Đóng và bỏ?', confirmLabel: 'Bỏ và đóng')) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _card(AppState state, ExamGrouping g, ExamGroup x, bool showClub) {
    final others = [for (final o in g.groups) if (o.level == x.level && o.no != x.no) o];
    return Container(
      key: ValueKey('exam-group:${x.no}'),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Nhóm ${x.no} · ${examLevelName(x.level)} · ${x.seats.length} người', style: AppTextStyle.bodyStrong)),
          if (g.mats > 1)
            PopupMenuButton<int>(
              key: ValueKey('exam-group-mat:${x.no}'),
              tooltip: 'Đổi sàn',
              onSelected: (m) => setState(() => _groups = g.onMat(x.no, m)),
              itemBuilder: (_) => [for (var m = 1; m <= g.mats; m++) PopupMenuItem(value: m, child: Text('Sàn $m', style: AppTextStyle.body))],
              child: Padding(padding: const EdgeInsets.all(6), child: AppPill('Sàn ${x.mat}')),
            ),
          IconButton(
            key: ValueKey('exam-group-up:${x.no}'),
            tooltip: 'Thi sớm hơn',
            onPressed: x == g.groups.first ? null : () => setState(() => _groups = g.shifted(x.no, up: true)),
            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
          ),
          IconButton(
            key: ValueKey('exam-group-down:${x.no}'),
            tooltip: 'Thi muộn hơn',
            onPressed: x == g.groups.last ? null : () => setState(() => _groups = g.shifted(x.no, up: false)),
            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
          ),
        ]),
        if (x.seats.isEmpty) Text('Chưa có ai.', style: AppTextStyle.small),
        for (final s in x.seats)
          if (_byId[s.entryId] case final e?)
            Row(children: [
              SizedBox(width: 34, child: Text('${s.number}', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText))),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: e.fullName, style: AppTextStyle.bodyStrong),
                  TextSpan(text: '  ${[e.birthYear, if (showClub) state.clubName(e.clubId)].join(' · ')}', style: AppTextStyle.small),
                ])),
              ),
              if (others.isNotEmpty)
                PopupMenuButton<int>(
                  key: ValueKey('exam-seat:${e.id}'),
                  tooltip: 'Chuyển nhóm',
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18, color: UIColor.textMuted),
                  onSelected: (no) => setState(() => _groups = g.moved(s.entryId, no)),
                  itemBuilder: (_) => [
                    for (final o in others) PopupMenuItem(value: o.no, child: Text('Sang nhóm ${o.no} (${o.seats.length} người)', style: AppTextStyle.body)),
                  ],
                )
              else
                const SizedBox(height: 34),
            ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final g = _groups;
    final phone = isPhone(context);
    final showClub = {for (final e in widget.entries) e.clubId}.length > 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('exam-groups-dialog'),
        title: 'Chia nhóm thi',
        subtitle: widget.exam.name,
        maxWidth: 900,
        body: g == null
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: _error == null ? const Center(child: CircularProgressIndicator()) : AppNotice(_error!, error: true),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                  'Mỗi nhóm chỉ gồm thí sinh thi cùng cấp đai, xếp theo tuổi gần nhau. Người ghi tên sau khi đã chia được thêm vào nhóm ít '
                  'người nhất của cấp đai đó với số báo danh tiếp theo, các nhóm khác giữ nguyên.',
                  style: AppTextStyle.body,
                ),
                const SizedBox(height: 14),
                Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
                  SizedBox(
                    width: 170,
                    child: AppDropdown<int>(
                      key: const ValueKey('exam-group-size'),
                      label: 'Mỗi nhóm nhiều nhất',
                      value: _size,
                      items: [for (var n = kMinGroupSize; n <= kMaxGroupSize; n++) (n, '$n người')],
                      onChanged: (n) => setState(() => _size = n ?? _size),
                    ),
                  ),
                  SizedBox(
                    width: 130,
                    child: AppDropdown<int>(
                      key: const ValueKey('exam-group-mats'),
                      label: 'Số sàn thi',
                      value: _mats,
                      items: [for (var n = 1; n <= kMaxExamMats; n++) (n, '$n sàn')],
                      onChanged: (n) => setState(() => _mats = n ?? _mats),
                    ),
                  ),
                  AppButton(
                    key: const ValueKey('exam-group-divide'),
                    label: g.isEmpty ? 'Chia nhóm' : 'Chia lại',
                    icon: Icons.groups_2_outlined,
                    onPressed: widget.entries.isEmpty || _busy ? null : _divide,
                  ),
                ]),
                if (_late) ...[
                  const SizedBox(height: 12),
                  const AppNotice('Danh sách thí sinh đã thay đổi từ lần chia trước. Xem lại rồi bấm "Lưu".', key: ValueKey('exam-group-late')),
                ],
                if (widget.entries.isEmpty) ...[const SizedBox(height: 16), Text('Kỳ thi chưa có thí sinh.', style: AppTextStyle.muted)],
                if (!g.isEmpty) ...[
                  const SizedBox(height: 16),
                  ResponsiveGrid(columns: phone ? 1 : 2, children: [for (final x in g.groups) _card(state, g, x, showClub)]),
                  const SizedBox(height: 16),
                  Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
                    SizedBox(
                      width: 240,
                      child: AppDropdown<int>(
                        key: const ValueKey('exam-group-print'),
                        label: 'In danh sách',
                        value: _print,
                        items: [(0, 'Tất cả các nhóm'), for (final x in g.groups) (x.no, 'Nhóm ${x.no} · ${examLevelName(x.level)}')],
                        onChanged: (n) => setState(() => _print = n ?? 0),
                      ),
                    ),
                    ExportButtons(
                      table: () => examGroupSheet(state, widget.exam, widget.entries, g, only: _print == 0 ? null : _print),
                      fileName: exportFileName(['nhom thi', if (_print > 0) '$_print', widget.exam.name]),
                    ),
                  ]),
                ],
                if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
              ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppButton(key: const ValueKey('exam-groups-save'), label: 'Lưu', icon: Icons.save_outlined, loading: _busy, onPressed: _dirty && !_busy ? _save : null),
        ],
      ),
    );
  }
}
