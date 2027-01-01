import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/mat_accounts_dialog.dart';
import 'package:presentation/screen/admin/set_draws_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/time_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Lịch thi đấu" for those who run [t] (masters, its thư ký giải, edit grantees): the number of mats,
/// the start, the lunch break and the minutes per bout; "Tự xếp lịch" spreads the categories over the
/// mats; each category moves up, down or to another mat; "Lưu", "Công bố lịch" / "Ẩn lịch" and the
/// exports, one sheet per mat. Times follow the entries as they are now.
Future<void> showScheduleDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => ScheduleDialog(tournament: t));

class ScheduleDialog extends StatefulWidget {
  final Tournament tournament;

  const ScheduleDialog({super.key, required this.tournament});

  @override
  State<ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<ScheduleDialog> {
  TournamentSchedule? _draft;
  var _dirty = false;
  var _busy = false;
  var _showTimes = false;
  final _start = TextEditingController();
  final _breakFrom = TextEditingController();
  final _breakTo = TextEditingController();
  final _dayEnd = TextEditingController();
  final _awardMorning = TextEditingController();
  final _awardAfternoon = TextEditingController();
  final _awardMinutes = TextEditingController();
  final _awardEnd = TextEditingController();
  final Map<String, TextEditingController> _minutes = {};

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [_start, _breakFrom, _breakTo, _dayEnd, _awardMorning, _awardAfternoon, _awardMinutes, _awardEnd, ..._minutes.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    TournamentSchedule? saved;
    try {
      saved = await state.loadSchedule(t.id!);
    } catch (_) {}
    if (!mounted) return;
    final settings = saved?.settings ?? const ScheduleSettings();
    final draft = saved ??
        TournamentSchedule(tournamentId: t.id!, settings: settings, slots: autoSchedule(t, state.scheduleEntriesOf(t), settings, clashes: state.scheduleClashesOf(t)));
    _start.text = draft.settings.start;
    _breakFrom.text = draft.settings.breakFrom ?? '';
    _breakTo.text = draft.settings.breakTo ?? '';
    _dayEnd.text = draft.settings.dayEnd ?? '';
    _awardMorning.text = draft.settings.awardMorning ?? '';
    _awardAfternoon.text = draft.settings.awardAfternoon ?? '';
    _awardMinutes.text = _num(draft.settings.awardMinutes);
    _awardEnd.text = _num(draft.settings.awardEndMinutes);
    for (final (key, v) in _minuteFields(draft.settings)) {
      _minutes[key] = TextEditingController(text: _num(v));
    }
    setState(() {
      _draft = draft;
      _dirty = saved == null;
    });
  }

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v'.replaceAll('.', ',');

  static List<(String, double)> _minuteFields(ScheduleSettings s) => [
        ('kata', s.kataMinutes),
        ('u14', s.kumiteUnder14),
        ('u18', s.kumiteUnder18),
        ('senior', s.kumiteSenior),
        ('change', s.changeMinutes),
        ('gap', s.categoryGapMinutes),
      ];

  static const _minuteLabels = {
    'kata': 'Kata: phút mỗi lượt',
    'u14': 'Kumite dưới 14 tuổi',
    'u18': 'Kumite 14–17 tuổi',
    'senior': 'Kumite từ 18 tuổi',
    'change': 'Giữa hai trận',
    'gap': 'Giữa hai nội dung',
  };

  void _edit(TournamentSchedule Function(TournamentSchedule d) change) => setState(() {
        _draft = change(_draft!);
        _dirty = true;
      });

  /// The settings typed in the fields; a field typed wrong keeps its last value.
  void _readFields() {
    double? n(String key) => double.tryParse(_minutes[key]!.text.trim().replaceAll(',', '.'));
    final s = _draft!.settings;
    final start = scheduleTime(_start.text) ?? s.start;
    final from = _breakFrom.text.trim().isEmpty ? null : scheduleTime(_breakFrom.text) ?? s.breakFrom;
    final to = _breakTo.text.trim().isEmpty ? null : scheduleTime(_breakTo.text) ?? s.breakTo;
    double ok(double? v, double fallback) => v != null && v >= 0 && v <= 60 ? v : fallback;
    String? optional(TextEditingController c, String? old) => c.text.trim().isEmpty ? null : scheduleTime(c.text) ?? old;
    double? typed(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
    _edit((d) => d.copyWith(
          settings: ScheduleSettings(
            mats: s.mats,
            start: start,
            breakFrom: from == null || to == null ? null : from,
            breakTo: from == null || to == null ? null : to,
            dayEnd: optional(_dayEnd, s.dayEnd),
            awardMorning: optional(_awardMorning, s.awardMorning),
            awardAfternoon: optional(_awardAfternoon, s.awardAfternoon),
            awardMinutes: ok(typed(_awardMinutes), s.awardMinutes),
            awardEndMinutes: ok(typed(_awardEnd), s.awardEndMinutes),
            kataMinutes: ok(n('kata'), s.kataMinutes),
            kumiteUnder14: ok(n('u14'), s.kumiteUnder14),
            kumiteUnder18: ok(n('u18'), s.kumiteUnder18),
            kumiteSenior: ok(n('senior'), s.kumiteSenior),
            changeMinutes: ok(n('change'), s.changeMinutes),
            categoryGapMinutes: ok(n('gap'), s.categoryGapMinutes),
            repechage: s.repechage,
          ),
        ));
  }

  Future<void> _auto() async {
    if (_draft!.slots.isNotEmpty) {
      final ok = await confirmDialog(
        context,
        title: 'Xếp lại lịch?',
        message: 'Web xếp lại mọi nội dung: các thảm cùng đấu hết một lứa tuổi rồi sang lứa tuổi sau (Kata trước, Kumite sau), '
            'nội dung có chung VĐV không đấu cùng giờ. Các chỗ đã chỉnh tay sẽ mất.',
        confirmLabel: 'Xếp lại',
      );
      if (!ok || !mounted) return;
    }
    final state = AppScope.read(context);
    _edit((d) => d.copyWith(slots: autoSchedule(t, state.scheduleEntriesOf(t), d.settings, clashes: state.scheduleClashesOf(t))));
  }

  Future<void> _save({bool? publish}) async {
    final state = AppScope.read(context);
    setState(() => _busy = true);
    try {
      if (_dirty || publish == true) await state.saveSchedule(t, _draft!);
      if (publish != null) await state.setSchedulePublished(t, publish);
      if (!mounted) return;
      setState(() {
        _draft = state.scheduleOf(t.id) ?? _draft;
        _dirty = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(switch (publish) {
          true => 'Đã công bố lịch thi đấu: mọi người xem được ở trang Giải đấu.',
          false => 'Đã ẩn lịch thi đấu: chỉ ban tổ chức giải thấy.',
          null => 'Đã lưu lịch thi đấu.',
        }),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ các thay đổi?',
        message: 'Lịch thi đấu vừa sửa chưa được lưu sẽ mất.',
        confirmLabel: 'Bỏ thay đổi',
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final d = _draft;
    final phone = isPhone(context);
    if (d == null) {
      return const AppDialog(
        key: ValueKey('schedule-dialog'),
        title: 'Lịch thi đấu',
        maxWidth: 1100,
        body: SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
      );
    }
    final entries = state.scheduleEntriesOf(t);
    final clashes = state.scheduleClashesOf(t);
    final timeline = scheduleTimeline(t, entries, d, clashes: clashes);
    final missing = unscheduledCategories(t, entries, d);
    final s = d.settings;
    final saved = state.scheduleOf(t.id);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('schedule-dialog'),
        title: 'Lịch thi đấu',
        subtitle: '${t.name} · ${saved?.published ?? false ? 'đã công bố' : 'chưa công bố'}${_dirty ? ' · có thay đổi chưa lưu' : ''}',
        maxWidth: 1100,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            SizedBox(
              width: 130,
              child: AppDropdown<int>(
                key: const ValueKey('schedule-mats'),
                label: 'Số thảm',
                value: s.mats,
                items: [for (var m = 1; m <= kMaxMats; m++) (m, '$m thảm')],
                onChanged: (m) {
                  if (m == null) return;
                  // categories on mats that are gone move to the free ones
                  _edit((x) {
                    final settings = x.settings.copyWith(mats: m);
                    final kept = [for (final y in x.slots) if (y.mat <= m) y];
                    return x.copyWith(settings: settings, slots: kept.length == x.slots.length ? x.slots : autoSchedule(t, entries, settings, clashes: clashes));
                  });
                },
              ),
            ),
            SizedBox(width: 150, child: TimeField(key: const ValueKey('schedule-start'), label: 'Bắt đầu', controller: _start)),
            SizedBox(width: 150, child: TimeField(key: const ValueKey('schedule-break-from'), label: 'Nghỉ trưa từ', controller: _breakFrom)),
            SizedBox(width: 150, child: TimeField(key: const ValueKey('schedule-break-to'), label: 'đến', controller: _breakTo)),
            SizedBox(
              width: 170,
              child: TimeField(key: const ValueKey('schedule-day-end'), label: 'Kết thúc buổi chiều', controller: _dayEnd),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            SizedBox(
              width: 170,
              child: TimeField(key: const ValueKey('schedule-award-morning'), label: 'Trao HC buổi sáng lúc', controller: _awardMorning),
            ),
            SizedBox(
              width: 170,
              child: TimeField(key: const ValueKey('schedule-award-afternoon'), label: 'Trao HC buổi chiều lúc', controller: _awardAfternoon),
            ),
            SizedBox(
              width: 150,
              child: AppTextField(
                key: const ValueKey('schedule-award-minutes'),
                label: 'Mỗi lần trao (phút)',
                controller: _awardMinutes,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _readFields(),
              ),
            ),
            SizedBox(
              width: 170,
              child: AppTextField(
                key: const ValueKey('schedule-award-end'),
                label: 'Trao HC cuối ngày (phút)',
                controller: _awardEnd,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _readFields(),
              ),
            ),
            AppOutlineButton(
              key: const ValueKey('schedule-apply'),
              label: 'Tính lại giờ',
              icon: Icons.refresh_rounded,
              compact: true,
              onPressed: _readFields,
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilterChip(
              key: const ValueKey('schedule-repechage'),
              label: Text('Đấu vớt (repechage) WKF', style: AppTextStyle.label),
              selected: s.repechage,
              onSelected: (v) => _edit((x) => x.copyWith(settings: x.settings.copyWith(repechage: v))),
            ),
            TextButton.icon(
              key: const ValueKey('schedule-times'),
              onPressed: () => setState(() => _showTimes = !_showTimes),
              icon: Icon(_showTimes ? Icons.expand_less : Icons.timer_outlined, size: 18),
              label: Text('Thời gian mỗi trận', style: AppTextStyle.label),
            ),
            AppButton(
              key: const ValueKey('schedule-auto'),
              label: 'Tự xếp lịch',
              icon: Icons.auto_fix_high_outlined,
              onPressed: _busy ? null : _auto,
            ),
          ]),
          if (_showTimes) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final key in _minuteLabels.keys)
                SizedBox(
                  width: 160,
                  child: AppTextField(
                    key: ValueKey('schedule-minutes:$key'),
                    label: '${_minuteLabels[key]} (phút)',
                    controller: _minutes[key]!,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onSubmitted: (_) => _readFields(),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            Text(
              'Mặc định theo luật WKF: Kumite dưới 14 tuổi 1,5 phút, 14–17 tuổi 2 phút, từ 18 tuổi 3 phút; đồng đội nam 5 trận, '
              'nữ 3 trận mỗi lượt. Sửa xong bấm "Tính lại giờ".',
              style: AppTextStyle.small,
            ),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('schedule-unscheduled'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: UIColor.deadlineBg, borderRadius: BorderRadius.circular(9)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${missing.length} nội dung có đăng ký mới, chưa có trên thảm nào:',
                    style: AppTextStyle.bodyStrong.copyWith(color: UIColor.deadlineText)),
                const SizedBox(height: 6),
                for (final c in missing)
                  Row(children: [
                    Expanded(child: Text(t.categoryLabel(c), style: AppTextStyle.small)),
                    TextButton(
                      key: ValueKey('schedule-add:$c'),
                      onPressed: () {
                        // on the mat that ends first
                        var mat = 0;
                        for (var m = 1; m < timeline.length; m++) {
                          int end(List<ScheduledCategory> l) => l.isEmpty ? 0 : l.last.end;
                          if (end(timeline[m]) < end(timeline[mat])) mat = m;
                        }
                        _edit((x) => x.copyWith(slots: moveSlot(x.slots, c, mat + 1, 1 << 20)));
                      },
                      child: Text('Thêm vào thảm', style: AppTextStyle.label),
                    ),
                  ]),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          ScheduleAwardsBox(tournament: t, timeline: timeline, settings: s),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, box) {
            final columns = phone ? 1 : (box.maxWidth / 340).floor().clamp(1, s.mats);
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              for (final (i, mat) in timeline.indexed)
                SizedBox(
                  width: width,
                  child: _MatPanel(
                    tournament: t,
                    mat: i + 1,
                    mats: s.mats,
                    items: mat,
                    onMove: (category, toMat, order) => _edit((x) => x.copyWith(slots: moveSlot(x.slots, category, toMat, order))),
                  ),
                ),
            ]);
          }),
        ]),
        actions: [
          ExportButtons(table: () => scheduleExport(state, t, timeline, s), fileName: exportFileName(['lich thi dau', t.name])),
          AppOutlineButton(
            key: const ValueKey('schedule-set-draws'),
            label: 'Sơ đồ SET theo thảm',
            icon: Icons.account_tree_outlined,
            onPressed: _busy ? null : () => showSetDrawsDialog(context, t, timeline),
          ),
          AppOutlineButton(
            key: const ValueKey('schedule-mat-accounts'),
            label: 'Tài khoản thư ký sàn',
            icon: Icons.badge_outlined,
            onPressed: _busy ? null : () => showMatAccountsDialog(context, t, mats: s.mats),
          ),
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppOutlineButton(
            key: const ValueKey('schedule-publish'),
            label: saved?.published ?? false ? 'Ẩn lịch' : 'Lưu & công bố lịch',
            icon: saved?.published ?? false ? Icons.visibility_off_outlined : Icons.campaign_outlined,
            onPressed: _busy ? null : () => _save(publish: !(saved?.published ?? false)),
          ),
          AppButton(key: const ValueKey('schedule-save'), label: 'Lưu', loading: _busy, onPressed: _busy || !_dirty ? null : () => _save()),
        ],
      ),
    );
  }
}

/// One mat: its categories in order with their expected times, each with up, down and "Thảm …".
class _MatPanel extends StatelessWidget {
  final Tournament tournament;
  final int mat;
  final int mats;
  final List<ScheduledCategory> items;
  final void Function(String category, int mat, int order) onMove;

  const _MatPanel({required this.tournament, required this.mat, required this.mats, required this.items, required this.onMove});

  @override
  Widget build(BuildContext context) {
    final held = [for (final c in items) if (!c.empty) c];
    return Container(
      key: ValueKey('schedule-mat-panel:$mat'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('THẢM $mat', style: AppTextStyle.h3),
        Text(
          held.isEmpty
              ? 'Chưa có nội dung'
              : '${held.length} nội dung · xong khoảng ${tournament.days > 1 ? 'ngày ${scheduleDay(held.last.start)}, ' : ''}${clockOf(held.last.end)}',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 8),
        for (final (i, c) in items.indexed)
          Container(
            key: ValueKey('schedule-item:${c.category}'),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            decoration: BoxDecoration(color: UIColor.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: UIColor.lineSoft)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.empty ? '—' : scheduleSpan(c.start, c.end, days: tournament.days > 1),
                      style: AppTextStyle.label.copyWith(color: UIColor.red)),
                  Text(tournament.categoryLabel(c.category), style: AppTextStyle.bodyStrong),
                  if (c.empty) Text('Không đủ VĐV', style: AppTextStyle.small),
                ]),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  key: ValueKey('schedule-up:${c.category}'),
                  tooltip: 'Lên trên',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
                  onPressed: i == 0 ? null : () => onMove(c.category, mat, i - 1),
                ),
                IconButton(
                  key: ValueKey('schedule-down:${c.category}'),
                  tooltip: 'Xuống dưới',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                  onPressed: i == items.length - 1 ? null : () => onMove(c.category, mat, i + 1),
                ),
              ]),
              if (mats > 1)
                PopupMenuButton<int>(
                  key: ValueKey('schedule-move:${c.category}'),
                  tooltip: 'Chuyển sang thảm khác',
                  icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                  onSelected: (to) => onMove(c.category, to, 1 << 20),
                  itemBuilder: (_) => [
                    for (var m = 1; m <= mats; m++)
                      if (m != mat) PopupMenuItem(value: m, key: ValueKey('schedule-move-to:$m'), child: Text('Chuyển sang thảm $m', style: AppTextStyle.body)),
                  ],
                ),
            ]),
          ),
      ]),
    );
  }
}

/// The medal ceremonies of a schedule, day by day, and the categories that end after the day's end.
class ScheduleAwardsBox extends StatelessWidget {
  final Tournament tournament;
  final List<List<ScheduledCategory>> timeline;
  final ScheduleSettings settings;

  const ScheduleAwardsBox({super.key, required this.tournament, required this.timeline, required this.settings});

  @override
  Widget build(BuildContext context) {
    final awards = scheduleAwards(timeline, settings);
    final over = scheduleOverruns(timeline, settings);
    if (awards.isEmpty && over.isEmpty) return const SizedBox.shrink();
    final days = tournament.days > 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (awards.isNotEmpty)
        Container(
          key: const ValueKey('schedule-awards'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: UIColor.boardGoldSoft, borderRadius: BorderRadius.circular(9)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.emoji_events_outlined, size: 18, color: UIColor.medalGold),
              const SizedBox(width: 6),
              Text('Trao huy chương (mọi thảm tạm dừng)', style: AppTextStyle.bodyStrong),
            ]),
            const SizedBox(height: 6),
            for (final a in awards)
              Padding(
                key: ValueKey('schedule-award:${a.day}:${a.kind}'),
                padding: const EdgeInsets.only(top: 2),
                child: Text('${scheduleSpan(a.start, a.end, days: days)} · ${a.label}', style: AppTextStyle.body),
              ),
          ]),
        ),
      if (over.isNotEmpty) ...[
        if (awards.isNotEmpty) const SizedBox(height: 8),
        Container(
          key: const ValueKey('schedule-overrun'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
          child: Text(
            '${over.length} nội dung kết thúc sau ${settings.dayEnd}: thêm thảm, bớt thời gian mỗi trận, '
            'lùi giờ kết thúc buổi chiều${tournament.days == 1 ? ' hoặc thêm ngày thi đấu' : ''}.',
            style: AppTextStyle.muted.copyWith(color: UIColor.redText),
          ),
        ),
      ],
    ]);
  }
}
