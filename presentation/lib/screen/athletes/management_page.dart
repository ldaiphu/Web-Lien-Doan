import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:presentation/screen/athletes/club_photos_sheet.dart';
import 'package:presentation/screen/athletes/management_export.dart';
import 'package:presentation/screen/athletes/tuition_sheet.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Quản lý · VIP" for a Trưởng CLB whose club is not VIP: what the page does and how to get it.
Future<void> showVipInfoDialog(BuildContext context) {
  final until = AppScope.read(context).clubVipUntil;
  return showDialog(
    context: context,
    builder: (ctx) => AppDialog(
      title: 'Quản lý câu lạc bộ (VIP)',
      maxWidth: 480,
      body: Text(
        'Trang Quản lý giúp điểm danh võ sinh theo lịch tập, tải bảng tổng hợp hằng tháng và theo dõi học phí '
        '(theo tháng hoặc theo buổi, gói 1, 3, 6 tháng, số tiền còn nợ). '
        'Trang dành cho câu lạc bộ VIP: liên hệ Võ Đường Số để được kích hoạt, mỗi lần 1 tháng.'
        '${until == null ? '' : '\n\nVIP của câu lạc bộ đã hết hạn lúc ${formatDateTime(until.toLocal())}.'}',
        style: AppTextStyle.body,
      ),
      actions: [AppButton(label: 'Đã hiểu', onPressed: () => Navigator.of(ctx).pop())],
    ),
  );
}

/// "Quản lý" of a VIP club, opened from the member page: attendance of the students by the
/// training schedule ("Điểm danh"), their tuition ("Học phí", Trưởng CLB and masters) and the club's
/// photos ("Kho ảnh", the only tab left once VIP ended).
class ClubManagementView extends StatefulWidget {
  final VoidCallback onBack;

  const ClubManagementView({super.key, required this.onBack});

  @override
  State<ClubManagementView> createState() => _ClubManagementViewState();
}

enum _Tab {
  attendance(Icons.fact_check_outlined, 'Điểm danh'),
  tuition(Icons.payments_outlined, 'Học phí'),
  photos(Icons.photo_library_outlined, 'Kho ảnh');

  final IconData icon;
  final String label;

  const _Tab(this.icon, this.label);
}

class _ClubManagementViewState extends State<ClubManagementView> {
  _Tab _tab = _Tab.attendance;
  String? _loadedFor;
  ClubBook? _book;
  String? _error;

  Future<void> _load(String clubId) async {
    try {
      final book = await AppScope.read(context).loadClubBook(clubId);
      if (!mounted || _loadedFor != clubId) return;
      setState(() {
        _book = book;
        _error = null;
      });
    } catch (e) {
      if (!mounted || _loadedFor != clubId) return;
      setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _reload() async {
    final id = _loadedFor;
    if (id != null) await _load(id);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final schedule = state.contactFor(clubId)?.scheduleSlots;
    final tabs = [
      if (state.canOpenManagement) _Tab.attendance,
      if (state.canManageTuition) _Tab.tuition,
      _Tab.photos,
    ];
    final tab = tabs.contains(_tab) ? _tab : tabs.first;
    if (!state.canOpenManagement) {
      _loadedFor = null;
    } else if (clubId != _loadedFor) {
      _loadedFor = clubId;
      _book = null;
      _error = null;
      if (clubId != null) scheduleMicrotask(() => _load(clubId));
    } else if (_book != null && schedule != null && !_sameSlots(_book!.slots, schedule)) {
      // the schedule changed on the contact page meanwhile
      _book = _book!.copyWith(slots: schedule);
    }
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Võ Đường Số',
        title: 'Điểm danh, học phí & kho ảnh',
        subtitle: state.canManageTuition
            ? 'Điểm danh võ sinh theo lịch tập, tải bảng tổng hợp hằng tháng và theo dõi học phí.'
            : 'Điểm danh võ sinh theo lịch tập và tải bảng tổng hợp hằng tháng.',
      ),
      const SizedBox(height: 20),
      if (tabs.length > 1) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: _TabSwitch(tabs: [for (final t in tabs) (t, t.icon, t.label)], selected: tab, onChanged: (v) => setState(() => _tab = v)),
        ),
        const SizedBox(height: 16),
      ],
      if (clubId == null)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.apartment_outlined,
            title: 'Chọn câu lạc bộ',
            message: 'Chọn một câu lạc bộ ở ô phía trên để điểm danh, theo dõi học phí và xem kho ảnh.',
          ),
        )
      else if (tab == _Tab.photos)
        ClubPhotosSheet(key: ValueKey('club-photos:$clubId'), clubId: clubId)
      else if (_error != null)
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppNotice(_error!, error: true),
            const SizedBox(height: 12),
            AppOutlineButton(
              label: 'Thử lại',
              icon: Icons.refresh_rounded,
              onPressed: () {
                setState(() => _error = null);
                _load(clubId);
              },
            ),
          ]),
        )
      else if (_book == null)
        const AppPanel(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())))
      else if (tab == _Tab.tuition)
        TuitionSheet(book: _book!, onReload: _reload)
      else
        AttendanceSheet(book: _book!, onChanged: (b) => setState(() => _book = b)),
    ]);
  }
}

bool _sameSlots(List<TrainingSlot> a, List<TrainingSlot> b) =>
    a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

/// "Điểm danh | Học phí | Kho ảnh", "Theo buổi | Cả tháng".
class _TabSwitch<T> extends StatelessWidget {
  final List<(T, IconData, String)> tabs;
  final T selected;
  final ValueChanged<T> onChanged;

  const _TabSwitch({super.key, required this.tabs, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    Widget option((T, IconData, String) tab) {
      final (value, icon, label) = tab;
      final selected = this.selected == value;
      return Material(
        color: selected ? UIColor.white : UIColor.transparent,
        borderRadius: BorderRadius.circular(8),
        elevation: selected ? 1 : 0,
        shadowColor: UIColor.shadow,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(value),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: phone ? 9 : 14, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 17, color: selected ? UIColor.red : UIColor.iconMuted),
              SizedBox(width: phone ? 5 : 7),
              Text(label, style: AppTextStyle.label.copyWith(color: selected ? UIColor.ink : UIColor.textMuted)),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
      child: Wrap(children: [for (final t in tabs) option(t)]),
    );
  }
}

/// "Thứ 4, 09/12/2026".
String dayTitle(DateTime d) => '${weekdayLabel(d.weekday)}, ${formatDate(d)}';

/// "‹ Tháng 12/2026 ›" / "‹ Năm 2026 ›"; a null [onPrevious] or [onNext] disables that step.
class MonthStepper extends StatelessWidget {
  final String label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const MonthStepper({super.key, required this.label, required this.onPrevious, required this.onNext});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(border: Border.all(color: UIColor.fieldLine), borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'Trước',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            color: UIColor.textBody,
            disabledColor: UIColor.fieldLineDisabled,
            visualDensity: VisualDensity.compact,
          ),
          Text(label, style: AppTextStyle.h3),
          IconButton(
            tooltip: 'Sau',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
            color: UIColor.textBody,
            disabledColor: UIColor.fieldLineDisabled,
            visualDensity: VisualDensity.compact,
          ),
        ]),
      );
}

/// Small coloured square + text of a legend.
class LegendItem extends StatelessWidget {
  final String mark;
  final Color background;
  final Color? color;
  final String label;

  /// Shown instead of [mark].
  final IconData? icon;

  const LegendItem({super.key, this.mark = '', required this.background, this.color, required this.label, this.icon});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: background, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(4)),
          child: icon != null
              ? Icon(icon, size: 15, color: color)
              : Text(mark, style: AppTextStyle.bodyStrong.copyWith(color: color, height: 1)),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: AppTextStyle.small)),
      ]);
}

/// How one student's day reads on the attendance sheet: present "v" on green, excused "x" on blue,
/// absent without leave "o" on red, club off days grey. Days before the student started stay plain.
({String text, Color fill, Color ink}) attendanceLook(ClubBook book, String id, DateTime d) {
  if (book.isOff(d)) return (text: '', fill: UIColor.attendOff, ink: UIColor.textFaint);
  return switch (book.markOf(id, d)) {
    AttendanceMark.present => (text: 'v', fill: UIColor.attendPresent, ink: UIColor.white),
    AttendanceMark.excused => (text: 'x', fill: UIColor.attendExcused, ink: UIColor.white),
    null when book.counts(id, d) => (text: 'o', fill: UIColor.attendAbsent, ink: UIColor.white),
    null when !book.canMarkFor(id, d) => (text: '', fill: UIColor.surfaceSoft, ink: UIColor.textFaint),
    null => (text: '', fill: UIColor.white, ink: UIColor.text),
  };
}

/// The attendance legend: the same fills and letters as the sheet.
const List<Widget> kAttendanceLegend = [
  LegendItem(mark: 'v', background: UIColor.attendPresent, color: UIColor.white, label: 'Có mặt'),
  LegendItem(mark: 'x', background: UIColor.attendExcused, color: UIColor.white, label: 'Vắng có phép'),
  LegendItem(mark: 'o', background: UIColor.attendAbsent, color: UIColor.white, label: 'Vắng không phép'),
  LegendItem(mark: '', background: UIColor.attendOff, label: 'Câu lạc bộ nghỉ'),
];

/// Width of one day of the attendance sheet.
const double _cellW = 38;

/// Attendance two ways. "Theo buổi" (first on phones): one session, a line with three buttons per
/// student. "Cả tháng": students × training days, where a tap on a cell cycles blank → v → x and a tap
/// on a day marks the whole class present or the day as a club off day.
class AttendanceSheet extends StatefulWidget {
  final ClubBook book;
  final ValueChanged<ClubBook> onChanged;

  const AttendanceSheet({super.key, required this.book, required this.onChanged});

  @override
  State<AttendanceSheet> createState() => _AttendanceSheetState();
}

class _AttendanceSheetState extends State<AttendanceSheet> {
  late DateTime _month = widget.book.currentMonth;
  final _extra = <DateTime>{};

  /// "Theo buổi" or "Cả tháng"; null: what suits the screen.
  bool? _bySession;

  /// The session shown by "Theo buổi"; null: today's, else the latest.
  DateTime? _day;

  /// Sessions without a mark yet where a student was called absent: the others show as absent too.
  final _begun = <DateTime>{};
  bool _help = false;

  /// Students ticked for the export; none ticked exports everyone.
  final _picked = <String>{};
  final _scroll = ScrollController();

  ClubBook get _book => widget.book;

  @override
  void initState() {
    super.initState();
    _showDay();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// After the next frame, scrolls the sheet so that today (this month) or the first day shows.
  void _showDay() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final max = _scroll.position.maxScrollExtent;
        if (_month != _book.currentMonth) {
          _scroll.jumpTo(0);
        } else {
          final i = _book.sheetDays(_month, extra: _extra).indexWhere((d) => !d.isBefore(_book.today));
          _scroll.jumpTo(i < 0 ? max : math.min(math.max(0, i - 3) * _cellW, max));
        }
      });

  void _step(int months) {
    setState(() => _month = addMonths(_month, months));
    _showDay();
  }

  /// Training days of [month] up to today.
  List<DateTime> _sessions(DateTime month) => [for (final d in _book.sheetDays(month, extra: _extra)) if (!d.isAfter(_book.today)) d];

  DateTime? _sessionBefore(DateTime d) {
    for (var m = monthOf(d), i = 0; i < 12; i++, m = addMonths(m, -1)) {
      final days = _sessions(m).where((x) => x.isBefore(d));
      if (days.isNotEmpty) return days.last;
    }
    return null;
  }

  DateTime? _sessionAfter(DateTime d) {
    for (var m = monthOf(d); !m.isAfter(_book.currentMonth); m = addMonths(m, 1)) {
      final days = _sessions(m).where((x) => x.isAfter(d));
      if (days.isNotEmpty) return days.first;
    }
    return null;
  }

  void _openDay(DateTime d) => setState(() {
        _day = d;
        _month = monthOf(d);
      });

  Future<void> _tap(Athlete a, DateTime d) => _mark(a, d, AttendanceMark.next(_book.markOf(a.id!, d)));

  Future<void> _mark(Athlete a, DateTime d, AttendanceMark? next) async {
    final id = a.id!;
    final old = _book.markOf(id, d);
    if (next == null) setState(() => _begun.add(d));
    if (next == old) return;
    final state = AppScope.read(context);
    widget.onChanged(_book.withMark(id, d, next));
    final ok = await runWithFeedback(context, () => state.setAttendance(_book.clubId, [id], d, next));
    if (!ok && mounted) widget.onChanged(widget.book.withMark(id, d, old));
  }

  Future<void> _allPresent(DateTime d, List<Athlete> students) async {
    final ids = [for (final a in students) if (_book.canMarkFor(a.id!, d) && _book.markOf(a.id!, d) == null) a.id!];
    if (ids.isEmpty) return;
    final state = AppScope.read(context);
    widget.onChanged(_book.withMarks(ids, d, AttendanceMark.present));
    final ok = await runWithFeedback(
      context,
      () => state.setAttendance(_book.clubId, ids, d, AttendanceMark.present),
      success: 'Đã điểm danh có mặt ${ids.length} võ sinh ngày ${formatDate(d)}.',
    );
    if (!ok && mounted) widget.onChanged(widget.book.withMarks(ids, d, null));
  }

  Future<void> _toggleOff(DateTime d) async {
    final off = !_book.isOff(d);
    final state = AppScope.read(context);
    widget.onChanged(_book.withOffDay(d, off));
    final ok = await runWithFeedback(
      context,
      () => state.setOffDay(_book.clubId, d, off),
      success: off ? 'Ngày ${formatDate(d)}: câu lạc bộ nghỉ, không tính buổi tập.' : 'Ngày ${formatDate(d)} được tính lại là buổi tập.',
    );
    if (!ok && mounted) widget.onChanged(widget.book.withOffDay(d, !off));
  }

  Future<void> _addDay() async {
    final session = _bySession ?? isPhone(context);
    final first = session ? addMonths(_book.currentMonth, -11) : _month;
    final monthEnd = DateTime(_month.year, _month.month + 1, 0);
    final last = session || monthEnd.isAfter(_book.today) ? _book.today : monthEnd;
    if (last.isBefore(first)) return;
    final d = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: last,
      helpText: 'Thêm buổi tập ngoài lịch',
      cancelText: 'Hủy',
      confirmText: 'Thêm',
    );
    if (d == null || !mounted) return;
    _extra.add(dayOf(d));
    _openDay(dayOf(d));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final students = state.studentsOf(_book.clubId);
    final days = _book.sheetDays(_month, extra: _extra);
    final counted = [for (final d in _sessions(_month)) if (!_book.isOff(d)) d];
    final offCount = days.where(_book.isOff).length;
    final canNext = _month.isBefore(_book.currentMonth);
    // the schedule is set right here by those who edit the club's contact details
    final contact = state.canEditContact(_book.clubId) ? state.contactFor(_book.clubId) : null;
    final noSchedule = contact == null
        ? 'Đặt lịch tập ở trang Liên hệ để các buổi tập hiện sẵn.'
        : 'Bấm “Đặt lịch tập” để các buổi tập hiện sẵn.';
    final session = _bySession ?? isPhone(context);
    final modes = _TabSwitch<bool>(
      key: const ValueKey('attendance-mode'),
      tabs: const [(true, Icons.checklist_rounded, 'Theo buổi'), (false, Icons.calendar_month_outlined, 'Cả tháng')],
      selected: session,
      onChanged: (v) {
        setState(() => _bySession = v);
        if (!v) _showDay();
      },
    );
    final scheduleButton = contact == null
        ? null
        : AppOutlineButton(
            key: const ValueKey('attendance-schedule'),
            label: _book.slots.isEmpty ? 'Đặt lịch tập' : 'Sửa lịch tập',
            icon: Icons.event_repeat_rounded,
            compact: true,
            onPressed: () => showClubScheduleDialog(context, contact),
          );
    final addButton = AppOutlineButton(
      key: const ValueKey('attendance-add'),
      label: 'Thêm buổi tập',
      icon: Icons.add_rounded,
      compact: true,
      onPressed: _addDay,
    );
    if (session) return _session(context, students, modes, [if (_book.slots.isEmpty) ?scheduleButton, addButton], noSchedule);

    return AppPanel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  modes,
                  MonthStepper(
                    label: 'Tháng ${monthLabel(_month)}',
                    onPrevious: () => _step(-1),
                    onNext: canNext ? () => _step(1) : null,
                  ),
                ]),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ?scheduleButton,
                  addButton,
                  ExportButtons(
                    table: () => attendanceExport(state, _book, _month, only: _picked.isEmpty ? null : _picked),
                    fileName: exportFileName(['diem danh', state.clubName(_book.clubId), 'thang ${_month.month} ${_month.year}']),
                  ),
                ]),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ...kAttendanceLegend,
              InkWell(
                key: const ValueKey('attendance-help'),
                onTap: () => setState(() => _help = !_help),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(_help ? 'Ẩn cách dùng' : 'Cách dùng', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
                ),
              ),
            ]),
            if (_help) Text(
              'Chạm vào ô để đổi lần lượt: có mặt (v), vắng có phép (x), vắng không phép (o). '
              'Chạm vào ngày để điểm danh cả lớp có mặt hoặc đánh dấu câu lạc bộ nghỉ. '
              'Bấm vào tên võ sinh để xem hoặc xuất ảnh điểm danh của võ sinh đó; tick ô trước tên để chỉ xuất file những võ sinh đã chọn. '
              'Các buổi trước lần điểm danh đầu tiên của võ sinh không được tính.',
              style: AppTextStyle.small,
            ),
            if (_book.slots.isEmpty) ...[
              const SizedBox(height: 12),
              AppNotice('Câu lạc bộ chưa có lịch tập. $noSchedule Trong lúc chờ, dùng “Thêm buổi tập”.', error: true),
            ],
          ]),
        ),
        if (_picked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(
                'Đã chọn ${_picked.length}/${students.length} võ sinh: tệp tải về chỉ gồm những võ sinh này.',
                key: const ValueKey('attendance-picked'),
                style: AppTextStyle.small.copyWith(color: UIColor.redText, fontWeight: FontWeight.w700),
              ),
              AppOutlineButton(label: 'Bỏ chọn', compact: true, onPressed: () => setState(_picked.clear)),
            ]),
          ),
        const Divider(height: 1, color: UIColor.line),
        if (students.isEmpty)
          const AppEmptyState(
            icon: Icons.groups_outlined,
            title: 'Chưa có võ sinh',
            message: 'Thêm hồ sơ với chức vụ “Võ sinh” ở trang Hồ sơ thành viên để điểm danh.',
          )
        else if (days.isEmpty)
          AppEmptyState(
            icon: Icons.event_busy_outlined,
            title: 'Chưa có buổi tập trong tháng ${monthLabel(_month)}',
            message: '$noSchedule Hoặc dùng “Thêm buổi tập”.',
          )
        else
          _grid(context, students, days),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: Text(
            [
              '${students.length} võ sinh',
              '${counted.length} buổi tập tính đến hôm nay',
              if (offCount > 0) '$offCount ngày câu lạc bộ nghỉ',
            ].join(' · '),
            style: AppTextStyle.small,
          ),
        ),
      ]),
    );
  }

  /// "Theo buổi": the whole class present with one button, then a tap on who is absent.
  Widget _session(BuildContext context, List<Athlete> students, Widget modes, List<Widget> buttons, String noSchedule) {
    final today = _book.today;
    final latest = _sessions(monthOf(today)).contains(today) ? today : _sessionBefore(today);
    final d = _day ?? latest;
    final before = d == null ? null : _sessionBefore(d), after = d == null ? null : _sessionAfter(d);
    final off = d != null && _book.isOff(d);
    final inClass = d == null ? const <Athlete>[] : [for (final a in students) if (off || _book.canMarkFor(a.id!, d)) a];
    AttendanceMark? markOf(Athlete a) => _book.markOf(a.id!, d!);
    final begun = d != null && (_begun.contains(d) || inClass.any((a) => markOf(a) != null));
    bool absent(Athlete a) => begun && markOf(a) == null && _book.counts(a.id!, d);
    int count(bool Function(Athlete) test) => inClass.where(test).length;

    return AppPanel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              modes,
              if (d != null)
                MonthStepper(
                  key: const ValueKey('attendance-session'),
                  label: dayTitle(d),
                  onPrevious: before == null ? null : () => _openDay(before),
                  onNext: after == null ? null : () => _openDay(after),
                ),
              if (d == null || !isPhone(context)) ...buttons,
            ]),
            if (_book.slots.isEmpty) ...[
              const SizedBox(height: 12),
              AppNotice('Câu lạc bộ chưa có lịch tập. $noSchedule Trong lúc chờ, dùng “Thêm buổi tập”.', error: true),
            ],
            if (d != null) ...[
              const SizedBox(height: 10),
              Text(
                off
                    ? 'Câu lạc bộ nghỉ ngày này, không tính buổi tập.'
                    : [
                        if (d == today) 'Buổi hôm nay' else if (d == latest) 'Hôm nay không có lịch tập, đây là buổi gần nhất',
                        if (begun)
                          'Có mặt ${count((a) => markOf(a) == AttendanceMark.present)} · Có phép ${count((a) => markOf(a) == AttendanceMark.excused)} · Không phép ${count(absent)}'
                        else
                          'Chưa điểm danh',
                      ].join('. '),
                key: const ValueKey('attendance-count'),
                style: AppTextStyle.body,
              ),
              if (!off && inClass.isNotEmpty) ...[
                const SizedBox(height: 10),
                AppButton(
                  key: const ValueKey('attendance-all'),
                  label: 'Cả lớp có mặt',
                  icon: Icons.done_all_rounded,
                  expand: true,
                  onPressed: inClass.every((a) => markOf(a) != null) ? null : () => _allPresent(d, inClass),
                ),
              ],
            ],
          ]),
        ),
        const Divider(height: 1, color: UIColor.line),
        if (students.isEmpty)
          const AppEmptyState(
            icon: Icons.groups_outlined,
            title: 'Chưa có võ sinh',
            message: 'Thêm hồ sơ với chức vụ “Võ sinh” ở trang Hồ sơ thành viên để điểm danh.',
          )
        else if (d == null)
          AppEmptyState(icon: Icons.event_busy_outlined, title: 'Chưa có buổi tập', message: '$noSchedule Hoặc dùng “Thêm buổi tập”.')
        else ...[
          if (!off)
            for (final a in inClass)
              _SessionRow(
                key: ValueKey('session:${a.id}'),
                athlete: a,
                mark: markOf(a),
                absent: absent(a),
                onName: () => showStudentAttendance(context, _book, a, monthOf(d)),
                onMark: (m) => _mark(a, d, m),
              ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              AppOutlineButton(
                key: const ValueKey('attendance-off'),
                label: off ? 'Bỏ đánh dấu nghỉ' : 'Câu lạc bộ nghỉ ngày này',
                icon: off ? Icons.undo_rounded : Icons.event_busy_outlined,
                compact: true,
                onPressed: () => _toggleOff(d),
              ),
              if (isPhone(context)) ...buttons,
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _grid(BuildContext context, List<Athlete> students, List<DateTime> days) {
    final phone = isPhone(context);
    final nameW = phone ? 168.0 : 230.0;
    const rowH = 44.0, headH = 50.0, cellW = _cellW, sumW = 64.0;
    const line = BorderSide(color: UIColor.lineSoft);
    final today = _book.today;

    Widget dayHead(DateTime d) {
      final off = _book.isOff(d);
      final head = Container(
        width: cellW,
        height: headH,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: off ? UIColor.iconBg : (d == today ? UIColor.redSoft : UIColor.surfaceSoft),
          border: const Border(left: line, bottom: BorderSide(color: UIColor.line)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(weekdayShort(d.weekday), style: AppTextStyle.small.copyWith(height: 1.2)),
          Text(d.day.toString().padLeft(2, '0'), style: AppTextStyle.bodyStrong.copyWith(color: off ? UIColor.textFaint : null, height: 1.3)),
        ]),
      );
      if (d.isAfter(today)) return Tooltip(message: dayTitle(d), child: head);
      return PopupMenuButton<String>(
        key: ValueKey('attendance-day:${toSqlDate(d)}'),
        tooltip: '${dayTitle(d)}${off ? ' · câu lạc bộ nghỉ' : ''}',
        color: UIColor.white,
        surfaceTintColor: UIColor.transparent,
        position: PopupMenuPosition.under,
        onSelected: (v) => v == 'all' ? _allPresent(d, students) : _toggleOff(d),
        itemBuilder: (_) => [
          if (!off) const PopupMenuItem(value: 'all', child: Text('Cả lớp có mặt')),
          PopupMenuItem(value: 'off', child: Text(off ? 'Bỏ đánh dấu nghỉ' : 'Câu lạc bộ nghỉ ngày này')),
        ],
        child: head,
      );
    }

    Widget cell(Athlete a, DateTime d) {
      final id = a.id!;
      final open = _book.canMarkFor(id, d);
      final look = attendanceLook(_book, id, d);
      final box = Container(
        width: cellW,
        height: rowH,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: look.fill, border: const Border(left: BorderSide(color: UIColor.white), bottom: BorderSide(color: UIColor.white))),
        child: Text(look.text, style: AppTextStyle.bodyStrong.copyWith(color: look.ink, fontSize: 16, height: 1)),
      );
      if (!open) return box;
      return Tooltip(
        message: '${a.fullName} · ${dayTitle(d)}',
        waitDuration: const Duration(milliseconds: 600),
        child: InkWell(key: ValueKey('attendance:$id:${toSqlDate(d)}'), onTap: () => _tap(a, d), child: box),
      );
    }

    Widget sumHead(String text) => Container(
          width: sumW,
          height: headH,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: const BoxDecoration(color: UIColor.surfaceSoft, border: Border(left: line, bottom: BorderSide(color: UIColor.line))),
          child: Text(text, style: AppTextStyle.small.copyWith(fontWeight: FontWeight.w700, height: 1.2), textAlign: TextAlign.center),
        );

    Widget sumCell(int n, {Color? color}) => Container(
          width: sumW,
          height: rowH,
          alignment: Alignment.center,
          decoration: const BoxDecoration(border: Border(left: line, bottom: line)),
          child: Text('$n', style: AppTextStyle.bodyStrong.copyWith(color: n == 0 ? UIColor.textFaint : color)),
        );

    Widget tick(bool? value, ValueChanged<bool?> onChanged, {Key? key, String? tooltip}) => Tooltip(
          message: tooltip ?? '',
          child: Checkbox(
            key: key,
            value: value,
            tristate: value == null,
            onChanged: onChanged,
            activeColor: UIColor.red,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        );
    final ids = [for (final a in students) a.id!];
    final allPicked = ids.isNotEmpty && ids.every(_picked.contains);
    final names = Column(children: [
      Container(
        height: headH,
        padding: const EdgeInsets.only(left: 4, right: 12),
        alignment: Alignment.centerLeft,
        decoration: const BoxDecoration(color: UIColor.surfaceSoft, border: Border(bottom: BorderSide(color: UIColor.line))),
        child: Row(children: [
          tick(
            allPicked ? true : (_picked.isEmpty ? false : null),
            (_) => setState(() => allPicked ? _picked.clear() : _picked.addAll(ids)),
            key: const ValueKey('attendance-pick-all'),
            tooltip: allPicked ? 'Bỏ chọn tất cả' : 'Chọn tất cả để xuất file',
          ),
          Expanded(child: Text('VÕ SINH (${students.length})', style: AppTextStyle.th, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
      for (final a in students)
        Container(
          height: rowH,
          padding: const EdgeInsets.only(left: 4, right: 8),
          alignment: Alignment.centerLeft,
          decoration: const BoxDecoration(border: Border(bottom: line)),
          child: Row(children: [
            tick(
              _picked.contains(a.id),
              (v) => setState(() => v == true ? _picked.add(a.id!) : _picked.remove(a.id)),
              key: ValueKey('attendance-pick:${a.id}'),
            ),
            Expanded(
              child: InkWell(
                key: ValueKey('attendance-name:${a.id}'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => showStudentAttendance(context, _book, a, _month),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    a.fullName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.bodyStrong.copyWith(height: 1.3, decoration: TextDecoration.underline, decorationColor: UIColor.line),
                  ),
                ),
              ),
            ),
          ]),
        ),
    ]);

    final sheet = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (final d in days) dayHead(d),
        sumHead('Có mặt'),
        sumHead('Có phép'),
        sumHead('Không phép'),
      ]),
      for (final a in students)
        Builder(builder: (context) {
          final sum = _book.summary(a.id!, _month);
          return Row(children: [
            for (final d in days) cell(a, d),
            sumCell(sum.present, color: UIColor.success),
            sumCell(sum.excused, color: UIColor.warning),
            sumCell(sum.unexcused, color: UIColor.red),
          ]);
        }),
    ]);

    return LayoutBuilder(builder: (context, c) {
      final width = days.length * cellW + 3 * sumW;
      final nameWidth = math.max(nameW, c.maxWidth - width);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: math.min(nameWidth, phone ? nameW : 320), child: names),
        Expanded(
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 10),
              child: sheet,
            ),
          ),
        ),
      ]);
    });
  }
}

/// One student on "Theo buổi": the whole name, and the three marks.
class _SessionRow extends StatelessWidget {
  final Athlete athlete;
  final AttendanceMark? mark;

  /// Without a mark once the session began: absent without leave.
  final bool absent;
  final VoidCallback onName;
  final ValueChanged<AttendanceMark?> onMark;

  const _SessionRow({super.key, required this.athlete, required this.mark, required this.absent, required this.onName, required this.onMark});

  @override
  Widget build(BuildContext context) {
    Widget button(String name, String label, bool on, Color fill, AttendanceMark? value) => Padding(
          padding: const EdgeInsets.only(left: 5),
          child: Semantics(
            selected: on,
            button: true,
            child: Material(
              color: on ? fill : UIColor.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: on ? fill : UIColor.inputLine)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('session:${athlete.id}:$name'),
                onTap: () => onMark(value),
                child: SizedBox(
                  width: 50,
                  height: 44,
                  child: Center(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppTextStyle.small.copyWith(color: on ? UIColor.white : UIColor.textBody, fontWeight: FontWeight.w600, height: 1.25),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.lineSoft))),
      child: Row(children: [
        Expanded(
          child: InkWell(
            key: ValueKey('attendance-name:${athlete.id}'),
            onTap: onName,
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(athlete.fullName, style: AppTextStyle.bodyStrong)),
          ),
        ),
        button('present', 'Có\nmặt', mark == AttendanceMark.present, UIColor.attendPresent, AttendanceMark.present),
        button('excused', 'Có\nphép', mark == AttendanceMark.excused, UIColor.attendExcused, AttendanceMark.excused),
        button('absent', 'Không\nphép', absent, UIColor.attendAbsent, null),
      ]),
    );
  }
}

/// One student's attendance for a month, opened from their name on the sheet: the training days
/// with the same letters and fills, the month's counts, and "Xuất ảnh" for a PNG to send.
Future<void> showStudentAttendance(BuildContext context, ClubBook book, Athlete a, DateTime month) =>
    showDialog(context: context, builder: (_) => _StudentAttendanceDialog(book: book, athlete: a, month: month));

class _StudentAttendanceDialog extends StatefulWidget {
  final ClubBook book;
  final Athlete athlete;
  final DateTime month;

  const _StudentAttendanceDialog({required this.book, required this.athlete, required this.month});

  @override
  State<_StudentAttendanceDialog> createState() => _StudentAttendanceDialogState();
}

class _StudentAttendanceDialogState extends State<_StudentAttendanceDialog> {
  late DateTime _month = widget.month;
  final _shot = GlobalKey();
  bool _saving = false;

  ClubBook get _book => widget.book;

  /// Renders the card (everything but the month switch and the buttons) to a PNG and downloads it.
  Future<void> _saveImage() async {
    final boundary = _shot.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw const AppException('Không tạo được ảnh.');
      final name = exportFileName(['diem danh', widget.athlete.fullName, 'thang ${_month.month} ${_month.year}']);
      downloadBytes(data.buffer.asUint8List(), '$name.png', 'image/png');
      messenger.showSnackBar(SnackBar(content: Text('Đã tải ảnh $name.png')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = widget.athlete;
    final id = a.id!;
    final days = _book.sheetDays(_month);
    final sum = _book.summary(id, _month);
    final canNext = _month.isBefore(_book.currentMonth);

    Widget day(DateTime d) {
      final look = attendanceLook(_book, id, d);
      return SizedBox(
        width: 46,
        child: Column(children: [
          Text(weekdayShort(d.weekday), style: AppTextStyle.small.copyWith(height: 1.2)),
          Text(d.day.toString().padLeft(2, '0'), style: AppTextStyle.label.copyWith(height: 1.3)),
          const SizedBox(height: 3),
          Container(
            key: ValueKey('student-day:${toSqlDate(d)}'),
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: look.fill, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(6)),
            child: Text(look.text, style: AppTextStyle.bodyStrong.copyWith(color: look.ink, fontSize: 16, height: 1)),
          ),
        ]),
      );
    }

    Widget count(String label, int n, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: UIColor.white, border: Border.all(color: color), borderRadius: BorderRadius.circular(8)),
          child: Text('$label: $n', style: AppTextStyle.label.copyWith(color: color)),
        );

    final card = RepaintBoundary(
      key: _shot,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: UIColor.white, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${state.clubName(_book.clubId)} · Điểm danh tháng ${monthLabel(_month)}', style: AppTextStyle.small),
          const SizedBox(height: 4),
          Text(a.fullName, style: AppTextStyle.h2),
          Text(['Năm sinh ${a.birthYear}', ?a.beltRank].join(' · '), style: AppTextStyle.muted),
          const SizedBox(height: 14),
          if (days.isEmpty)
            Text('Tháng này chưa có buổi tập.', style: AppTextStyle.muted)
          else
            Wrap(spacing: 6, runSpacing: 10, children: [for (final d in days) day(d)]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            count('Số buổi', sum.sessions, UIColor.ink),
            count('Có mặt', sum.present, UIColor.attendPresent),
            count('Vắng có phép', sum.excused, UIColor.attendExcused),
            count('Vắng không phép', sum.unexcused, UIColor.attendAbsent),
          ]),
          const SizedBox(height: 12),
          const Wrap(spacing: 14, runSpacing: 6, children: kAttendanceLegend),
          const SizedBox(height: 8),
          Text('Cập nhật ngày ${formatDate(_book.today)}', style: AppTextStyle.small),
        ]),
      ),
    );

    return AppDialog(
      title: 'Điểm danh võ sinh',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: MonthStepper(
            label: 'Tháng ${monthLabel(_month)}',
            onPrevious: () => setState(() => _month = addMonths(_month, -1)),
            onNext: canNext ? () => setState(() => _month = addMonths(_month, 1)) : null,
          ),
        ),
        const SizedBox(height: 12),
        card,
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('student-attendance-image'),
          label: 'Xuất ảnh',
          icon: Icons.image_outlined,
          loading: _saving,
          onPressed: _saveImage,
        ),
      ],
    );
  }
}
