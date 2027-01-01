import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/admin/exam_row.dart';
import 'package:presentation/screen/admin/tournament_admin.dart';
import 'package:presentation/screen/exams/exam_grading.dart';
import 'package:presentation/screen/exams/exam_widgets.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/head_message.dart';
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

  /// Opens the very window where the work is done; null opens [tab].
  final void Function(BuildContext context)? open;

  /// Writes to the club concerned (Zalo), when it is the club that keeps the work waiting.
  final void Function(BuildContext context)? message;

  const AdminTodo(this.key, this.icon, this.count, this.text, this.tab, {this.detail, this.open, this.message});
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
  void add(String key, IconData icon, int count, String text, String tab,
      {Iterable<String> names = const [], void Function(BuildContext)? open, void Function(BuildContext)? message}) {
    if (count == 0) return;
    todos.add(AdminTodo(key, icon, count, text, tab, detail: names.isEmpty ? null : names.join(' · '), open: open, message: message));
  }

  final exams = [...state.beltExams]..sort((a, b) => a.examDate.compareTo(b.examDate));

  if (state.canReviewHeadClubs) {
    add(
      'head-profiles',
      Icons.badge_outlined,
      state.clubPeople.where((p) => p.isHead && p.profileState == ProfileState.pending).length,
      'hồ sơ Trưởng CLB chờ xác thực',
      kAdminTabHeads,
    );
    add('head-clubs', Icons.apartment_outlined, state.clubsToReview.length, 'câu lạc bộ chờ duyệt', kAdminTabHeads);
    add(
      'head-decisions',
      Icons.description_outlined,
      state.headClubRequests.where((h) => h.approved && h.decisionPath != null && !h.decisionConfirmed).length,
      'quyết định thành lập CLB chờ xác nhận',
      kAdminTabHeads,
    );
  }

  if (state.canManageExams) {
    for (final e in exams) {
      final names = [e.name, 'ngày thi ${formatDate(e.examDate)}'];
      if (e.status == ExamStatus.proposed) {
        add('exam-proposed:${e.id}', Icons.event_available_outlined, 1, 'kỳ thi thăng đai chờ xác nhận', kAdminTabExams,
            names: names, open: (c) => showConfirmExamDialog(c, e));
      }
      if (e.status != ExamStatus.confirmed) continue;
      final p = ExamProgress.of(state, e, now: today);
      if (p.toGrade) {
        add('exam-results:${e.id}', Icons.fact_check_outlined, 1,
            p.resultsSent ? 'kỳ thi đã gửi file kết quả, chờ chấm' : 'kỳ thi đã thi xong, chờ chấm', kAdminTabExams,
            names: names, open: (c) => showExamGradingDialog(c, e));
      } else if (p.resultsLate) {
        final due = e.resultsDue;
        final over = due != null && !e.resultsOpenAt(today);
        add('exam-late:${e.id}', Icons.running_with_errors_rounded, 1, 'kỳ thi đã thi xong, câu lạc bộ chưa gửi kết quả', kAdminTabExams,
            names: [...names, if (due != null) over ? 'đã hết hạn gửi, cần gia hạn' : 'hạn gửi ${formatDate(due.toLocal())}'],
            open: (c) => over ? showConfirmExamDialog(c, e) : showExamGradingDialog(c, e),
            message: (c) => showExamReminder(c, e, results: true));
      } else if (p.emptyList) {
        add('exam-empty:${e.id}', Icons.person_add_alt_outlined, 1, 'kỳ thi chưa có võ sinh nào trong danh sách', kAdminTabExams,
            names: names,
            open: (_) => _openExam(state, e),
            message: e.isClubExam ? (c) => showExamReminder(c, e, results: false) : null);
      }
    }
  }

  if (state.canConfirmExamFees) {
    // clubs with candidates in a confirmed exam, held within the last 60 days or still to come
    final since = today.subtract(const Duration(days: 60));
    final open = [
      for (final e in exams)
        if ((e.status == ExamStatus.confirmed || e.status == ExamStatus.completed) && !e.examDate.isBefore(since)) e,
    ];
    if (state.paymentAccounts[null] == null && open.any((e) => e.entryFee > 0)) {
      add('payment-account', Icons.account_balance_outlined, 1, 'tài khoản nhận lệ phí thi thăng đai chưa nhập', kAdminTabExams,
          names: const ['Câu lạc bộ chưa có mã QR để chuyển tiền'], open: (c) => editFeeAccount(c, null));
    }
    for (final e in open) {
      final unpaid = {for (final x in state.examEntries) if (x.examId == e.id) x.clubId}
          .where((c) => !state.feeConfirmed(FeeKind.exam, e.id, c) || state.feeDue(FeeKind.exam, e.id!, c, state.examFeeOf(e, c)) > 0)
          .toList();
      add('exam-fees:${e.id}', Icons.payments_outlined, unpaid.length, 'CLB chưa được xác nhận lệ phí thi thăng đai', kAdminTabExams,
          names: [e.name, for (final c in unpaid) state.clubName(c)],
          open: (c) => showDialog(context: c, builder: (_) => ExamFeesDialog(examId: e.id!)));
    }
  }

  // tournament fees: masters, the office and each tournament's thư ký giải, until a week after it ends
  for (final t in state.tournaments) {
    if (!state.canConfirmFeesOf(t.id) || t.endDate.isBefore(today.subtract(const Duration(days: 7)))) continue;
    final unpaid = {for (final r in state.registrations) if (r.tournamentId == t.id) r.clubId}
        .where((c) => !state.feeConfirmed(FeeKind.tournament, t.id, c))
        .length;
    add('tournament-fees:${t.id}', Icons.payments_outlined, unpaid, 'đơn vị chưa được xác nhận lệ phí giải', kAdminTabTournaments,
        names: [t.name], open: (c) => showDialog(context: c, builder: (_) => TournamentFeesDialog(tournamentId: t.id!)));
  }
  if (state.canDecideTournamentRequests) {
    final waiting = state.tournamentRequests.where((r) => r.pending).toList();
    add('tournament-requests', Icons.flag_outlined, waiting.length, 'tờ trình xin tổ chức giải chờ duyệt', kAdminTabTournaments,
        names: waiting.map((r) => r.name));
  }

  if (state.isMaster) {
    final bills = state.webPayments.where((p) => p.pending).toList();
    add('web-bills', Icons.receipt_long_outlined, bills.length, 'bill VIP, phí web chờ xác nhận', kAdminTabWebFees,
        names: bills.map((p) => '${p.clubName} · ${formatVnd(p.amount)}'));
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

/// The exam's page with the organizing club picked, so its list can be filled in at once.
void _openExam(AppState state, BeltExam e) {
  if (e.isClubExam) state.adminClubId = e.clubId;
  state.openExam(e.id!);
}

/// "Việc cần xử lý" at the top of the admin page: what waits for this staff member, each with a
/// button straight to the window (or the tab) where it is done.
class AdminTodoPanel extends StatefulWidget {
  final void Function(String tab) onOpen;

  const AdminTodoPanel({super.key, required this.onOpen});

  @override
  State<AdminTodoPanel> createState() => _AdminTodoPanelState();
}

class _AdminTodoPanelState extends State<AdminTodoPanel> {
  /// Lines shown before "Xem tất cả": the tabs stay within reach on a busy day.
  static const _short = 6;
  bool _all = false;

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
        for (final t in _all ? todos : todos.take(_short))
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
              Wrap(spacing: 6, runSpacing: 6, direction: isPhone(context) ? Axis.vertical : Axis.horizontal, children: [
                if (t.message case final message?)
                  AppOutlineButton(
                    key: ValueKey('admin-todo-message:${t.key}'),
                    label: 'Nhắn CLB',
                    icon: Icons.chat_outlined,
                    compact: true,
                    onPressed: () => message(context),
                  ),
                AppOutlineButton(
                  key: ValueKey('admin-todo-open:${t.key}'),
                  label: 'Mở',
                  icon: Icons.arrow_forward_rounded,
                  compact: true,
                  onPressed: () => t.open == null ? widget.onOpen(t.tab) : t.open!(context),
                ),
              ]),
            ]),
          ),
        if (todos.length > _short)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
            child: AppOutlineButton(
              key: const ValueKey('admin-todo-all'),
              label: _all ? 'Thu gọn' : 'Xem tất cả (${todos.length} mục)',
              compact: true,
              onPressed: () => setState(() => _all = !_all),
            ),
          ),
      ]),
    );
  }
}
