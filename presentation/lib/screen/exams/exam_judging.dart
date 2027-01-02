import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/exams/exam_groups.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Address of one judge's marking page.
String examJudgeUrl(String token) => '${siteOrigin()}/cham-thi/$token';

Color _ink(bool passes) => passes ? UIColor.success : UIColor.redText;
Color _soft(bool passes) => passes ? UIColor.successSoft : UIColor.redSoft;

// ------------------------------------------------------------------ the club's side

/// "Link cho giám khảo": one link (and QR code) per judge; the judges mark on their phones without an
/// account and the club takes their average into "Bảng chấm thi".
class ExamJudgeLinksDialog extends StatefulWidget {
  final BeltExam exam;

  const ExamJudgeLinksDialog({super.key, required this.exam});

  @override
  State<ExamJudgeLinksDialog> createState() => _ExamJudgeLinksDialogState();
}

class _ExamJudgeLinksDialogState extends State<ExamJudgeLinksDialog> {
  List<ExamJudgeLink> _links = const [];

  /// entry → judge → marks, for each judge's progress.
  Map<String, Map<int, Map<ExamPart, ExamMark>>> _marks = const {};
  Map<String, Map<int, bool>> _verdicts = const {};
  late int _count = widget.exam.judges.isEmpty ? 3 : widget.exam.judges.length.clamp(1, 7);
  int _days = 1;

  /// The parts of judge 1, 2 … for new links; an open link's own parts show on its card.
  final List<Set<ExamPart>> _plan = List.generate(7, (_) => {...kAllExamParts});
  bool _busy = true;
  String? _error;

  late final _repo = AppScope.read(context).repo;
  String get _id => widget.exam.id!;

  @override
  void initState() {
    super.initState();
    _run(_reload);
  }

  Future<void> _reload() async {
    _links = [for (final l in await _repo.examJudgeLinks(_id)) if (l.active) l]..sort((a, b) => a.judge.compareTo(b.judge));
    for (final l in _links) {
      if (l.judge <= 7) _plan[l.judge - 1] = {...l.parts};
    }
    _marks = await _repo.examJudgeMarks(_id);
    _verdicts = await _repo.examJudgeVerdicts(_id);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      _error = AppException.from(e).message;
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Names from the exam's judging board, else only "Giám khảo n".
  List<String> get _names => [
        for (var i = 0; i < _count; i++)
          if (i < widget.exam.judges.length) '${widget.exam.judges[i].salutation} ${widget.exam.judges[i].name}'.trim() else '',
      ];

  Future<void> _open() async {
    if (_links.isNotEmpty) {
      final ok = await confirmDialog(
        context,
        title: 'Tạo link mới',
        message: 'Các link đang dùng sẽ ngừng ngay, giám khảo phải mở link mới. Điểm đã chấm vẫn giữ'
            '${_count < _links.length ? ', trừ điểm của giám khảo ${_count + 1} trở đi' : ''}.',
        confirmLabel: 'Tạo link mới',
      );
      if (!ok || !mounted) return;
    }
    await _run(() async {
      await _repo.openExamJudgeLinks(_id, _names, _days, parts: [for (var i = 0; i < _count; i++) _plan[i]]);
      await _reload();
    });
  }

  /// Taps a part of judge [judge]; the last part of a judge stays. An open link saves it at once.
  Future<void> _togglePart(int judge, ExamPart p) async {
    final now = {..._plan[judge - 1]};
    if (!now.remove(p)) now.add(p);
    if (now.isEmpty) return;
    final link = _links.where((l) => l.judge == judge).firstOrNull;
    if (link == null) {
      setState(() => _plan[judge - 1] = now);
      return;
    }
    if (now.length < link.parts.length && _marks.values.any((m) => m[judge]?[p] != null)) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ phần ${p.label}',
        message: 'Điểm ${p.label} mà ${link.label} đã chấm sẽ bị xóa.',
        confirmLabel: 'Bỏ phần này',
      );
      if (!ok || !mounted) return;
    }
    await _run(() async {
      await _repo.setExamJudgeParts(link.token, now);
      await _reload();
    });
  }

  /// One chip per part for judge [judge].
  Widget _partChips(int judge, {required bool enabled}) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final p in ExamPart.values)
          FilterChip(
            key: ValueKey('judge-part:$judge:${p.name}'),
            label: Text(p.label),
            selected: _plan[judge - 1].contains(p),
            onSelected: enabled ? (_) => _togglePart(judge, p) : null,
          ),
      ]);

  /// The parts no judge marks, among [judges] judges.
  List<ExamPart> _unmarked(int judges) =>
      [for (final p in ExamPart.values) if (!Iterable.generate(judges).any((i) => _plan[i].contains(p))) p];

  Widget? _unmarkedNotice(int judges) {
    final left = _unmarked(judges);
    if (left.isEmpty) return null;
    return AppNotice(
      'Chưa có giám khảo chấm ${left.map((p) => p.label).join(', ')}. Nếu kỳ thi có phần này, câu lạc bộ tự nhập điểm ở Bảng chấm thi.',
      key: const ValueKey('judge-parts-unmarked'),
    );
  }

  /// Candidates this judge gave marks or a verdict.
  int _done(int judge) => {
        for (final MapEntry(:key, :value) in _marks.entries) if (value[judge]?.isNotEmpty ?? false) key,
        for (final MapEntry(:key, :value) in _verdicts.entries) if (value.containsKey(judge)) key,
      }.length;

  Widget _linkCard(ExamJudgeLink link, int total) {
    final url = examJudgeUrl(link.token);
    return Container(
      key: ValueKey('judge-link:${link.judge}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(
          width: 132,
          height: 132,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: UIColor.certQrBg, borderRadius: BorderRadius.circular(8)),
          child: Image.memory(
            qrPng(url, scale: 5),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
            semanticLabel: 'Mã QR chấm thi của ${link.label}',
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(link.label, style: AppTextStyle.bodyStrong),
            const SizedBox(height: 4),
            Text('Đã chấm ${_done(link.judge)}/$total thí sinh', key: ValueKey('judge-link-done:${link.judge}'), style: AppTextStyle.body),
            Text('Dùng đến ${formatDateTime(link.expiresAt)}', style: AppTextStyle.small),
            const SizedBox(height: 8),
            Text('Chấm các phần', style: AppTextStyle.label),
            const SizedBox(height: 4),
            _partChips(link.judge, enabled: !_busy),
            const SizedBox(height: 8),
            AppOutlineButton(
              key: ValueKey('judge-link-copy:${link.judge}'),
              label: 'Sao chép link',
              icon: Icons.link_rounded,
              compact: true,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: url));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã sao chép link của ${link.label}.')));
              },
            ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final total = state.examEntries.where((e) => e.examId == _id).length;
    return AppDialog(
      key: const ValueKey('judge-links-dialog'),
      title: 'Link cho giám khảo',
      subtitle: widget.exam.name,
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Mỗi giám khảo mở link hoặc quét mã QR của mình trên điện thoại, không cần tài khoản, và chấm các phần được giao cho mọi thí sinh '
          '(mặc định chấm cả 5 phần). Xong, bấm "Lấy điểm giám khảo" ở Bảng chấm thi: điểm mỗi phần là trung bình của các giám khảo chấm phần đó, '
          'kết luận Đạt / Không đạt theo số đông giám khảo của từng phần, có phần Không đạt là Không đạt. Không dùng link thì câu lạc bộ tự '
          'nhập điểm cuối cùng như trước.',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 14),
        if (_links.isNotEmpty) ...[
          for (final l in _links) ...[_linkCard(l, total), const SizedBox(height: 10)],
          if (_unmarkedNotice(_links.length) case final n?) ...[n, const SizedBox(height: 10)],
          Text('Ai có link đều chấm được: chỉ đưa cho đúng giám khảo.', style: AppTextStyle.small),
          const Divider(height: 28),
        ],
        Text(_links.isEmpty ? 'Số giám khảo' : 'Tạo link khác: số giám khảo', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var n = 1; n <= 7; n++)
            ChoiceChip(
              key: ValueKey('judge-count:$n'),
              label: Text('$n'),
              selected: _count == n,
              onSelected: (_) => setState(() => _count = n),
            ),
        ]),
        if (widget.exam.judges.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Tên lấy theo thứ tự Ban giám khảo của kỳ thi.', style: AppTextStyle.small),
        ],
        if (_links.isEmpty) ...[
          const SizedBox(height: 12),
          Text('Phân công chấm', style: AppTextStyle.label),
          const SizedBox(height: 6),
          for (var j = 1; j <= _count; j++)
            Padding(
              key: ValueKey('judge-plan:$j'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(['Giám khảo $j', if (_names[j - 1].isNotEmpty) _names[j - 1]].join(' · '), style: AppTextStyle.bodyStrong),
                const SizedBox(height: 4),
                _partChips(j, enabled: !_busy),
              ]),
            ),
          ?_unmarkedNotice(_count),
        ],
        const SizedBox(height: 12),
        Text('Link dùng trong', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (days, label) in const [(1, 'Hết hôm nay'), (2, 'Hết ngày mai'), (3, '3 ngày')])
            ChoiceChip(
              key: ValueKey('judge-days:$days'),
              label: Text(label),
              selected: _days == days,
              onSelected: (_) => setState(() => _days = days),
            ),
        ]),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (_links.isNotEmpty)
          AppOutlineButton(
            key: const ValueKey('judge-links-close'),
            label: 'Đóng link',
            icon: Icons.block_rounded,
            onPressed: _busy
                ? null
                : () => _run(() async {
                      await _repo.closeExamJudgeLinks(_id);
                      await _reload();
                    }),
          ),
        AppButton(
          key: const ValueKey('judge-links-open'),
          label: _links.isEmpty ? 'Tạo link' : 'Tạo link mới',
          icon: Icons.qr_code_2_rounded,
          loading: _busy,
          onPressed: _busy ? null : _open,
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ the judge's side

/// `/cham-thi/<token>`: one judge marks every candidate on a phone. Each candidate is saved by itself
/// a moment after the last change.
class ExamJudgePage extends StatefulWidget {
  final String token;

  const ExamJudgePage({super.key, required this.token});

  @override
  State<ExamJudgePage> createState() => _ExamJudgePageState();
}

class _ExamJudgePageState extends State<ExamJudgePage> {
  ExamJudgeSheet? _sheet;
  bool _closed = false;
  bool _offline = false;
  String? _loadError;

  /// This judge's marks, as typed here.
  final Map<String, Map<ExamPart, ExamMark>> _marks = {};
  final Map<String, bool> _verdictOf = {};
  final Map<String, Timer> _pending = {};
  /// "Cách ghi" of every part: Đạt / Không đạt (true) or a score.
  bool _passFail = false;
  final _search = TextEditingController();

  /// The group being examined; 0 = every candidate.
  int _group = 0;
  String? _error;
  DateTime? _savedAt;

  LienDoanRepository get _repo => AppScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final t in _pending.values) {
      t.cancel();
    }
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sheet = await _repo.examJudgeSheet(widget.token);
      if (!mounted) return;
      setState(() {
        _offline = false;
        _closed = sheet == null;
        _sheet = sheet;
        if (sheet == null) return;
        _marks
          ..clear()
          ..addAll({for (final MapEntry(:key, :value) in sheet.marks.entries) key: {...value}});
        _verdictOf
          ..clear()
          ..addAll(sheet.verdicts);
        final ms = [for (final m in sheet.marks.values) ...m.values];
        _passFail = ms.isNotEmpty && ms.every((m) => m.score == null);
        // starts at the first group this judge has not finished
        final groups = sheet.groups.synced(sheet.entries).groups;
        _group = (groups.where((g) => g.seats.any((s) => !_done(s.entryId))).firstOrNull ?? groups.firstOrNull)?.no ?? 0;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _offline = true;
          _loadError = AppException.from(e).message;
        });
      }
    }
  }

  /// This judge's parts, in the usual order.
  List<ExamPart> get _parts => [for (final p in ExamPart.values) if (_sheet?.parts.contains(p) ?? true) p];

  bool _done(String? entry) => _verdictOf[entry] != null && _parts.every((p) => _marks[entry]?[p] != null);

  void _change(String entry, ExamPart p, ExamMark? mark) {
    setState(() {
      final m = _marks.putIfAbsent(entry, () => {});
      if (mark == null) {
        m.remove(p);
      } else {
        m[p] = mark;
      }
      // the verdict follows the marks: Đạt once every part given is marked and passes, else Không đạt;
      // the judge may still change it by hand until the next mark
      final given = [for (final q in _parts) m[q]];
      if (given.every((x) => x != null)) {
        _verdictOf[entry] = given.every((x) => x!.passes);
      } else {
        _verdictOf.remove(entry);
      }
      _error = null;
    });
    _later(entry);
  }

  /// "Đạt" (true) or "Không đạt"; tapping the chosen one again takes it back.
  void _verdict(String entry, bool passes) {
    setState(() {
      if (_verdictOf[entry] == passes) {
        _verdictOf.remove(entry);
      } else {
        _verdictOf[entry] = passes;
      }
      _error = null;
    });
    _later(entry);
  }

  void _later(String entry) {
    _pending[entry]?.cancel();
    _pending[entry] = Timer(const Duration(milliseconds: 700), () => _save(entry));
  }

  Future<void> _save(String entry) async {
    _pending.remove(entry);
    try {
      await _repo.saveExamJudgeMarks(widget.token, entry, {...?_marks[entry]}, verdict: _verdictOf[entry]);
      if (mounted) setState(() => _savedAt = DateTime.now());
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }


  /// Scores a judge picks with one tap, from 0 to 10 in halves.
  static final _scores = [for (var i = 0; i <= 20; i++) i / 2];

  Future<void> _pick(String entry, BeltExamEntry e, ExamPart p) async {
    final now = _marks[entry]?[p]?.score;
    final picked = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${p.label} · ${e.fullName}', style: AppTextStyle.h3, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('Từ 5 điểm là đạt.', style: AppTextStyle.small, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final s in _scores.reversed)
                SizedBox(
                  width: 62,
                  height: 48,
                  child: Material(
                    color: s == now ? _ink(s >= kExamPassScore) : _soft(s >= kExamPassScore),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      key: ValueKey('judge-score:${ExamMark.scoreText(s)}'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.of(context).pop(s),
                      child: Center(
                        child: Text(ExamMark.scoreText(s),
                            style: AppTextStyle.h3.copyWith(color: s == now ? UIColor.white : _ink(s >= kExamPassScore))),
                      ),
                    ),
                  ),
                ),
            ]),
            if (now != null) ...[
              const SizedBox(height: 12),
              AppOutlineButton(
                key: const ValueKey('judge-score-clear'),
                label: 'Xóa điểm',
                icon: Icons.backspace_outlined,
                onPressed: () => Navigator.of(context).pop(-1.0),
              ),
            ],
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _change(entry, p, picked < 0 ? null : ExamMark.score(picked));
  }

  Widget _cell(BeltExamEntry e, ExamPart p, bool open) {
    final entry = e.id!;
    final mark = _marks[entry]?[p];
    final box = Container(
      height: 42,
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
    final field = !open
        ? box
        : Semantics(
            button: true,
            label: '${p.label}: ${mark?.label ?? 'chưa chấm'}',
            child: InkWell(
              key: ValueKey('judge-mark:$entry|${p.name}'),
              borderRadius: BorderRadius.circular(8),
              onTap: _passFail
                  // blank, Đạt, Không đạt, blank
                  ? () => _change(
                      entry, p, switch (mark?.passes) { null => const ExamMark.verdict(true), true => const ExamMark.verdict(false), false => null })
                  : () => _pick(entry, e, p),
              child: box,
            ),
          );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(p.label, style: AppTextStyle.small, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          field,
        ]),
      ),
    );
  }

  Widget _candidate(ExamJudgeSheet sheet, BeltExamEntry e, int n, bool showClub) {
    final done = _done(e.id);
    final verdict = _verdictOf[e.id];
    return Container(
      key: ValueKey('judge-entry:${e.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: UIColor.white,
        border: Border.all(color: done ? UIColor.success : UIColor.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('$n. ${e.fullName}', style: AppTextStyle.bodyStrong)),
          if (done) const Icon(Icons.check_circle_rounded, color: UIColor.success, size: 20),
        ]),
        Text(
          [if (showClub) ?sheet.clubs[e.clubId], e.currentBelt ?? 'Chưa có đai', 'thi ${e.targetBelt}'].join(' · '),
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final p in _parts) _cell(e, p, sheet.open)]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Kết luận:', style: AppTextStyle.label),
          for (final (passes, label) in const [(true, 'Đạt'), (false, 'Không đạt')])
            ChoiceChip(
              key: ValueKey('judge-verdict:${e.id}:$passes'),
              label: Text(label, style: AppTextStyle.bodyStrong.copyWith(color: verdict == passes ? UIColor.white : _ink(passes))),
              selected: verdict == passes,
              selectedColor: _ink(passes),
              backgroundColor: _soft(passes),
              showCheckmark: false,
              side: BorderSide(color: _ink(passes)),
              onSelected: sheet.open ? (_) => _verdict(e.id!, passes) : null,
            ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    final Widget body;
    if (sheet == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _closed
              ? const AppEmptyState(
                  key: ValueKey('judge-page-closed'),
                  icon: Icons.link_off_rounded,
                  title: 'Link chấm thi đã đóng',
                  message: 'Link không đúng, đã đóng hoặc hết hạn. Xin câu lạc bộ link mới.',
                )
              : _offline
                  ? AppEmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: 'Chưa mở được bảng chấm',
                      message: '${_loadError ?? 'Không có kết nối.'} Kiểm tra Wi-Fi hoặc 4G của máy rồi tải lại trang.',
                    )
                  : const CircularProgressIndicator(),
        ),
      );
    } else {
      final groups = sheet.groups.synced(sheet.entries);
      final all = examCallOrder(groups, [for (final e in sheet.entries) if (e.id != null) e]);
      final done = all.where((x) => _done(x.$2.id)).length;
      final next = groups.after(_group);
      final showClub = {for (final (_, e) in all) e.clubId}.length > 1;
      final q = _search.text.trim();
      String? heading;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: UIColor.sidebar,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('CHẤM THI · ${sheet.examName}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.h3.copyWith(color: UIColor.onDark)),
                Text(sheet.judgeLabel, key: const ValueKey('judge-page-label'), style: AppTextStyle.bodyStrong.copyWith(color: UIColor.onDark)),
                Text(
                  [if (sheet.examDate != null) 'Ngày thi ${formatDate(sheet.examDate)}', 'dùng đến ${formatDateTime(sheet.expiresAt)}'].join(' · '),
                  style: AppTextStyle.small.copyWith(color: UIColor.onDarkMuted),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$done/${all.length}', key: const ValueKey('judge-page-count'), style: AppTextStyle.h2.copyWith(color: UIColor.onDark)),
              Text('đã chấm', style: AppTextStyle.small.copyWith(color: UIColor.onDarkMuted)),
            ]),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AppNotice(sheet.open
                      ? '${_parts.length == ExamPart.values.length ? 'Chấm đủ 5 phần' : 'Bạn chấm ${_parts.map((p) => p.label).join(', ')}'} cho từng thí sinh: '
                          '${_passFail ? 'chạm vào ô để ghi Đạt, chạm lần nữa là Không đạt' : 'chạm vào ô rồi chọn điểm (từ 5 là đạt)'}, '
                          'kết luận Đạt / Không đạt tự điền khi chấm đủ, có thể bấm đổi. Điểm tự lưu sau mỗi lần nhập'
                          '${_savedAt == null ? '' : ', lần cuối lúc ${formatDateTime(_savedAt)}'}.'
                      : 'Câu lạc bộ đã gửi bảng chấm hoặc đã hết hạn nhận kết quả: chỉ xem được điểm đã chấm.'),
                  if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true, key: const ValueKey('judge-page-error'))],
                  if (sheet.open) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('Cách ghi:', style: AppTextStyle.label),
                      for (final (passFail, label) in const [(false, 'Điểm số'), (true, 'Đạt / Không đạt')])
                        ChoiceChip(
                          key: ValueKey('judge-mode:${passFail ? 'verdict' : 'score'}'),
                          label: Text(label),
                          selected: _passFail == passFail,
                          onSelected: (_) => setState(() => _passFail = passFail),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  if (!groups.isEmpty) ...[
                    AppDropdown<int>(
                      key: ValueKey('judge-group:$_group'),
                      label: 'Nhóm đang thi',
                      value: _group,
                      items: [
                        for (final g in groups.groups)
                          if (g.seats.isNotEmpty)
                            (g.no, '${examGroupLabel(groups, g)} (${g.seats.where((s) => _done(s.entryId)).length}/${g.seats.length})'),
                        (0, 'Tất cả thí sinh'),
                      ],
                      onChanged: (g) => setState(() => _group = g ?? 0),
                    ),
                    const SizedBox(height: 10),
                  ],
                  AppTextField(
                    controller: _search,
                    hint: 'Tìm theo tên',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (_) => setState(() {}),
                  ),
                  for (final (n, e) in all)
                    // a name is looked for in every group
                    if (q.isEmpty ? _group == 0 || groups.groupOf(e.id)?.no == _group : searchMatches(e.fullName, q)) ...[
                      if (examHeading(groups, e) case final h when h != heading)
                        Padding(padding: const EdgeInsets.only(top: 18), child: Text(heading = h, style: AppTextStyle.h3)),
                      _candidate(sheet, e, n, showClub),
                    ],
                  if (q.isEmpty && next != null) ...[
                    const SizedBox(height: 16),
                    AppButton(
                      key: const ValueKey('judge-next-group'),
                      label: 'Sang ${examGroupLabel(groups, next)}',
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () => setState(() => _group = next.no),
                    ),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ]);
    }
    return Scaffold(backgroundColor: UIColor.page, body: SafeArea(child: body));
  }
}
