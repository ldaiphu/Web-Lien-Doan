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

// ------------------------------------------------------------------ what goes to the screen

/// Sends a belt exam's results to the big screen, group by group. With [auto] it goes through the
/// groups whose results are all in by itself, a newly finished one first; it lives as long as the page
/// that owns it, so marks can be typed meanwhile.
class ExamProjector extends ChangeNotifier {
  final AppState state;
  final BeltExam exam;
  final List<BeltExamEntry> Function() entries;
  final ExamGrouping Function() groups;
  final ExamResult Function(String entryId) resultOf;

  /// The result is final enough to go up without anybody pressing a button.
  final bool Function(String entryId) readyOf;

  /// Parts that neither a judge nor the club marks: the results go up without them.
  final List<ExamPart> Function()? leftOut;

  /// Brings in what the judges finished since; null when nothing more can be marked.
  final Future<void> Function()? pull;

  ExamProjector({
    required this.state,
    required this.exam,
    required this.entries,
    required this.groups,
    required this.resultOf,
    required this.readyOf,
    this.leftOut,
    this.pull,
  }) {
    _stop = listenExamResult((m) {
      if (m == _hello) broadcastExamResult(_message(frame));
    });
  }

  late final void Function() _stop;
  late ExamScreenFrame frame = _waiting;
  final Set<int> shown = {};
  bool showFailed = false;

  /// What the group on show was sent with: [showFailed] counts from the next group on.
  bool _sentFailed = false;

  /// Portraits on the screen, for the groups and the honours, where a master allows them. While off,
  /// none is sent.
  bool _photos = false;
  bool get photosAllowed => state.federation.examPhotos;
  bool get showPhotos => _photos && photosAllowed;
  set showPhotos(bool on) {
    _photos = on;
    _redraw();
    if (on) _loadPhotos();
    notifyListeners();
  }

  /// Portrait addresses by entry, for the members this account may see.
  Map<String, String> _urls = const {};

  Future<void> _loadPhotos() async {
    if (!showPhotos) return;
    final portraits = {for (final a in state.athletes) a.id: ?a.portraitPath};
    final paths = {for (final e in entries()) e.id!: ?portraits[e.athleteId]};
    if (paths.isEmpty) return;
    try {
      final urls = await state.repo.imageUrls(paths.values);
      if (_gone) return;
      _urls = {for (final MapEntry(:key, :value) in paths.entries) key: ?urls[value]};
      _redraw();
    } catch (_) {
      // the results show without the photos
    }
  }

  /// The honours on show, to draw them again when the portraits change.
  List<BeltExamEntry> _honoured = const [];

  void _redraw() {
    final g = current == null ? null : groups().groups.where((g) => g.no == current).firstOrNull;
    if (g != null) {
      _send(_groupFrame(g));
    } else if (_honoured.isNotEmpty) {
      _send(_heldFrame(frame.kind));
    }
  }

  bool offline = false;
  bool _gone = false;

  /// The group on show; null for the waiting screen and the honours.
  int? current;

  static const paces = [8, 12, 20, 30];
  int _seconds = 12;
  int get seconds => _seconds;
  set seconds(int s) {
    _seconds = s;
    if (_auto) _plan();
    notifyListeners();
  }

  bool _auto = false;
  bool get auto => _auto;
  set auto(bool on) {
    if (_auto == on) return;
    _auto = on;
    _timer?.cancel();
    if (on) _step();
    notifyListeners();
  }

  Timer? _timer;
  void _plan() {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: _seconds), _step);
  }

  String get _host => exam.clubId == null ? '' : state.clubName(exam.clubId!);
  ExamScreenFrame get _waiting => ExamScreenFrame(exam: exam.name, host: _host);
  static String _message(ExamScreenFrame f) => jsonEncode({'v': 1, ...f.toJson()});

  List<String> _idsOf(ExamGroup g, Set<String?> known) => [for (final s in g.seats) if (known.contains(s.entryId)) s.entryId];
  bool _ready(ExamGroup g, Set<String?> known) {
    final ids = _idsOf(g, known);
    return ids.isNotEmpty && ids.every(readyOf);
  }

  /// One turn: fresh marks, then the next group. A group seen for the first time goes before the others.
  Future<void> _step() async {
    if (pull != null) {
      try {
        await pull!();
        offline = false;
      } catch (_) {
        offline = true;
      }
    }
    await _loadPhotos();
    if (_gone || !_auto) return;
    final known = {for (final e in entries()) e.id};
    final ready = [for (final g in groups().groups) if (_ready(g, known)) g];
    final next = ready.where((g) => !shown.contains(g.no)).firstOrNull ??
        ready.where((g) => g.no > (current ?? 0)).firstOrNull ??
        ready.firstOrNull;
    if (next == null) {
      current = null;
      _honoured = const [];
      _send(_waiting);
    } else {
      showGroup(next);
    }
    _plan();
  }

  void _send(ExamScreenFrame f) {
    // the same again would only flicker
    final changed = _message(f) != _message(frame);
    frame = f;
    if (changed) broadcastExamResult(_message(f));
    notifyListeners();
  }

  ExamScreenPerson person(BeltExamEntry e) => ExamScreenPerson(
        number: groups().numberOf(e.id),
        name: e.fullName,
        birthYear: e.birthYear,
        club: state.clubName(e.clubId),
        level: examLevelName(e.targetBelt),
        photo: showPhotos ? _urls[e.id] : null,
        result: resultOf(e.id!),
      );

  void showGroup(ExamGroup g) {
    shown.add(g.no);
    current = g.no;
    _honoured = const [];
    _sentFailed = showFailed;
    if (_auto) _plan();
    _send(_groupFrame(g));
    _loadPhotos();
  }

  ExamScreenFrame _groupFrame(ExamGroup g) {
    final grouping = groups();
    final byId = {for (final e in entries()) e.id: e};
    // who gets ready now: the next group of this mat still without results
    final next = grouping.groups
        .where((x) => x.no > g.no && x.mat == g.mat && _idsOf(x, byId.keys.toSet()).any((id) => resultOf(id) == ExamResult.pending))
        .firstOrNull;
    return ExamScreenFrame.ofGroup(
      exam: exam.name,
      host: _host,
      heading: examGroupLabel(grouping, g),
      next: next == null ? '' : examGroupLabel(grouping, next),
      people: [for (final s in g.seats) if (byId[s.entryId] case final e?) person(e)],
      showFailed: _sentFailed,
    );
  }

  /// The waiting screen or the honours: both stay until something else is chosen.
  void hold([ExamScreenKind kind = ExamScreenKind.waiting, List<BeltExamEntry> people = const []]) {
    auto = false;
    current = null;
    _honoured = people;
    _send(_heldFrame(kind));
    _loadPhotos();
  }

  ExamScreenFrame _heldFrame(ExamScreenKind kind) =>
      ExamScreenFrame(kind: kind, exam: exam.name, host: _host, people: [for (final e in _honoured) person(e)]);

  void changed() => notifyListeners();

  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _timer?.cancel();
    _stop();
    super.dispose();
  }
}

// ------------------------------------------------------------------ the control window

/// "Chiếu kết quả": opens the big screen, lets the groups go round by themselves or one by one, and at
/// the end announces "Á khoa" and "Thủ khoa". The screen only gets what [projector] sends.
class ExamResultControl extends StatefulWidget {
  final ExamProjector projector;

  /// A candidate's average score, only to suggest the honours.
  final double? Function(String entryId) averageOf;

  /// Gives or (null) takes back "Thủ khoa" / "Á khoa"; null when the results are locked.
  final FutureOr<void> Function(String entryId, ExamResult? honor)? onHonor;

  const ExamResultControl({super.key, required this.projector, required this.averageOf, this.onHonor});

  @override
  State<ExamResultControl> createState() => _ExamResultControlState();
}

class _ExamResultControlState extends State<ExamResultControl> {
  String? _error;

  ExamProjector get _p => widget.projector;
  ExamScreenFrame get _frame => _p.frame;
  ExamGrouping get _groups => _p.groups();

  List<BeltExamEntry> _holders(ExamResult honor) => [for (final e in _p.entries()) if (_p.resultOf(e.id!) == honor) e];

  /// First the title alone, for the suspense; the names go to the screen on the second press.
  void _announce(ExamResult honor) {
    final kind = honor == ExamResult.top ? ExamScreenKind.top : ExamScreenKind.runnerUp;
    _p.hold(kind, _frame.kind != kind || _frame.people.isNotEmpty ? const [] : _holders(honor));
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
    final known = {for (final e in _p.entries()) e.id};
    final results = [for (final s in g.seats) if (known.contains(s.entryId)) _p.resultOf(s.entryId)];
    final pending = results.where((r) => r == ExamResult.pending).length;
    final on = _p.current == g.no;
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
            Text(examGroupLabel(_groups, g), style: AppTextStyle.bodyStrong),
            Text(
              [
                pending > 0 ? 'Còn $pending/${results.length} người chưa có kết quả' : 'Đạt ${results.where((r) => r.passes).length}/${results.length}',
                if (on) 'đang chiếu' else if (_p.shown.contains(g.no)) 'đã chiếu',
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
          onPressed: pending > 0 || results.isEmpty ? null : () => _p.showGroup(g),
        ),
      ]),
    );
  }

  Widget _honorPanel(ExamResult honor) {
    final holders = _holders(honor);
    final open = [for (final e in _p.entries()) if (_p.resultOf(e.id!) == ExamResult.passed) e]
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
  Widget build(BuildContext context) => ListenableBuilder(listenable: _p, builder: (context, _) => _dialog(context));

  Widget _dialog(BuildContext context) {
    final phone = isPhone(context);
    return AppDialog(
      key: const ValueKey('result-control'),
      title: 'Chiếu kết quả thi',
      subtitle: _p.exam.name,
      maxWidth: 820,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Mở màn hình chiếu, kéo sang TV hoặc máy chiếu nối với máy này rồi bấm đúp để toàn màn hình. Màn hình chỉ hiện Đạt, không hiện điểm; '
          'thủ khoa và á khoa cũng chỉ hiện Đạt cho tới khi bạn công bố. Giữ trang chấm thi này mở trong lúc chiếu.',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          AppButton(
            key: const ValueKey('result-open-screen'),
            label: 'Mở màn hình chiếu',
            icon: Icons.open_in_new_rounded,
            onPressed: () {
              openWindow('/ket-qua-thi', 'exam-result');
              if (_frame.kind == ExamScreenKind.waiting) _p.auto = true;
            },
          ),
          AppOutlineButton(
            key: const ValueKey('result-wait'),
            label: 'Màn hình chờ',
            icon: Icons.hourglass_empty_rounded,
            onPressed: _p.hold,
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Switch(
            key: const ValueKey('result-auto'),
            value: _p.auto,
            activeTrackColor: UIColor.red,
            onChanged: (v) => _p.auto = v,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tự động chiếu', style: AppTextStyle.label),
              Text(
                'Lần lượt chiếu các nhóm đã có đủ kết quả. Nhóm vừa chấm xong tự lên màn hình, không cần bấm: nhóm chấm bằng link khi mọi '
                'giám khảo đã chấm đủ phần của mình và kết luận, nhóm nhập tay khi đã lưu điểm. Giám khảo chia đều Đạt và Không đạt thì ban '
                'giám khảo quyết định.',
                style: AppTextStyle.small,
              ),
            ]),
          ),
        ]),
        if (_p.auto) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Đổi nhóm sau', style: AppTextStyle.label),
            for (final s in ExamProjector.paces)
              ChoiceChip(
                key: ValueKey('result-pace:$s'),
                label: Text('$s giây'),
                selected: _p.seconds == s,
                onSelected: (_) => _p.seconds = s,
              ),
          ]),
        ],
        if (_p.auto && (_p.leftOut?.call() ?? const []).isNotEmpty) ...[
          const SizedBox(height: 8),
          AppNotice(
            'Chưa ai chấm ${_p.leftOut!().map((p) => p.label).join(', ')}, nên kết quả chiếu lên chưa tính phần này. Nếu kỳ thi có phần này, '
            'tắt tự động chiếu rồi nhập điểm ở Bảng chấm thi trước.',
            key: const ValueKey('result-left-out'),
          ),
        ],
        if (_p.auto && _p.offline) ...[
          const SizedBox(height: 8),
          const AppNotice('Chưa lấy được điểm mới của giám khảo, đang thử lại. Các nhóm đã có vẫn chiếu.', error: true),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Switch(
            key: const ValueKey('result-show-failed'),
            value: _p.showFailed,
            activeTrackColor: UIColor.red,
            onChanged: (v) => setState(() => _p.showFailed = v),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hiện cả người không đạt', style: AppTextStyle.label),
              Text('Nên tắt: màn hình chỉ nêu tên người đạt, người không đạt được báo riêng. Áp dụng từ nhóm chiếu kế tiếp.', style: AppTextStyle.small),
            ]),
          ),
        ]),
        if (_p.photosAllowed) ...[
          const SizedBox(height: 8),
          Row(children: [
            Switch(
              key: const ValueKey('result-show-photos'),
              value: _p.showPhotos,
              activeTrackColor: UIColor.red,
              onChanged: (v) => _p.showPhotos = v,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hiện ảnh chân dung võ sinh', style: AppTextStyle.label),
                Text('Lấy từ hồ sơ thành viên, hiện cả khi công bố thủ khoa, á khoa. Bật, tắt là màn hình đổi ngay. Ai chưa có ảnh thì hiện hình người.', style: AppTextStyle.small),
              ]),
            ),
          ]),
        ],
        const SizedBox(height: 14),
        Text('Kết quả từng nhóm', style: AppTextStyle.h3),
        for (final g in _groups.groups)
          if (g.seats.isNotEmpty) _groupRow(g),
        const SizedBox(height: 20),
        Text('Công bố cuối kỳ thi', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Ban giám khảo chọn; danh sách xếp theo điểm trung bình từ cao xuống. Bấm lần đầu màn hình chỉ hiện danh hiệu và ngừng tự động chiếu, bấm lần nữa mới mở tên.',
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
    // with portraits the rows are taller, so a small group goes in two columns
    final photos = people.any((p) => p.photo != null);
    final cols = portrait || people.length <= (photos ? 3 : 5) ? 1 : (people.length <= 12 ? 2 : 3);
    final rows = max((people.length / cols).ceil(), photos ? 3 : 5);
    final k = cols == 3 ? 0.66 : (cols == 2 ? 0.8 : 1.0);
    Widget tile(ExamScreenPerson p, double h) {
      final ok = p.result.passes;
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 18 * s * k),
        decoration: BoxDecoration(color: UIColor.scoreBar, borderRadius: BorderRadius.circular(12 * s)),
        child: Row(children: [
          if (p.number != null)
            SizedBox(width: 74 * s * k, child: Text('${p.number}', style: AppTextStyle.scoreDigits(38 * s * k, UIColor.scoreWarn))),
          if (photos) ...[
            _Portrait(url: p.photo, height: h - 12 * s, radius: 8 * s, color: UIColor.scoreDim),
            SizedBox(width: 16 * s * k),
          ],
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
                final h = min((c.maxHeight - gap * (rows - 1)) / rows, (photos ? 170 : 96) * s);
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final p in people) SizedBox(width: (c.maxWidth - gap * (cols - 1)) / cols - 0.01, height: h - 0.01, child: tile(p, h)),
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
    final photos = people.any((p) => p.photo != null);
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
                      if (photos) ...[
                        _Portrait(url: p.photo, height: 280 * s * k, radius: 16 * s, color: color, border: 5 * s),
                        SizedBox(height: 16 * s * k),
                      ],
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
}

/// A 3 × 4 portrait; a figure stands in for a missing one.
class _Portrait extends StatelessWidget {
  final String? url;
  final double height;
  final double radius;
  final Color color;
  final double border;

  const _Portrait({required this.url, required this.height, required this.radius, required this.color, this.border = 0});

  @override
  Widget build(BuildContext context) {
    final width = height * 3 / 4;
    final none = Center(child: Icon(Icons.person_rounded, size: width * 0.62, color: color));
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: UIColor.scoreBg,
        border: border == 0 ? null : Border.all(color: color, width: border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: url == null
          ? none
          : Image(image: shownSize(context, NetworkImage(url!), width, height), fit: BoxFit.cover, errorBuilder: (_, _, _) => none),
    );
  }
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
