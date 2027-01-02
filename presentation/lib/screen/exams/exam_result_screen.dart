import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/exams/exam_groups.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// What a big screen sends when it opens, so the control window answers with the frame on show.
const _hello = '{"hello":true}';

/// Groups already put on the big screen, by exam, while the page stays open.
final _shownGroups = <String, Set<int>>{};

// ------------------------------------------------------------------ the control window

/// "Chiếu kết quả": sends a group's results to the big screen once every one of them is known, and at
/// the end announces "Á khoa" and "Thủ khoa". The screen only gets what is sent from here.
class ExamResultControl extends StatefulWidget {
  final BeltExam exam;
  final List<BeltExamEntry> entries;
  final ExamGrouping groups;
  final ExamResult Function(String entryId) resultOf;

  /// A candidate's average score, only to suggest the honours.
  final double? Function(String entryId) averageOf;

  /// Gives or (null) takes back "Thủ khoa" / "Á khoa"; null when the results are locked.
  final FutureOr<void> Function(String entryId, ExamResult? honor)? onHonor;

  const ExamResultControl({
    super.key,
    required this.exam,
    required this.entries,
    required this.groups,
    required this.resultOf,
    required this.averageOf,
    this.onHonor,
  });

  @override
  State<ExamResultControl> createState() => _ExamResultControlState();
}

class _ExamResultControlState extends State<ExamResultControl> {
  late ExamScreenFrame _frame = _waiting();
  late final void Function() _stop;
  bool _showFailed = false;
  String? _error;

  late final Set<int> _shown = _shownGroups.putIfAbsent(widget.exam.id ?? '', () => {});
  late final _byId = {for (final e in widget.entries) e.id: e};

  String get _host => widget.exam.clubId == null ? '' : AppScope.read(context).clubName(widget.exam.clubId!);

  ExamScreenFrame _waiting() => ExamScreenFrame(exam: widget.exam.name, host: _host);

  @override
  void initState() {
    super.initState();
    _stop = listenExamResult((m) {
      if (m == _hello) _send(_frame);
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _send(ExamScreenFrame frame) {
    broadcastExamResult(jsonEncode({'v': 1, ...frame.toJson()}));
    if (mounted) setState(() => _frame = frame);
  }

  ExamScreenPerson _person(BeltExamEntry e, {String? photo}) => ExamScreenPerson(
        number: widget.groups.numberOf(e.id),
        name: e.fullName,
        birthYear: e.birthYear,
        club: AppScope.read(context).clubName(e.clubId),
        level: examLevelName(e.targetBelt),
        photo: photo,
        result: widget.resultOf(e.id!),
      );

  void _showGroup(ExamGroup g) {
    final next = widget.groups.after(g.no);
    _shown.add(g.no);
    _send(ExamScreenFrame.ofGroup(
      exam: widget.exam.name,
      host: _host,
      heading: examGroupLabel(widget.groups, g),
      next: next == null ? '' : examGroupLabel(widget.groups, next),
      people: [for (final s in g.seats) if (_byId[s.entryId] case final e?) _person(e)],
      showFailed: _showFailed,
    ));
  }

  List<BeltExamEntry> _holders(ExamResult honor) => [for (final e in widget.entries) if (widget.resultOf(e.id!) == honor) e];

  /// First the title alone, for the suspense; the names go to the screen on the second press.
  Future<void> _announce(ExamResult honor) async {
    final kind = honor == ExamResult.top ? ExamScreenKind.top : ExamScreenKind.runnerUp;
    if (_frame.kind != kind || _frame.people.isNotEmpty) {
      _send(ExamScreenFrame(kind: kind, exam: widget.exam.name, host: _host));
      return;
    }
    final state = AppScope.read(context);
    final holders = _holders(honor);
    final paths = {
      for (final e in holders) e.id: ?state.athletes.where((a) => a.id == e.athleteId && e.athleteId != null).firstOrNull?.portraitPath,
    };
    var urls = const <String, String>{};
    if (paths.isNotEmpty) {
      try {
        urls = await state.repo.imageUrls(paths.values);
      } catch (_) {
        // the name shows without the photo
      }
    }
    if (!mounted) return;
    _send(ExamScreenFrame(kind: kind, exam: widget.exam.name, host: _host, people: [for (final e in holders) _person(e, photo: urls[paths[e.id]])]));
  }

  Future<void> _honor(String entryId, ExamResult? honor) async {
    setState(() => _error = null);
    try {
      await widget.onHonor!(entryId, honor);
    } catch (e) {
      _error = AppException.from(e).message;
    }
    if (mounted) setState(() {});
  }

  Widget _groupRow(ExamGroup g) {
    final results = [for (final s in g.seats) if (_byId.containsKey(s.entryId)) widget.resultOf(s.entryId)];
    final pending = results.where((r) => r == ExamResult.pending).length;
    final on = _frame.kind == ExamScreenKind.group && _frame.heading == examGroupLabel(widget.groups, g);
    return Container(
      key: ValueKey('result-group:${g.no}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: on ? UIColor.successSoft : UIColor.white,
        border: Border.all(color: on ? UIColor.success : UIColor.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(examGroupLabel(widget.groups, g), style: AppTextStyle.bodyStrong),
            Text(
              [
                pending > 0 ? 'Còn $pending/${results.length} người chưa có kết quả' : 'Đạt ${results.where((r) => r.passes).length}/${results.length}',
                if (on) 'đang chiếu' else if (_shown.contains(g.no)) 'đã chiếu',
              ].join(' · '),
              style: AppTextStyle.small,
            ),
          ]),
        ),
        const SizedBox(width: 10),
        AppOutlineButton(
          key: ValueKey('result-show:${g.no}'),
          label: 'Chiếu',
          icon: Icons.connected_tv_outlined,
          compact: true,
          onPressed: pending > 0 || results.isEmpty ? null : () => _showGroup(g),
        ),
      ]),
    );
  }

  Widget _honorPanel(ExamResult honor) {
    final holders = _holders(honor);
    final open = [for (final e in widget.entries) if (widget.resultOf(e.id!) == ExamResult.passed) e]
      ..sort((a, b) => (widget.averageOf(b.id!) ?? -1).compareTo(widget.averageOf(a.id!) ?? -1));
    final kind = honor == ExamResult.top ? ExamScreenKind.top : ExamScreenKind.runnerUp;
    final waiting = _frame.kind == kind && _frame.people.isEmpty;
    String line(BeltExamEntry e) {
      final avg = widget.averageOf(e.id!);
      return [e.fullName, examLevelName(e.targetBelt), if (avg != null) ExamMark.scoreText((avg * 100).round() / 100)].join(' · ');
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(honor.label, style: AppTextStyle.h3),
        for (final e in holders)
          Row(children: [
            Expanded(child: Text(line(e), style: AppTextStyle.bodyStrong)),
            if (widget.onHonor != null)
              IconButton(
                key: ValueKey('honor-remove:${e.id}'),
                tooltip: 'Bỏ ${honor.label}',
                onPressed: () => _honor(e.id!, null),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
          ]),
        if (widget.onHonor != null) ...[
          const SizedBox(height: 8),
          AppDropdown<String>(
            // a new field after each choice, so it is blank again
            key: ValueKey('honor-pick:${honor.value}:${holders.length}'),
            value: null,
            hint: open.isEmpty ? 'Chưa có thí sinh đạt' : (holders.isEmpty ? 'Chọn thí sinh' : 'Thêm người đồng hạng'),
            items: [for (final e in open) (e.id!, line(e))],
            onChanged: (id) {
              if (id != null) _honor(id, honor);
            },
          ),
        ],
        const SizedBox(height: 10),
        AppButton(
          key: ValueKey('honor-show:${honor.value}'),
          label: waiting ? 'Mở tên ${honor.label.toLowerCase()}' : 'Công bố ${honor.label.toLowerCase()}',
          icon: waiting ? Icons.celebration_outlined : Icons.emoji_events_outlined,
          onPressed: holders.isEmpty ? null : () => _announce(honor),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    return AppDialog(
      key: const ValueKey('result-control'),
      title: 'Chiếu kết quả thi',
      subtitle: widget.exam.name,
      maxWidth: 820,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Mở màn hình chiếu, kéo sang TV hoặc máy chiếu nối với máy này rồi bấm đúp để toàn màn hình. Màn hình chỉ hiện Đạt, không hiện điểm; '
          'thủ khoa và á khoa cũng chỉ hiện Đạt cho tới khi bạn công bố. Giữ cửa sổ này mở trong lúc chiếu.',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          AppButton(
            key: const ValueKey('result-open-screen'),
            label: 'Mở màn hình chiếu',
            icon: Icons.open_in_new_rounded,
            onPressed: () => openWindow('/ket-qua-thi', 'exam-result'),
          ),
          AppOutlineButton(
            key: const ValueKey('result-wait'),
            label: 'Màn hình chờ',
            icon: Icons.hourglass_empty_rounded,
            onPressed: () => _send(_waiting()),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Switch(
            key: const ValueKey('result-show-failed'),
            value: _showFailed,
            activeTrackColor: UIColor.red,
            onChanged: (v) => setState(() => _showFailed = v),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hiện cả người không đạt', style: AppTextStyle.label),
              Text('Nên tắt: màn hình chỉ nêu tên người đạt, người không đạt được báo riêng. Áp dụng từ lần bấm "Chiếu" sau.', style: AppTextStyle.small),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Text('Kết quả từng nhóm', style: AppTextStyle.h3),
        for (final g in widget.groups.groups)
          if (g.seats.isNotEmpty) _groupRow(g),
        const SizedBox(height: 20),
        Text('Công bố cuối kỳ thi', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Ban giám khảo chọn; danh sách xếp theo điểm trung bình từ cao xuống. Bấm lần đầu màn hình chỉ hiện danh hiệu, bấm lần nữa mới mở tên.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        ResponsiveGrid(columns: phone ? 1 : 2, children: [_honorPanel(ExamResult.runnerUp), _honorPanel(ExamResult.top)]),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

// ------------------------------------------------------------------ the big screen

/// `/ket-qua-thi`: the big screen of a belt exam. It shows what the control window of this browser
/// sends; nothing goes through the internet.
class ExamResultScreen extends StatefulWidget {
  /// Shown before any message (tests).
  final ExamScreenFrame? initialFrame;

  const ExamResultScreen({super.key, this.initialFrame});

  @override
  State<ExamResultScreen> createState() => _ExamResultScreenState();
}

class _ExamResultScreenState extends State<ExamResultScreen> {
  late ExamScreenFrame? _frame = widget.initialFrame;
  late final void Function() _stop;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    _stop = listenExamResult((m) {
      try {
        final j = jsonDecode(m) as Map<String, dynamic>;
        if (j['v'] != 1 || !mounted) return;
        setState(() {
          _frame = ExamScreenFrame.fromJson(j);
          _n++;
        });
      } catch (_) {
        // not a frame: the screen stays as it is
      }
    });
    broadcastExamResult(_hello);
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: UIColor.scoreBg,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: toggleFullscreen,
          child: LayoutBuilder(builder: (context, c) {
            // everything is sized for a 1280 × 720 screen
            final s = min(c.maxWidth / 1280, c.maxHeight / 720).clamp(0.3, 4.0);
            final f = _frame;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: 40 * s, vertical: 28 * s),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                child: KeyedSubtree(
                  key: ValueKey(_n),
                  child: SizedBox.expand(
                    child: f == null
                        ? _Centered(s: s, title: 'Đang chờ kết quả…', note: 'Mở "Chiếu kết quả" của kỳ thi trong một thẻ khác của trình duyệt này.')
                        : switch (f.kind) {
                            ExamScreenKind.waiting => _Centered(s: s, title: f.exam, note: [if (f.host.isNotEmpty) f.host, 'Kết quả từng nhóm sẽ hiện tại đây'].join(' · ')),
                            ExamScreenKind.group => _GroupResults(frame: f, s: s, size: c.biggest),
                            _ => _Honours(frame: f, s: s),
                          },
                  ),
                ),
              ),
            );
          }),
        ),
      );
}

class _Centered extends StatelessWidget {
  final double s;
  final String title;
  final String note;

  const _Centered({required this.s, required this.title, required this.note});

  @override
  Widget build(BuildContext context) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        FederationLogo(size: 130 * s),
        SizedBox(height: 28 * s),
        Flexible(child: Text(title, textAlign: TextAlign.center, style: AppTextStyle.display(46 * s, UIColor.white), overflow: TextOverflow.ellipsis, maxLines: 3)),
        SizedBox(height: 14 * s),
        Text(note, textAlign: TextAlign.center, style: AppTextStyle.h2.copyWith(fontSize: 22 * s, color: UIColor.scoreDim)),
      ]);
}

class _GroupResults extends StatelessWidget {
  final ExamScreenFrame frame;
  final double s;
  final Size size;

  const _GroupResults({required this.frame, required this.s, required this.size});

  @override
  Widget build(BuildContext context) {
    final people = frame.people;
    final portrait = size.width < size.height;
    final cols = portrait || people.length <= 5 ? 1 : (people.length <= 12 ? 2 : 3);
    final rows = max((people.length / cols).ceil(), 5);
    final k = cols == 3 ? 0.66 : (cols == 2 ? 0.8 : 1.0);
    Widget tile(ExamScreenPerson p) {
      final ok = p.result.passes;
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 18 * s * k),
        decoration: BoxDecoration(color: UIColor.scoreBar, borderRadius: BorderRadius.circular(12 * s)),
        child: Row(children: [
          if (p.number != null)
            SizedBox(width: 74 * s * k, child: Text('${p.number}', style: AppTextStyle.scoreDigits(38 * s * k, UIColor.scoreWarn))),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: AppTextStyle.h1.copyWith(fontSize: 32 * s * k, color: UIColor.white)),
                Text(['${p.birthYear}', if (p.club.isNotEmpty) p.club].join(' · '), style: AppTextStyle.body.copyWith(fontSize: 18 * s * k, color: UIColor.scoreDim)),
              ]),
            ),
          ),
          SizedBox(width: 12 * s * k),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 18 * s * k, vertical: 6 * s * k),
            decoration: BoxDecoration(color: ok ? UIColor.success : UIColor.scoreOff, borderRadius: BorderRadius.circular(8 * s)),
            child: Text(ok ? 'ĐẠT' : 'KHÔNG ĐẠT', style: AppTextStyle.h2.copyWith(fontSize: (ok ? 26 : 18) * s * k, color: UIColor.white)),
          ),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        FederationLogo(size: 64 * s),
        SizedBox(width: 18 * s),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(frame.heading, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.display(38 * s, UIColor.white)),
            Text(frame.exam, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.h2.copyWith(fontSize: 20 * s, color: UIColor.scoreDim)),
          ]),
        ),
      ]),
      SizedBox(height: 20 * s),
      Expanded(
        child: people.isEmpty
            ? Center(
                child: Text(
                  'Nhóm đã thi xong, kết quả sẽ được báo riêng cho từng thí sinh.',
                  textAlign: TextAlign.center,
                  style: AppTextStyle.h1.copyWith(fontSize: 32 * s, color: UIColor.white),
                ),
              )
            : LayoutBuilder(builder: (context, c) {
                final gap = 10 * s;
                final h = min((c.maxHeight - gap * (rows - 1)) / rows, 96 * s);
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final p in people) SizedBox(width: (c.maxWidth - gap * (cols - 1)) / cols - 0.01, height: h - 0.01, child: tile(p)),
                ]);
              }),
      ),
      if (frame.next.isNotEmpty) ...[
        SizedBox(height: 14 * s),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 20 * s, vertical: 12 * s),
          decoration: BoxDecoration(border: Border.all(color: UIColor.scoreWarn, width: 1.5 * s), borderRadius: BorderRadius.circular(12 * s)),
          child: Text('Nhóm tiếp theo: ${frame.next}', textAlign: TextAlign.center, style: AppTextStyle.h2.copyWith(fontSize: 26 * s, color: UIColor.scoreWarn)),
        ),
      ],
    ]);
  }
}

class _Honours extends StatelessWidget {
  final ExamScreenFrame frame;
  final double s;

  const _Honours({required this.frame, required this.s});

  @override
  Widget build(BuildContext context) {
    final top = frame.kind == ExamScreenKind.top;
    final color = top ? UIColor.medalGold : UIColor.medalSilver;
    final people = frame.people;
    final k = people.length > 2 ? 0.7 : 1.0;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(frame.exam, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.h2.copyWith(fontSize: 22 * s, color: UIColor.scoreDim)),
      SizedBox(height: 12 * s),
      Icon(top ? Icons.emoji_events_rounded : Icons.military_tech_rounded, size: (people.isEmpty ? 150 : 70) * s, color: color),
      Text(top ? 'THỦ KHOA' : 'Á KHOA', style: AppTextStyle.display((people.isEmpty ? 96 : 60) * s, color)),
      SizedBox(height: 20 * s),
      if (people.isEmpty)
        _Dots(s: s, color: color)
      else
        Flexible(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final p in people)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 30 * s * k),
                    child: Column(children: [
                      Container(
                        width: 210 * s * k,
                        height: 280 * s * k,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: UIColor.scoreBar,
                          border: Border.all(color: color, width: 5 * s),
                          borderRadius: BorderRadius.circular(16 * s),
                        ),
                        child: p.photo == null ? _noPhoto(color, k) : Image.network(p.photo!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _noPhoto(color, k)),
                      ),
                      SizedBox(height: 16 * s * k),
                      Text(p.name, style: AppTextStyle.h1.copyWith(fontSize: 46 * s * k, color: UIColor.white)),
                      Text(
                        [p.level, '${p.birthYear}', if (p.club.isNotEmpty) p.club].join(' · '),
                        style: AppTextStyle.h2.copyWith(fontSize: 24 * s * k, color: UIColor.scoreDim),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _noPhoto(Color color, double k) => Center(child: Icon(Icons.person_rounded, size: 130 * s * k, color: color));
}

/// Three dots lighting up in turn while everybody waits for the name.
class _Dots extends StatefulWidget {
  final double s;
  final Color color;

  const _Dots({required this.s, required this.color});

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> {
  int _at = 0;
  late final Timer _timer = Timer.periodic(const Duration(milliseconds: 450), (_) => setState(() => _at = (_at + 1) % 3));

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 26 * widget.s,
            height: 26 * widget.s,
            margin: EdgeInsets.symmetric(horizontal: 12 * widget.s),
            decoration: BoxDecoration(shape: BoxShape.circle, color: i == _at ? widget.color : UIColor.scoreOff),
          ),
      ]);
}
