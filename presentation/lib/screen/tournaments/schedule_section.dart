import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/schedule_dialog.dart';
import 'package:presentation/screen/admin/set_draws_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Lịch thi đấu" on the tournaments page: the tournament picked there, else the next one not over
/// yet, once its schedule is published; its staff see it before, with the live times and "Sửa lịch".
class ScheduleSection extends StatefulWidget {
  final Tournament? preferred;

  const ScheduleSection({super.key, this.preferred});

  @override
  State<ScheduleSection> createState() => _ScheduleSectionState();
}

class _ScheduleSectionState extends State<ScheduleSection> {
  final _asked = <String>{};

  Tournament? _pick(AppState state) {
    if (widget.preferred != null) return widget.preferred;
    final today = DateUtils.dateOnly(DateTime.now());
    final coming = [for (final t in state.tournaments) if (!t.startDate.add(Duration(days: t.days)).isBefore(today)) t]
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return coming.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = _pick(state);
    if (t?.id == null) return const SizedBox.shrink();
    if (!state.scheduleLoaded(t!.id) && _asked.add(t.id!)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.loadSchedule(t.id!).catchError((_) => null);
      });
    }
    final schedule = state.scheduleOf(t.id);
    final manage = state.canManageTournament(t.id);
    if (schedule == null) return const SizedBox.shrink();
    // the staff see the times as the entries stand now; everyone else what was saved
    final live = state.canViewTournament(t.id);
    final timeline = live ? scheduleTimeline(t, state.scheduleEntriesOf(t), schedule, clashes: state.scheduleClashesOf(t)) : schedule.savedTimeline;
    if (timeline.every((m) => m.isEmpty)) return const SizedBox.shrink();
    final phone = isPhone(context);
    return Padding(
      key: const ValueKey('schedule-section'),
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Lịch thi đấu',
          note: '${t.name} · ${timeline.where((m) => m.isNotEmpty).length} thảm · giờ dự kiến, có thể sớm hoặc muộn hơn',
        ),
        const SizedBox(height: 14),
        AppPanel(
          padding: EdgeInsets.all(phone ? 14 : 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!schedule.published) ...[
              Container(
                key: const ValueKey('schedule-unpublished'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
                child: Text('Chưa công bố: chỉ ban tổ chức giải thấy lịch này.', style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
              ),
              const SizedBox(height: 14),
            ],
            ScheduleAwardsBox(tournament: t, timeline: timeline, settings: schedule.settings),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final shown = [for (final (i, m) in timeline.indexed) if (m.isNotEmpty) (i + 1, m)];
              final columns = phone ? 1 : (box.maxWidth / 320).floor().clamp(1, shown.length);
              final width = (box.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final (mat, items) in shown) SizedBox(width: width, child: _MatList(tournament: t, mat: mat, items: items)),
              ]);
            }),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ExportButtons(table: () => scheduleExport(state, t, timeline, schedule.settings), fileName: exportFileName(['lich thi dau', t.name])),
              if (manage)
                AppOutlineButton(
                  key: const ValueKey('schedule-edit'),
                  label: 'Sửa lịch',
                  icon: Icons.edit_calendar_outlined,
                  compact: true,
                  onPressed: () => showScheduleDialog(context, t),
                ),
              if (manage)
                AppOutlineButton(
                  key: const ValueKey('schedule-section-set-draws'),
                  label: 'Sơ đồ SET theo thảm',
                  icon: Icons.account_tree_outlined,
                  compact: true,
                  onPressed: () => showSetDrawsDialog(context, t, timeline),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// One mat's categories, read only.
class _MatList extends StatelessWidget {
  final Tournament tournament;
  final int mat;
  final List<ScheduledCategory> items;

  const _MatList({required this.tournament, required this.mat, required this.items});

  @override
  Widget build(BuildContext context) {
    final days = tournament.days > 1;
    final held = [for (final c in items) if (!c.empty) c];
    return Container(
        key: ValueKey('schedule-mat:$mat'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('THẢM $mat', style: AppTextStyle.h3),
          const SizedBox(height: 8),
          for (final (i, c) in held.indexed) ...[
            if (days && (i == 0 || scheduleDay(held[i - 1].start) != scheduleDay(c.start)))
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 6),
                child: Text('NGÀY ${scheduleDay(c.start)}', style: AppTextStyle.label.copyWith(color: UIColor.textMuted)),
              ),
              Padding(
                key: ValueKey('schedule-row:${c.category}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 52, child: Text(clockOf(c.start), style: AppTextStyle.bodyStrong.copyWith(color: UIColor.red))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tournament.categoryLabel(c.category), style: AppTextStyle.body),
                      Text('đến khoảng ${clockOf(c.end)}', style: AppTextStyle.small),
                    ]),
                  ),
                ]),
              ),
          ],
        ]),
      );
  }
}
