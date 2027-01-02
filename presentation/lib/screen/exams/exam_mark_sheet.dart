import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/exams/exam_groups.dart';
import 'package:presentation/screen/exams/exam_judging.dart';
import 'package:presentation/screen/exams/exam_result_screen.dart';
import 'package:presentation/screen/exams/exams_page.dart' show ResultPill;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// Opens "Bảng chấm thi" of a club's belt exam.
Future<void> showExamMarkSheet(BuildContext context, BeltExam exam) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => ExamMarkSheetDialog(exam: exam));

/// The judges' marks, typed in from the signed paper sheet by the club that held the exam. Each part
/// takes a score or only "Đạt" / "Không đạt". "Lưu tạm" keeps the work; "Gửi Liên đoàn", with a photo
/// of the paper sheet, locks it. Everyone else, and a sheet already sent, only reads.
class ExamMarkSheetDialog extends StatefulWidget {
  final BeltExam exam;

  const ExamMarkSheetDialog({super.key, required this.exam});

  @override
  State<ExamMarkSheetDialog> createState() => _ExamMarkSheetDialogState();
}

class _ExamMarkSheetDialogState extends State<ExamMarkSheetDialog> {
  /// What the server has; null while loading.
  ExamMarkSheet? _sheet;

  /// Rows changed here and not saved yet, by entry id.
  final Map<String, ExamMarks> _draft = {};

  /// Score cells whose text is no score, keyed like `entry|part`.
  final Set<String> _wrong = {};
  final Map<String, TextEditingController> _texts = {};

  /// Parts marked "Đạt" / "Không đạt" instead of with a score.
  final Set<ExamPart> _verdicts = {};
  final _search = TextEditingController();
  bool _onlyMissing = false;
  ExamGrouping _groups = const ExamGrouping();

  /// The group shown; 0 = every candidate.
  int _group = 0;

  /// The results on the big screen; goes on while marks are typed here.
  ExamProjector? _projector;

  /// Candidates all the judges finished and agree on, with the club's own parts marked too, and those the
  /// judges still mark or are split on.
  Set<String> _finished = const {};
  Set<String> _judging = const {};

  /// Parts of a judged exam that neither a judge nor the club marks.
  List<ExamPart> _leftOut = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(first: true));
  }

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    _projector?.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final state = AppScope.read(context);
      final sheet = await state.loadExamMarks(widget.exam.id!);
      // the marks matter more: without the groups the sheet reads as before
      final groups = await state.repo.examGrouping(widget.exam.id!).catchError((_) => const ExamGrouping());
      if (!mounted) return;
      setState(() {
        _sheet = sheet;
        _groups = groups;
        _error = null;
        if (first) {
          for (final p in ExamPart.values) {
            final marks = [for (final r in sheet.rows.values) ?r.marks[p]];
            if (marks.isNotEmpty && marks.every((m) => m.score == null)) _verdicts.add(p);
          }
        }
        // rows another account saved meanwhile show their new text
        _texts.forEach((key, c) {
          final [entry, part] = key.split('|');
          if (_draft.containsKey(entry)) return;
          final row = sheet.rows[entry];
          final text = part == 'note'
              ? row?.note ?? ''
              : switch (row?.marks[ExamPart.values.byName(part)]?.score) { null => '', final s => ExamMark.scoreText(s) };
          if (c.text != text) c.text = text;
        });
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  ExamMarks _saved(String id) => _sheet?.rows[id] ?? ExamMarks(entryId: id, examId: widget.exam.id!);
  ExamMarks _row(String id) => _draft[id] ?? _saved(id);

  void _set(ExamMarks row) => setState(() {
        if (row.sameAs(_saved(row.entryId))) {
          _draft.remove(row.entryId);
        } else {
          _draft[row.entryId] = row;
        }
      });

  TextEditingController _text(String key, String Function() initial) =>
      _texts.putIfAbsent(key, () => TextEditingController(text: initial()));

  /// Marks already typed keep their kind; text that is no score is dropped with its red frame.
  void _switchMode(ExamPart p) => setState(() {
        if (_verdicts.remove(p)) return;
        _verdicts.add(p);
        for (final key in [for (final k in _wrong) if (k.endsWith('|${p.name}')) k]) {
          _wrong.remove(key);
          _texts[key]?.clear();
        }
      });

  /// Fills the sheet with the judges' average, for the club to check and save.
  Future<void> _pullJudges() async {
    final state = AppScope.read(context);
    final Map<String, Map<int, Map<ExamPart, ExamMark>>> marks;
    final Map<String, Map<int, bool>> verdicts;
    final Map<int, Set<ExamPart>> judges;
    try {
      marks = await state.repo.examJudgeMarks(widget.exam.id!);
      verdicts = await state.repo.examJudgeVerdicts(widget.exam.id!);
      judges = examJudgeParts(await state.repo.examJudgeLinks(widget.exam.id!), marks);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
      return;
    }
    if (!mounted) return;
    final ids = {...marks.keys, ...verdicts.keys};
    if (ids.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Giám khảo chưa chấm thí sinh nào.')));
      return;
    }
    final own = [for (final p in ExamPart.values) if (examOwnParts(judges).contains(p)) p.label];
    final ok = await confirmDialog(
      context,
      title: 'Lấy điểm giám khảo',
      message: 'Điểm của ${ids.length} thí sinh sẽ là trung bình các giám khảo đã chấm, thay điểm đang có trong bảng. '
          '${own.isEmpty ? '' : 'Không giám khảo nào chấm ${own.join(', ')}: giữ điểm câu lạc bộ nhập. '}'
          'Kết quả theo số đông giám khảo của từng phần, có phần Không đạt là Không đạt; hòa hoặc chưa ai kết luận thì tính theo điểm. '
          'Xem lại rồi bấm "Lưu tạm".',
      confirmLabel: 'Lấy điểm',
    );
    if (!ok || !mounted) return;
    setState(() {
      for (final p in ExamPart.values) {
        final all = [for (final byJudge in marks.values) for (final m in byJudge.values) ?m[p]];
        if (all.isEmpty) continue;
        if (all.every((m) => m.score == null)) {
          _verdicts.add(p);
        } else {
          _verdicts.remove(p);
        }
      }
      for (final id in ids) {
        final row = examRowFromJudges(_row(id), marks: marks[id] ?? const {}, verdicts: verdicts[id] ?? const {}, judges: judges);
        if (row.sameAs(_saved(id))) {
          _draft.remove(id);
        } else {
          _draft[id] = row;
        }
        _retype(row);
      }
    });
  }

  /// The score fields of [row] show its marks.
  void _retype(ExamMarks row) {
    for (final p in ExamPart.values) {
      final key = '${row.entryId}|${p.name}';
      _wrong.remove(key);
      final s = row.marks[p]?.score;
      _texts[key]?.text = s == null ? '' : ExamMark.scoreText(s);
    }
  }

  Future<void> _divide(BeltExam exam, List<BeltExamEntry> entries) async {
    final saved = await showExamGroups(context, exam, entries);
    if (saved != null && mounted) {
      setState(() {
        _groups = saved;
        _group = 0;
      });
    }
  }

  List<BeltExamEntry> get _entries =>
      [for (final e in AppScope.read(context).examEntries) if (e.examId == widget.exam.id && e.id != null) e];

  Future<void> _project({required bool canEdit}) {
    final projector = _projector ??= ExamProjector(
      state: AppScope.read(context),
      exam: widget.exam,
      entries: () => mounted ? _entries : const [],
      groups: () => _groups.synced(_entries),
      resultOf: (id) => _row(id).result,
      readyOf: _ready,
      leftOut: () => _leftOut,
      pull: canEdit ? _pullFinished : null,
    );
    return showDialog<void>(
      context: context,
      builder: (_) => ExamResultControl(
        key: const ValueKey('result-control-root'),
        projector: projector,
        averageOf: (id) => _row(id).average,
        // kept with the other changes until "Lưu tạm"
        onHonor: canEdit ? (id, honor) {
                final row = _row(id);
                // without the honour it is "Đạt" again, also when only the verdicts said so
                _set(row.withChosen(honor ?? (row.computed == ExamResult.passed ? null : ExamResult.passed)));
              } : null,
      ),
    );
  }

  /// A row goes to the screen by itself once it is whole: all the judges finished, or it was typed in
  /// full and saved.
  bool _ready(String id) {
    final row = _row(id);
    if (!row.graded) return false;
    if (_finished.contains(id)) return true;
    if (_draft.containsKey(id)) return false;
    return row.chosen != null || (!_judging.contains(id) && ExamPart.values.every((p) => row.marks[p] != null));
  }

  /// Fills the rows still blank with the average of the judges, for candidates all of them finished.
  /// Rows with marks or a result stay as the club left them.
  Future<void> _pullFinished() async {
    final repo = AppScope.read(context).repo, id = widget.exam.id!;
    final (marks, verdicts, links) = await (repo.examJudgeMarks(id), repo.examJudgeVerdicts(id), repo.examJudgeLinks(id)).wait;
    if (!mounted) return;
    final judges = examJudgeParts(links, marks), own = examOwnParts(judges);
    // judges who disagree evenly leave the result to the board
    final judged = {
      for (final entry in examJudgesFinished(marks, verdicts, judges))
        if (judgesVerdict(verdicts[entry]!, judges) != null) entry,
    };
    // a part no judge marks waits for the club once it marked somebody there; until then the exam leaves it out
    final typed = {for (final p in own) if (_entries.any((e) => _row(e.id!).marks[p] != null)) p};
    setState(() {
      _judging = {...marks.keys, ...verdicts.keys}.difference(judged);
      _leftOut = judges.isEmpty ? const [] : [for (final p in ExamPart.values) if (own.contains(p) && !typed.contains(p)) p];
      _finished = {for (final entry in judged) if (typed.every((p) => _row(entry).marks[p] != null)) entry};
      for (final entry in _finished) {
        final row = _row(entry);
        if (row.chosen != null || row.marks.keys.any((p) => !own.contains(p))) continue;
        _draft[entry] = examRowFromJudges(row, marks: marks[entry]!, verdicts: verdicts[entry]!, judges: judges);
        _retype(_draft[entry]!);
      }
    });
  }

  Future<bool> _save({bool quiet = false}) async {
    if (_wrong.isNotEmpty) {
      setState(() => _error = 'Có ${_wrong.length} ô điểm chưa đúng (viền đỏ): nhập số từ 0 đến 10, ví dụ 7 hoặc 7,5.');
      return false;
    }
    final messenger = ScaffoldMessenger.of(context);
    final rows = _draft.values.toList();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = AppScope.read(context);
      await state.saveExamMarks(rows);
      final sheet = await state.loadExamMarks(widget.exam.id!);
      if (!mounted) return false;
      setState(() {
        _sheet = sheet;
        _draft.clear();
      });
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text('Đã lưu tạm điểm của ${rows.length} thí sinh.')));
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if ((_draft.isNotEmpty || _wrong.isNotEmpty) && !await _save(quiet: true)) return;
    if (!mounted) return;
    final sent = await showDialog<bool>(context: context, builder: (_) => _SendMarksDialog(exam: widget.exam));
    if (!mounted) return;
    if (sent ?? false) await _load();
  }

  Future<void> _close() async {
    if (_draft.isNotEmpty || _wrong.isNotEmpty) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ điểm chưa lưu',
        message: 'Có điểm vừa nhập chưa lưu. Đóng cửa sổ và bỏ phần này?',
        confirmLabel: 'Bỏ và đóng',
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------- cells

  static Color _ink(bool passes) => passes ? UIColor.success : UIColor.redText;
  static Color _soft(bool passes) => passes ? UIColor.successSoft : UIColor.redSoft;

  Widget _cell(BeltExamEntry e, ExamPart p, {required bool canEdit}) {
    final row = _row(e.id!);
    final mark = row.marks[p];
    final key = '${e.id}|${p.name}';
    final verdict = mark == null ? _verdicts.contains(p) : mark.score == null;
    final wrong = _wrong.contains(key);
    final Widget field;
    if (!canEdit || verdict) {
      final box = Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: mark == null ? UIColor.white : _soft(mark.passes),
          border: Border.all(color: mark == null ? UIColor.fieldLine : _ink(mark.passes)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          mark == null ? '–' : (mark.score == null ? (mark.passes ? 'Đạt' : 'K.đạt') : mark.label),
          style: AppTextStyle.bodyStrong.copyWith(color: mark == null ? UIColor.textFaint : _ink(mark.passes)),
        ),
      );
      field = !canEdit
          ? box
          : Semantics(
              button: true,
              label: '${p.label}: ${mark?.label ?? 'chưa chấm'}',
              child: InkWell(
                key: ValueKey('mark:$key'),
                borderRadius: BorderRadius.circular(8),
                // blank, Đạt, Không đạt, blank
                onTap: () => _set(row.withMark(
                  p,
                  switch (mark?.passes) { null => const ExamMark.verdict(true), true => const ExamMark.verdict(false), false => null },
                )),
                child: box,
              ),
            );
    } else {
      OutlineInputBorder border(Color c, [double w = 1]) =>
          OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
      final line = wrong ? UIColor.red : (mark == null ? UIColor.fieldLine : _ink(mark.passes));
      field = SizedBox(
        height: 38,
        child: TextField(
          key: ValueKey('mark:$key'),
          controller: _text(key, () => mark?.score == null ? '' : ExamMark.scoreText(mark!.score!)),
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.next,
          style: AppTextStyle.bodyStrong.copyWith(color: mark == null ? null : _ink(mark.passes)),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            filled: true,
            fillColor: mark == null || wrong ? UIColor.white : _soft(mark.passes),
            enabledBorder: border(line, wrong ? 1.6 : 1),
            focusedBorder: border(wrong ? UIColor.red : UIColor.focus, 1.6),
          ),
          onChanged: (v) {
            final score = ExamMark.parseScore(v);
            if (v.trim().isEmpty || score != null) {
              _wrong.remove(key);
            } else {
              _wrong.add(key);
            }
            _set(row.withMark(p, score == null ? null : ExamMark.score(score)));
          },
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(p.label, style: AppTextStyle.small, textAlign: TextAlign.center, maxLines: 1),
      const SizedBox(height: 3),
      field,
    ]);
  }

  Widget _candidate(AppState state, BeltExamEntry e, int number, {required bool canEdit, required bool showClub, required bool wide}) {
    final row = _row(e.id!);
    final changed = _draft.containsKey(e.id);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$number. ${e.fullName}', style: AppTextStyle.bodyStrong),
      Text(['${e.birthYear}', ?e.gender, if (showClub) state.clubName(e.clubId)].join(' · '), style: AppTextStyle.small),
    ]);
    final cells = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, p) in ExamPart.values.indexed) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(child: _cell(e, p, canEdit: canEdit)),
      ],
    ]);
    final result = canEdit
        ? AppDropdown<ExamResult?>(
            key: ValueKey('mark-result:${e.id}'),
            value: row.chosen,
            items: [
              (null, row.computed == ExamResult.pending ? 'Tự tính theo điểm' : 'Tự tính: ${row.computed.label}'),
              for (final r in [ExamResult.passed, ExamResult.failed, ExamResult.top, ExamResult.runnerUp]) (r, r.label),
            ],
            onChanged: (r) => _set(row.withChosen(r)),
          )
        : Align(alignment: Alignment.centerLeft, child: ResultPill(row.result));
    final note = canEdit
        ? AppTextField(
            key: ValueKey('mark-note:${e.id}'),
            controller: _text('${e.id}|note', () => row.note),
            hint: 'Ghi chú của giám khảo',
            maxLength: 300,
            onChanged: (v) => _set(_row(e.id!).withNote(v)),
          )
        : Text(row.note.isEmpty ? '' : 'Ghi chú: ${row.note}', style: AppTextStyle.small);
    return Container(
      key: ValueKey('mark-row:${e.id}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: changed ? UIColor.deadlineBg : UIColor.white,
        border: Border.all(color: changed ? UIColor.deadlineLine : UIColor.line),
        borderRadius: BorderRadius.circular(9),
      ),
      child: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(flex: 5, child: info),
              const SizedBox(width: 12),
              Expanded(flex: 8, child: cells),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  result,
                  if (canEdit || row.note.isNotEmpty) ...[const SizedBox(height: 6), note],
                ]),
              ),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              info,
              const SizedBox(height: 8),
              cells,
              const SizedBox(height: 10),
              result,
              if (canEdit || row.note.isNotEmpty) ...[const SizedBox(height: 8), note],
            ]),
    );
  }

  /// How each part is marked: a tap switches between a score and "Đạt" / "Không đạt".
  Widget _modes() => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Cách ghi:', style: AppTextStyle.label),
        for (final p in ExamPart.values)
          AppOutlineButton(
            key: ValueKey('mark-mode:${p.name}'),
            label: '${p.label}: ${_verdicts.contains(p) ? 'Đạt / Không đạt' : 'điểm số'}',
            icon: Icons.swap_horiz_rounded,
            compact: true,
            onPressed: () => _switchMode(p),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final exam = state.examById(widget.exam.id) ?? widget.exam;
    final sheet = _sheet;
    final canEdit = sheet != null && !sheet.submitted && state.canMarkExam(exam);
    final entries = [for (final e in state.examEntries) if (e.examId == exam.id && e.id != null) e];
    final groups = _groups.synced(entries);
    final numbered = examCallOrder(groups, entries);
    final all = [for (final (_, e) in numbered) e];
    final holds = state.ownsExamMarks(exam) && exam.status == ExamStatus.confirmed;
    final graded = all.where((e) => _row(e.id!).graded).length;
    final missing = all.length - graded;
    final showClub = {for (final e in all) e.clubId}.length > 1;
    final shown = [
      for (final (n, e) in numbered)
        if (searchMatches(e.fullName, _search.text) &&
            (!_onlyMissing || !_row(e.id!).graded) &&
            (_group == 0 || groups.isEmpty || groups.groupOf(e.id)?.no == _group))
          (n, e),
    ];
    final phone = isPhone(context);
    final dirty = _draft.isNotEmpty || _wrong.isNotEmpty;
    final notice = sheet == null
        ? null
        : sheet.submitted
            ? 'Đã gửi Liên đoàn lúc ${formatDateTime(sheet.submittedAt)}: bảng chấm đã khóa.'
                '${state.ownsExamMarks(exam) && exam.status == ExamStatus.confirmed ? ' Cần sửa, hãy nhờ Văn phòng Liên đoàn mở lại.' : ''}'
            : canEdit
                ? 'Nhập theo bảng giấy đã có chữ ký giám khảo. Điểm từ 5 trở lên là đạt; một phần không đạt thì kết quả tự tính là '
                    'Không đạt, bạn vẫn chọn lại được. Bảng này là đề xuất: Liên đoàn đối chiếu rồi mới công nhận.'
                : state.ownsExamMarks(exam)
                    ? 'Chưa nhập được: Liên đoàn chưa đặt hạn nhận kết quả hoặc đã hết hạn.'
                    : 'Câu lạc bộ chưa gửi bảng chấm này.';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('exam-mark-sheet'),
        title: 'Bảng chấm thi',
        subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}',
        maxWidth: 1040,
        body: sheet == null
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: _error == null ? const Center(child: CircularProgressIndicator()) : AppNotice(_error!, error: true),
              )
            : LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth >= 760;
                String? heading;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AppNotice(notice!),
                  if (canEdit) ...[const SizedBox(height: 14), _modes()],
                  const SizedBox(height: 14),
                  Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SizedBox(
                      width: phone ? double.infinity : 240,
                      child: AppTextField(
                        controller: _search,
                        hint: 'Tìm theo tên',
                        prefixIcon: Icons.search_rounded,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (!groups.isEmpty)
                      SizedBox(
                        width: phone ? double.infinity : 230,
                        child: AppDropdown<int>(
                          key: const ValueKey('mark-group'),
                          value: _group,
                          items: [
                            (0, 'Tất cả các nhóm'),
                            for (final g in groups.groups) if (g.seats.isNotEmpty) (g.no, examGroupLabel(groups, g)),
                          ],
                          onChanged: (g) => setState(() => _group = g ?? 0),
                        ),
                      ),
                    Text('Đã chấm $graded/${all.length} thí sinh', key: const ValueKey('mark-count'), style: AppTextStyle.bodyStrong),
                    if (missing > 0 || _onlyMissing)
                      AppOutlineButton(
                        key: const ValueKey('mark-missing'),
                        label: _onlyMissing ? 'Hiện tất cả' : 'Chỉ hiện người chưa chấm ($missing)',
                        compact: true,
                        onPressed: () => setState(() => _onlyMissing = !_onlyMissing),
                      ),
                    if (holds && all.isNotEmpty) ...[
                      AppOutlineButton(
                        key: const ValueKey('mark-groups'),
                        label: 'Chia nhóm thi',
                        icon: Icons.groups_2_outlined,
                        compact: true,
                        onPressed: _busy ? null : () => _divide(exam, entries),
                      ),
                      AppOutlineButton(
                        key: const ValueKey('mark-project'),
                        label: groups.isEmpty ? 'Chiếu kết quả (chia nhóm trước)' : 'Chiếu kết quả',
                        icon: Icons.connected_tv_outlined,
                        compact: true,
                        onPressed: _busy || groups.isEmpty ? null : () => _project(canEdit: canEdit),
                      ),
                    ],
                    // only once a master allowed judges' links for this exam
                    if (canEdit && all.isNotEmpty && exam.judgeLinks) ...[
                      AppOutlineButton(
                        key: const ValueKey('mark-judge-links'),
                        label: 'Link cho giám khảo',
                        icon: Icons.qr_code_2_rounded,
                        compact: true,
                        onPressed: _busy ? null : () => showDialog<void>(context: context, builder: (_) => ExamJudgeLinksDialog(exam: exam)),
                      ),
                      AppOutlineButton(
                        key: const ValueKey('mark-judge-pull'),
                        label: 'Lấy điểm giám khảo',
                        icon: Icons.download_rounded,
                        compact: true,
                        onPressed: _busy ? null : _pullJudges,
                      ),
                    ],
                    if (all.isNotEmpty && !dirty)
                      ExportButtons(
                        table: () => examGradingSheet(state, exam, all, marks: sheet.rows),
                        fileName: exportFileName(['bang cham thi dai', exam.name]),
                      ),
                  ]),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        all.isEmpty ? 'Kỳ thi chưa có thí sinh.' : 'Không có thí sinh phù hợp.',
                        style: AppTextStyle.muted,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final (n, e) in shown) ...[
                    if (examHeading(groups, e) case final h when h != heading)
                      Padding(padding: const EdgeInsets.only(top: 18), child: Text(heading = h, style: AppTextStyle.h3)),
                    _candidate(state, e, n, canEdit: canEdit, showClub: showClub, wide: wide),
                  ],
                  if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
                ]);
              }),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          if (canEdit) ...[
            AppOutlineButton(
              key: const ValueKey('mark-save'),
              label: _draft.isEmpty ? 'Lưu tạm' : 'Lưu tạm (${_draft.length})',
              icon: Icons.save_outlined,
              loading: _busy,
              onPressed: dirty ? _save : null,
            ),
            AppButton(
              key: const ValueKey('mark-send'),
              label: missing == 0 ? 'Gửi Liên đoàn' : 'Gửi Liên đoàn (còn $missing chưa chấm)',
              icon: Icons.send_rounded,
              onPressed: _busy || all.isEmpty || missing > 0 ? null : _send,
            ),
          ],
        ],
      ),
    );
  }
}

/// Last step: the photo or scan of the signed paper sheet, then the sheet goes to the federation.
class _SendMarksDialog extends StatefulWidget {
  final BeltExam exam;

  const _SendMarksDialog({required this.exam});

  @override
  State<_SendMarksDialog> createState() => _SendMarksDialogState();
}

class _SendMarksDialogState extends State<_SendMarksDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).submitExamMarks(widget.exam.id!);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      messenger.showSnackBar(const SnackBar(content: Text('Đã gửi bảng chấm cho Liên đoàn.')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final exam = widget.exam;
    final files = [
      for (final d in state.documents)
        if (d.kind == DocumentKind.examResult && d.examId == exam.id && d.clubId == state.activeClubId) d,
    ];
    return AppDialog(
      key: const ValueKey('mark-send-dialog'),
      title: 'Gửi bảng chấm cho Liên đoàn',
      subtitle: exam.name,
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Gửi kèm ảnh chụp hoặc bản quét bảng giấy có chữ ký giám khảo để Văn phòng Liên đoàn đối chiếu. Nhiều trang thì gửi lần lượt '
          'từng ảnh. Sau khi gửi, bảng chấm bị khóa.',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: UploadDocumentButton(
            key: const ValueKey('mark-paper'),
            label: files.isEmpty ? 'Chọn ảnh bảng giấy' : 'Thêm ảnh khác',
            outlined: true,
            meta: ClubDocument(
              clubId: state.activeClubId,
              toFederation: true,
              kind: DocumentKind.examResult,
              examId: exam.id,
              title: 'Bảng chấm có chữ ký giám khảo – ${exam.name}',
              fileName: '',
            ),
          ),
        ),
        for (final d in files) DocumentTile(doc: d),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _busy ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('mark-send-confirm'),
          label: 'Gửi Liên đoàn',
          icon: Icons.send_rounded,
          loading: _busy,
          onPressed: files.isEmpty ? null : _send,
        ),
      ],
    );
  }
}
