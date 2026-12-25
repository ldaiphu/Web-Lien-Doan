import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

export 'package:presentation/state/admin_tabs.dart';

/// One kind of work waiting for the signed-in staff member, with the admin tab where it is done.
class AdminTodo {
  final String key;
  final IconData icon;
  final int count;

  /// What waits, after the count: "hồ sơ Trưởng CLB chờ xác thực".
  final String text;

  /// The exams or tournaments concerned, when it helps to name them.
  final String? detail;
  final String tab;

  const AdminTodo(this.key, this.icon, this.count, this.text, this.tab, {this.detail});
}

/// Whether the staff member has any kind of work the panel follows (else the panel stays away).
bool followsAdminTodos(AppState state) =>
    state.canBackup ||
    state.canReviewHeadClubs ||
    state.canManageExams ||
    state.canConfirmExamFees ||
    state.tournaments.any((t) => state.canConfirmFeesOf(t.id));

/// Work waiting for [state]'s staff member, only what their role may act on.
List<AdminTodo> adminTodos(AppState state, {DateTime? now}) {
  final today = now ?? state.clock();
  final todos = <AdminTodo>[];
  void add(String key, IconData icon, int count, String text, String tab, {Iterable<String> names = const []}) {
    if (count > 0) todos.add(AdminTodo(key, icon, count, text, tab, detail: names.isEmpty ? null : names.join(' · ')));
  }

  if (state.canReviewHeadClubs) {
    add(
      'head-profiles',
      Icons.badge_outlined,
      state.clubPeople.where((p) => p.isHead && p.profileState == ProfileState.pending).length,
      'hồ sơ Trưởng CLB chờ xác thực',
      kAdminTabHeads,
    );
    add('head-clubs', Icons.apartment_outlined, state.headClubRequests.where((h) => h.pending).length, 'câu lạc bộ chờ duyệt', kAdminTabHeads);
    add(
      'head-decisions',
      Icons.description_outlined,
      state.headClubRequests.where((h) => h.approved && h.decisionPath != null && !h.decisionConfirmed).length,
      'quyết định thành lập CLB chờ xác nhận',
      kAdminTabHeads,
    );
  }

  if (state.canManageExams) {
    final proposed = state.beltExams.where((e) => e.status == ExamStatus.proposed).toList();
    add('exam-proposed', Icons.event_available_outlined, proposed.length, 'kỳ thi thăng đai chờ xác nhận', kAdminTabExams,
        names: proposed.map((e) => e.name));
    // confirmed exams whose clubs sent the result file: marking and "Cập nhật vào hồ sơ" wait
    final graded = state.beltExams
        .where((e) =>
            e.status == ExamStatus.confirmed && state.documents.any((d) => d.kind == DocumentKind.examResult && d.examId == e.id))
        .toList();
    add('exam-results', Icons.fact_check_outlined, graded.length, 'kỳ thi đã gửi file kết quả, chờ chấm', kAdminTabExams,
        names: graded.map((e) => e.name));
  }

  if (state.canConfirmExamFees) {
    // clubs with candidates in a confirmed exam, held within the last 60 days or still to come
    final since = today.subtract(const Duration(days: 60));
    final exams = <String>{};
    var clubs = 0;
    for (final e in state.beltExams) {
      if (e.status != ExamStatus.confirmed && e.status != ExamStatus.completed) continue;
      if (e.examDate.isBefore(since)) continue;
      final unpaid = {for (final x in state.examEntries) if (x.examId == e.id) x.clubId}
          .where((c) => !state.feeConfirmed(FeeKind.exam, e.id, c) || state.feeDue(FeeKind.exam, e.id!, c, state.examFeeOf(e, c)) > 0)
          .length;
      if (unpaid == 0) continue;
      clubs += unpaid;
      exams.add(e.name);
    }
    add('exam-fees', Icons.payments_outlined, clubs, 'CLB chưa được xác nhận lệ phí thi thăng đai', kAdminTabExams, names: exams);
  }

  // tournament fees: masters, the office and each tournament's thư ký giải, until a week after it ends
  for (final t in state.tournaments) {
    if (!state.canConfirmFeesOf(t.id) || t.endDate.isBefore(today.subtract(const Duration(days: 7)))) continue;
    final unpaid = {for (final r in state.registrations) if (r.tournamentId == t.id) r.clubId}
        .where((c) => !state.feeConfirmed(FeeKind.tournament, t.id, c))
        .length;
    add('tournament-fees:${t.id}', Icons.payments_outlined, unpaid, 'đơn vị chưa được xác nhận lệ phí giải', kAdminTabTournaments,
        names: [t.name]);
  }
  if (state.canDecideTournamentRequests) {
    final waiting = state.tournamentRequests.where((r) => r.pending).toList();
    add('tournament-requests', Icons.flag_outlined, waiting.length, 'tờ trình xin tổ chức giải chờ duyệt', kAdminTabTournaments,
        names: waiting.map((r) => r.name));
  }

  // masters: a backup downloaded on this computer within the last 7 days
  if (state.canBackup) {
    final last = state.lastBackup;
    if (last == null) {
      add('backup', Icons.backup_outlined, 1, 'việc sao lưu dữ liệu: máy này chưa sao lưu lần nào', kAdminTabExports);
    } else {
      final days = today.difference(last).inDays;
      if (days >= 7) add('backup', Icons.backup_outlined, days, 'ngày chưa sao lưu dữ liệu trên máy này', kAdminTabExports);
    }
  }
  return todos;
}

/// "Việc cần xử lý" at the top of the admin page: what waits for this staff member, each with a
/// button to the tab where it is done.
class AdminTodoPanel extends StatelessWidget {
  final void Function(String tab) onOpen;

  const AdminTodoPanel({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!followsAdminTodos(state)) return const SizedBox.shrink();
    final todos = adminTodos(state);
    if (todos.isEmpty) {
      return Container(
        key: const ValueKey('admin-todo-none'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: UIColor.successSoft,
          border: Border.all(color: UIColor.success),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.task_alt_rounded, size: 20, color: UIColor.success),
          const SizedBox(width: 10),
          Expanded(child: Text('Không có việc nào đang chờ xử lý.', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.success))),
        ]),
      );
    }
    final total = todos.fold(0, (n, t) => n + t.count);
    return AppPanel(
      key: const ValueKey('admin-todo'),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Row(children: [
            const AppIconBadge(Icons.pending_actions_rounded, red: true),
            const SizedBox(width: 12),
            Expanded(child: Text('Việc cần xử lý', style: AppTextStyle.h3)),
            AppPill('$total việc', red: true),
          ]),
        ),
        for (final t in todos)
          Container(
            key: ValueKey('admin-todo:${t.key}'),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
            child: Row(children: [
              Icon(t.icon, size: 20, color: UIColor.iconFg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '${t.count} ', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
                    TextSpan(text: t.text, style: AppTextStyle.body),
                  ])),
                  if (t.detail != null) Text(t.detail!, style: AppTextStyle.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 10),
              AppOutlineButton(
                key: ValueKey('admin-todo-open:${t.key}'),
                label: 'Mở',
                icon: Icons.arrow_forward_rounded,
                compact: true,
                onPressed: () => onOpen(t.tab),
              ),
            ]),
          ),
      ]),
    );
  }
}
