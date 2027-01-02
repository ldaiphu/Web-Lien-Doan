import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/admin/admin_list.dart';
import 'package:presentation/screen/exams/exam_board.dart';
import 'package:presentation/screen/exams/exam_grading.dart';
import 'package:presentation/screen/exams/exam_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_message.dart';
import 'package:ui_kit/ui_kit.dart';

/// What the federation does next for an exam: the red button of its row.
enum ExamNextStep { confirm, board, addEntries, grade, extend, fees, print, none }

/// Where an exam stands on its way from the club's request to the profiles.
class ExamProgress {
  final BeltExam exam;
  final int entries;
  final int clubs;
  final int paidClubs;

  /// Its day has passed (the day after the exam, or later).
  final bool held;

  /// It is the exam day, or later.
  final bool started;
  final bool resultsSent;
  final bool graded;
  final bool hasBoard;
  final bool decisionSent;
  final DateTime now;

  const ExamProgress._({
    required this.exam,
    required this.entries,
    required this.clubs,
    required this.paidClubs,
    required this.held,
    required this.started,
    required this.resultsSent,
    required this.graded,
    required this.hasBoard,
    required this.decisionSent,
    required this.now,
  });

  factory ExamProgress.of(AppState state, BeltExam e, {DateTime? now}) {
    final time = now ?? state.clock();
    final today = DateTime(time.year, time.month, time.day);
    final day = DateTime(e.examDate.year, e.examDate.month, e.examDate.day);
    final entries = state.examEntries.where((x) => x.examId == e.id).toList();
    final clubs = {for (final x in entries) x.clubId};
    bool sent(DocumentKind kind) => state.documents.any((d) => d.examId == e.id && d.kind == kind);
    return ExamProgress._(
      exam: e,
      entries: entries.length,
      clubs: clubs.length,
      paidClubs: clubs.where((c) => state.feeConfirmed(FeeKind.exam, e.id, c)).length,
      held: day.isBefore(today),
      started: !day.isAfter(today),
      resultsSent: sent(DocumentKind.examResult),
      graded: entries.isNotEmpty && entries.every((x) => x.result != ExamResult.pending),
      hasBoard: e.judges.isNotEmpty || sent(DocumentKind.examPlan),
      decisionSent: sent(DocumentKind.examDecision),
      now: time,
    );
  }

  bool get confirmed => exam.status == ExamStatus.confirmed;
  bool get completed => exam.status == ExamStatus.completed;
  bool get feesDone => clubs > 0 && paidClubs == clubs;

  /// The results are in (or the federation held the exam itself, or marking has begun by hand).
  bool get toGrade => confirmed && entries > 0 && (resultsSent || graded || (held && !exam.isClubExam));

  /// The club has not sent the results of an exam already held.
  bool get resultsLate => confirmed && held && entries > 0 && !toGrade;

  bool get emptyList => confirmed && entries == 0;

  ExamNextStep get next {
    if (exam.status == ExamStatus.proposed) return ExamNextStep.confirm;
    if (completed) return clubs > 0 && !feesDone ? ExamNextStep.fees : ExamNextStep.print;
    if (!confirmed) return ExamNextStep.none;
    if (toGrade) return ExamNextStep.grade;
    if (emptyList) return ExamNextStep.addEntries;
    if (resultsLate) return exam.resultsDue != null && !exam.resultsOpenAt(now) ? ExamNextStep.extend : ExamNextStep.grade;
    if (!hasBoard) return ExamNextStep.board;
    if (!feesDone) return ExamNextStep.fees;
    return started ? ExamNextStep.grade : ExamNextStep.none;
  }

  /// The way in short: what is done, and what is not yet.
  List<(String, bool)> get steps => [
        ('Xác nhận', confirmed || completed),
        ('QĐ Ban giám khảo', hasBoard),
        ('Lệ phí${clubs == 0 ? '' : ' $paidClubs/$clubs CLB'}', feesDone),
        ('File kết quả', resultsSent || completed),
        ('Chấm', graded || completed),
        ('QĐ công nhận', decisionSent),
        ('Vào hồ sơ', completed),
      ];
}

/// One exam of the admin tab: where it stands, a red button for the next step, the list and the fees
/// at hand, everything else in the "⋯" menu.
class ExamAdminRow extends StatelessWidget {
  final BeltExam exam;
  final VoidCallback onDelete;

  const ExamAdminRow({super.key, required this.exam, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = exam;
    final edit = state.canManageExams;
    final p = ExamProgress.of(state, e);
    final entries = state.examEntries.where((x) => x.examId == e.id).toList();
    final passed = entries.where((x) => x.result.passes).length;
    final pending = entries.where((x) => x.result == ExamResult.pending).length;
    // Thủ khoa first, then Á khoa.
    final honors = entries.where((x) => x.result.isHonor).toList()..sort((a, b) => a.result.index.compareTo(b.result.index));
    final applications = state.documents.where((d) => d.examId == e.id && d.kind == DocumentKind.examApplication).length;
    void fees() => showDialog(context: context, builder: (_) => ExamFeesDialog(examId: e.id!));
    void grade() => showExamGradingDialog(context, e);
    void board() => showExamBoardDialog(context, e);
    void list() {
      if (e.isClubExam && p.emptyList) state.adminClubId = e.clubId;
      state.openExam(e.id!);
    }

    final next = edit ? p.next : ExamNextStep.none;
    final boardLabel = e.judges.isEmpty ? 'QĐ Ban giám khảo' : 'Ban giám khảo (${e.judges.length})';
    final primary = switch (next) {
      ExamNextStep.confirm => ('Xác nhận kỳ thi', Icons.verified_outlined, () => showConfirmExamDialog(context, e)),
      ExamNextStep.board => (boardLabel, Icons.groups_rounded, board),
      ExamNextStep.addEntries => ('Lập danh sách', Icons.person_add_alt_outlined, list),
      ExamNextStep.grade => ('Chấm kết quả', Icons.fact_check_outlined, grade),
      ExamNextStep.extend => ('Gia hạn gửi kết quả', Icons.event_outlined, () => showConfirmExamDialog(context, e)),
      ExamNextStep.fees => ('Lệ phí', Icons.payments_outlined, fees),
      ExamNextStep.print => ('Kết quả & in giấy', Icons.print_outlined, grade),
      ExamNextStep.none => null,
    };
    final open = p.confirmed || p.completed;
    final menu = <(String, IconData, VoidCallback, bool)>[
      if (edit && e.status == ExamStatus.rejected)
        ('Xác nhận kỳ thi', Icons.verified_outlined, () => showConfirmExamDialog(context, e), false),
      if (edit && p.confirmed && next != ExamNextStep.grade) ('Chấm kết quả', Icons.fact_check_outlined, grade, false),
      if (edit && p.completed && next != ExamNextStep.print) ('Kết quả & in giấy', Icons.print_outlined, grade, false),
      // the decision forming the judging board, before or after the exam is confirmed
      if (edit && e.status != ExamStatus.rejected && next != ExamNextStep.board) (boardLabel, Icons.groups_rounded, board, false),
      if (edit && p.confirmed && next != ExamNextStep.extend)
        ('Hạn gửi kết quả', Icons.event_outlined, () => showConfirmExamDialog(context, e), false),
      if (edit && p.resultsLate && e.isClubExam)
        ('Nhắn CLB gửi kết quả', Icons.chat_outlined, () => showExamReminder(context, e, results: true), false),
      if (p.completed) ('Giấy chứng nhận (QR)', Icons.qr_code_2_rounded, () => showExamCertificates(context, e), false),
      if (state.isMaster && e.isClubExam && !p.completed)
        e.judgeLinks
            ? ('Tắt link giám khảo', Icons.link_off_rounded, () => _judgeLinks(context, e, false), true)
            : ('Cho phép link giám khảo', Icons.qr_code_2_rounded, () => _judgeLinks(context, e, true), false),
      if (edit && !p.completed) ('Sửa', Icons.edit_outlined, () => showExamFormDialog(context, exam: e), false),
      if (edit && e.status == ExamStatus.proposed) ('Không duyệt', Icons.block_rounded, () => rejectExam(context, e), true),
      if (edit) ('Xóa', Icons.delete_outline_rounded, onDelete, true),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(e.name, style: AppTextStyle.bodyStrong),
                ExamStatusPill(e),
              ]),
              Text(
                [
                  e.isClubExam ? state.clubName(e.clubId) : 'Kỳ thi của liên đoàn',
                  'Ngày thi ${formatDate(e.examDate)}',
                  ?e.location,
                  if (e.decisionNo != null) 'QĐ ${e.decisionNo}',
                ].join(' · '),
                style: AppTextStyle.small,
              ),
              Text(
                [
                  '${entries.length} thí sinh',
                  '${p.clubs} CLB',
                  applications > 0 ? 'đã gửi tờ trình' : 'chưa gửi tờ trình',
                  if (passed > 0) '$passed đạt',
                  if (open && pending > 0) '$pending chờ kết quả',
                ].join(' · '),
                style: AppTextStyle.small,
              ),
              if (open) ...[
                const SizedBox(height: 6),
                Wrap(key: ValueKey('exam-steps:${e.id}'), spacing: 12, runSpacing: 4, children: [
                  for (final (label, done) in p.steps)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          size: 15, color: done ? UIColor.success : UIColor.textFaint),
                      const SizedBox(width: 4),
                      Text(label, style: AppTextStyle.small.copyWith(color: done ? UIColor.success : UIColor.textMuted)),
                    ]),
                ]),
                const SizedBox(height: 4),
              ],
              if (honors.isNotEmpty)
                Text(
                  honors.map((x) => '${x.result.label}: ${x.fullName} (${state.clubName(x.clubId)})').join(' · '),
                  style: AppTextStyle.small.copyWith(color: UIColor.warning),
                ),
              if (e.resultsDue != null && p.confirmed && !p.resultsSent)
                Text(
                  'Hạn gửi file kết quả: ${formatDateTime(e.resultsDue)}${e.resultsOpenAt(p.now) ? '' : ' (đã hết hạn)'}',
                  style: AppTextStyle.small.copyWith(color: e.resultsOpenAt(p.now) ? UIColor.textBody : UIColor.redText),
                ),
              if (e.judges.isEmpty && e.proposedJudges.isNotEmpty)
                Text(
                  'CLB đề xuất Ban giám khảo: ${[for (final j in e.proposedJudges) j.line].join('; ')}',
                  key: ValueKey('exam-proposal:${e.id}'),
                  style: AppTextStyle.small,
                ),
              if (e.judgeLinks)
                Text(
                  'Đã cho phép CLB chấm bằng link giám khảo',
                  key: ValueKey('exam-judge-links-on:${e.id}'),
                  style: AppTextStyle.small.copyWith(color: UIColor.success),
                ),
              if (e.note != null) Text('Ghi chú của CLB: ${e.note}', style: AppTextStyle.small),
              if (e.adminNote != null) Text('Liên đoàn ghi chú: ${e.adminNote}', style: AppTextStyle.small),
            ]),
          ),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (primary case (final label, final icon, final action))
              AppButton(key: ValueKey('exam-next:${e.id}'), label: label, icon: icon, onPressed: action),
            if (next != ExamNextStep.addEntries)
              AppOutlineButton(label: 'Danh sách', icon: Icons.format_list_bulleted_rounded, compact: true, onPressed: list),
            if (open && next != ExamNextStep.fees)
              AppOutlineButton(
                key: ValueKey('exam-fees:${e.id}'),
                label: 'Lệ phí',
                icon: Icons.payments_outlined,
                compact: true,
                onPressed: fees,
              ),
            if (menu.isNotEmpty) AdminMoreMenu(key: ValueKey('exam-menu:${e.id}'), items: menu),
          ]),
        ],
      ),
    );
  }
}

/// A master lets the club mark [e] through "Link cho giám khảo", or stops it; stopping asks first.
Future<void> _judgeLinks(BuildContext context, BeltExam e, bool allowed) async {
  if (!allowed) {
    final ok = await confirmDialog(
      context,
      title: 'Tắt link giám khảo',
      message: 'Link của giám khảo kỳ thi "${e.name}" sẽ ngừng chấm ngay. Điểm giám khảo đã chấm vẫn giữ; '
          'câu lạc bộ tự nhập điểm cuối cùng ở Bảng chấm thi.',
      confirmLabel: 'Tắt',
    );
    if (!ok || !context.mounted) return;
  }
  await runWithFeedback(
    context,
    () => AppScope.read(context).setExamJudgeLinksAllowed(e.id!, allowed),
    success: allowed ? 'Đã cho phép chấm bằng link giám khảo.' : 'Đã tắt link giám khảo.',
  );
}
