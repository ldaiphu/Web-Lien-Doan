import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_events.dart' show ExamFeesDialog;
import 'package:presentation/screen/exams/exam_board.dart';
import 'package:presentation/screen/exams/exam_entries_import.dart';
import 'package:presentation/screen/exams/exam_grading.dart';
import 'package:presentation/screen/exams/exam_mark_sheet.dart';
import 'package:presentation/screen/exams/exam_widgets.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Belt promotion exams: public schedule, then (signed in) the club opens its exam,
/// builds the entry list, sends the signed application and, once the federation
/// confirmed the exam, the result file until the deadline.
class ExamsPage extends StatefulWidget {
  const ExamsPage({super.key});

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> with KeepOnBack {
  final _anchor = GlobalKey();
  String? _examId;
  PersonSort _sort = PersonSort.beltUp;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    // an exam opened from elsewhere wins over the one picked when the browser left this page
    _examId = state.focusExamId ?? _examId;
    state.focusExamId = null;
  }

  @override
  Map<String, Object?> keepOnBack() => {'exams-picked': _examId, 'exams-sort': _sort};

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    _examId = kept['exams-picked'] as String?;
    if (kept['exams-sort'] case final PersonSort sort) _sort = sort;
  }

  BeltExam? _selected(AppState state, List<BeltExam> exams) {
    final chosen = exams.where((e) => e.id == _examId).firstOrNull;
    if (chosen != null) return chosen;
    final club = state.activeClubId;
    final own = exams.where((e) => club != null && (e.clubId == club || e.invites(club)) && e.status != ExamStatus.completed).toList()
      ..sort((a, b) => a.examDate.compareTo(b.examDate));
    final open = exams.where((e) => e.isOpen).toList()..sort((a, b) => a.examDate.compareTo(b.examDate));
    return own.firstOrNull ?? open.firstOrNull ?? exams.firstOrNull;
  }

  void _open(BeltExam e) {
    setState(() => _examId = e.id);
    Scrollable.ensureVisible(_anchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    final exams = [...state.visibleExams]..sort((a, b) => b.examDate.compareTo(a.examDate));
    final exam = _selected(state, exams);
    final staffViewer = state.isStaff && !state.canViewExams;
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Thi thăng đai',
        subtitle: 'Câu lạc bộ mở kỳ thi, lập danh sách dự thi và gửi đơn có chữ ký. '
            'Liên đoàn xác nhận kỳ thi và hạn gửi file kết quả, sau đó cập nhật cấp đai vào hồ sơ thành viên.',
        trailing: state.clubFullAccess
            ? AppButton(label: 'Mở kỳ thi thăng đai', icon: Icons.add_rounded, onPressed: () => showExamFormDialog(context))
            : state.canManageExams
                ? AppButton(label: 'Tạo kỳ thi thăng đai', icon: Icons.add_rounded, onPressed: () => showExamFormDialog(context))
                : null,
      ),
      const SizedBox(height: 22),
      if (exams.isEmpty)
        AppPanel(
          child: AppEmptyState(
            icon: Icons.workspace_premium_outlined,
            title: 'Chưa có kỳ thi',
            message: state.clubFullAccess
                ? 'Câu lạc bộ chưa mở kỳ thi nào. Bấm "Mở kỳ thi thăng đai" để bắt đầu.'
                : 'Chưa có kỳ thi thăng đai nào được xác nhận.',
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
          final w = (c.maxWidth - (columns - 1) * 15) / columns;
          return Wrap(spacing: 15, runSpacing: 15, children: [
            for (final e in exams)
              SizedBox(width: w, child: _ExamCard(exam: e, selected: e.id == exam?.id, onOpen: () => _open(e))),
          ]);
        }),
      const SizedBox(height: 26),
      KeyedSubtree(
        key: _anchor,
        child: !state.hasDataAccess
            ? const AccessGate(
                message: 'Trưởng CLB / HLV đăng nhập để mở kỳ thi, lập danh sách dự thi, gửi đơn có chữ ký và file kết quả thi.',
              )
            : staffViewer
                // Ban chấp hành: live numbers only.
                ? (exam == null ? const SizedBox.shrink() : ExamLiveStats(exam: exam))
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const ClubBar(),
                    if (exam != null) ...[
                      if (state.isStaff) ...[const SizedBox(height: 18), ExamLiveStats(exam: exam)],
                      const SizedBox(height: 18),
                      _EntriesPanel(
                        exam: exam,
                        exams: exams,
                        onExam: (id) => setState(() => _examId = id),
                        sort: _sort,
                        onSort: (v) => setState(() => _sort = v),
                      ),
                      const SizedBox(height: 18),
                      _ExamFeePanel(exam: exam),
                      _ExamSteps(exam: exam),
                    ],
                  ]),
      ),
    ]);
  }
}

class _ExamCard extends StatelessWidget {
  final BeltExam exam;
  final bool selected;
  final VoidCallback onOpen;

  const _ExamCard({required this.exam, required this.selected, required this.onOpen});

  Future<void> _delete(BuildContext context, BeltExam e) async {
    final ok = await confirmDialog(context, title: 'Xóa kỳ thi', message: 'Xóa ${e.name} và danh sách dự thi của kỳ thi này?');
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteBeltExam(e.id!), success: 'Đã xóa kỳ thi.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = exam;
    final mine = state.visibleExamEntries.where((x) => x.examId == e.id).length;
    final own = e.isClubExam && e.clubId == state.activeClubId;
    final invited = e.invites(state.activeClubId);
    final editable = own && state.clubFullAccess && e.status == ExamStatus.proposed;
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 15, color: UIColor.iconMuted),
            const SizedBox(width: 7),
            Expanded(child: Text(text, style: AppTextStyle.small.copyWith(color: UIColor.textBody))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? UIColor.red : UIColor.line, width: selected ? 1.5 : 1),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DateBlock(e.examDate),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ExamStatusPill(e),
              const SizedBox(height: 7),
              Text(e.name, style: AppTextStyle.h3.copyWith(fontSize: 16)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        if (e.isClubExam) line(Icons.apartment_outlined, 'Đơn vị tổ chức: ${state.clubName(e.clubId)}'),
        if (e.guestClubIds.isNotEmpty)
          line(Icons.groups_outlined, 'Cùng tham gia: ${[for (final c in e.guestClubIds) state.clubName(c)].join(', ')}'),
        if (invited) line(Icons.mark_email_read_outlined, 'Câu lạc bộ của bạn được mời cùng tham gia.'),
        if (e.decisionNo != null) line(Icons.gavel_rounded, 'Quyết định số ${e.decisionNo}'),
        if (e.location != null) line(Icons.place_outlined, e.location!),
        if (e.registrationDeadline != null) line(Icons.timer_outlined, 'Hạn chốt danh sách: ${formatDateTime(e.registrationDeadline)}'),
        if (e.resultsDue != null && e.status == ExamStatus.confirmed)
          line(Icons.upload_file_rounded, 'Hạn gửi file kết quả: ${formatDateTime(e.resultsDue)}'),
        if (e.adminNote != null && (own || state.isStaff)) line(Icons.chat_bubble_outline_rounded, 'Liên đoàn: ${e.adminNote}'),
        if (e.proposedJudges.isNotEmpty && ((own && state.clubFullAccess) || state.isStaff))
          line(Icons.how_to_reg_outlined, 'Đề xuất Ban giám khảo: ${[for (final j in e.proposedJudges) j.line].join('; ')}'),
        if (e.note != null) ...[
          const SizedBox(height: 8),
          Text('Ghi chú: ${e.note!}', maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTextStyle.muted),
        ],
        if (state.hasDataAccess) ...[
          const SizedBox(height: 8),
          Text(mine == 0 ? 'Chưa có thí sinh' : '$mine thí sinh', style: AppTextStyle.meta),
        ],
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          state.canEditExamEntries && (e.openFor(state.activeClubId) || e.lateOpenFor(state.activeClubId))
              ? AppButton(label: 'Lập danh sách dự thi', icon: Icons.arrow_forward_rounded, onPressed: onOpen)
              : AppOutlineButton(label: 'Xem danh sách & kết quả', icon: Icons.list_alt_rounded, onPressed: onOpen),
          if (editable) ...[
            AppIconButton(icon: Icons.edit_outlined, tooltip: 'Sửa kỳ thi', onPressed: () => showExamFormDialog(context, exam: e)),
            AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa kỳ thi', onPressed: () => _delete(context, e)),
          ],
        ]),
      ]),
    );
  }
}

class ResultPill extends StatelessWidget {
  final ExamResult result;

  const ResultPill(this.result, {super.key});

  @override
  Widget build(BuildContext context) => switch (result) {
        ExamResult.passed => const AppPill('Đạt'),
        ExamResult.failed => const AppPill('Không đạt', red: true),
        ExamResult.top => _pill(result.label, background: UIColor.boardGoldSoft, color: UIColor.warning, cup: UIColor.medalGold),
        ExamResult.runnerUp => _pill(result.label, background: UIColor.iconBg, color: UIColor.textLabel, cup: UIColor.medalSilver),
        ExamResult.pending => _pill(result.label, background: UIColor.iconBg, color: UIColor.textMuted),
      };

  static Widget _pill(String text, {required Color background, required Color color, Color? cup}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (cup != null) ...[Icon(Icons.emoji_events_rounded, size: 14, color: cup), const SizedBox(width: 4)],
          Text(text, style: AppTextStyle.pill.copyWith(color: color)),
        ]),
      );
}

/// The club's candidates for one exam: add (one or many from profiles), remove, results.
class _EntriesPanel extends StatelessWidget {
  final BeltExam exam;
  final List<BeltExam> exams;
  final ValueChanged<String?> onExam;

  /// Order inside each club.
  final PersonSort sort;
  final ValueChanged<PersonSort> onSort;

  const _EntriesPanel({required this.exam, required this.exams, required this.onExam, required this.sort, required this.onSort});

  static const _perPage = 10;

  Future<void> _delete(BuildContext context, BeltExamEntry e) async {
    final ok = await confirmDialog(context, title: 'Xóa khỏi danh sách', message: 'Xóa ${e.fullName} khỏi danh sách dự thi?');
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteExamEntry(e.id!), success: 'Đã xóa khỏi danh sách.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final club = state.activeClubId;
    final organizer = exam.isClubExam && exam.clubId == club;
    final invited = exam.invites(club);
    final own = !exam.isClubExam || organizer || invited;
    final open = state.canManageExams ? exam.isOpen : exam.openFor(club);
    // Until the end of the exam day a confirmed club exam takes more candidates from its clubs, marked "Bổ sung".
    final late = !state.canManageExams && !open && state.clubFullAccess && exam.lateOpenFor(club);
    // The organizer may also remove the candidates of the clubs it invited while the exam is open.
    bool canChange(BeltExamEntry e) =>
        state.canManageExams ||
        (state.clubFullAccess && own && open && (e.clubId == club || organizer)) ||
        (late && e.addedLate && e.clubId == club);
    final String? lockedReason = switch (exam) {
      _ when state.canManageExams || open || late => null,
      BeltExam(isClubExam: true, status: ExamStatus.confirmed) => 'Liên đoàn đã xác nhận kỳ thi. Danh sách dự thi đã chốt.',
      BeltExam(status: ExamStatus.completed) => 'Kỳ thi đã có kết quả và được cập nhật vào hồ sơ thành viên.',
      BeltExam(status: ExamStatus.rejected) =>
        'Kỳ thi chưa được liên đoàn duyệt${exam.adminNote == null ? '' : ': ${exam.adminNote}'}.',
      _ => 'Kỳ thi đã hết hạn chốt danh sách lúc ${formatDateTime(exam.registrationDeadline)}. Danh sách đã khóa.',
    };
    final entries = state.visibleExamEntries.where((e) => e.examId == exam.id).toList()
      ..sort((a, b) => state.compareExamEntries(a, b, sort: sort));
    // Clubs and visitors see only the results the federation published (the kế toán completes the
    // exam); until then every entry reads "Chờ kết quả".
    final official = exam.status == ExamStatus.completed || state.canManageExams || (state.isStaff && state.canViewExams);
    final passed = official ? entries.where((e) => e.result.passes).length : 0;
    final top = official ? entries.where((e) => e.result == ExamResult.top).length : 0;
    final runnerUp = official ? entries.where((e) => e.result == ExamResult.runnerUp).length : 0;
    final honors = [if (top > 0) '$top thủ khoa', if (runnerUp > 0) '$runnerUp á khoa'].join(', ');
    final phone = isPhone(context);
    return AppPanel(
      padding: EdgeInsets.all(phone ? 16 : 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Danh sách dự thi',
          note: '${entries.length} thí sinh${passed > 0 ? ' · $passed đạt${honors.isEmpty ? '' : ' ($honors)'}' : ''}'
              '${state.activeClubId == null && state.isStaff ? ' · tất cả câu lạc bộ' : ''}'
              '${invited ? ' · kỳ thi do ${state.clubName(exam.clubId)} tổ chức, câu lạc bộ của bạn được mời' : ''}'
              '${organizer && exam.guestClubIds.isNotEmpty ? ' · gồm cả câu lạc bộ được mời' : ''}',
          trailing: SizedBox(
            width: phone ? double.infinity : 340,
            child: AppDropdown<String>(
              value: exam.id,
              items: [for (final e in exams) (e.id!, '${e.name} · ${formatDate(e.examDate)}')],
              onChanged: onExam,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (!state.canEditExamEntries)
          const AppNotice('Tài khoản chỉ xem: không thể thay đổi danh sách.')
        else if (!own && !state.canManageExams)
          AppNotice('Kỳ thi do ${state.clubName(exam.clubId)} tổ chức.')
        else if (lockedReason != null)
          AppNotice(lockedReason, error: exam.status == ExamStatus.rejected)
        else if (state.activeClubId == null)
          const AppNotice('Chọn một câu lạc bộ ở thanh phía trên để thêm thí sinh vào danh sách.')
        else ...[
          if (late) ...[
            AppNotice(
              key: const ValueKey('exam-late-note'),
              'Liên đoàn đã xác nhận kỳ thi. Câu lạc bộ vẫn bổ sung được võ sinh của mình tới hết ngày thi '
              '(${formatDate(exam.examDate)}). Mỗi em bổ sung có nhãn "Bổ sung", Văn phòng Liên đoàn được báo, và lệ phí '
              'tính thêm cho em đó. Cần đổi em đã có trong danh sách thì báo Văn phòng Liên đoàn.',
            ),
            const SizedBox(height: 10),
          ],
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(
              label: 'Chọn nhanh từ hồ sơ',
              icon: Icons.playlist_add_check_rounded,
              onPressed: () => showDialog(context: context, builder: (_) => _BulkAddDialog(exam: exam)),
            ),
            AppOutlineButton(
              label: 'Nhập thí sinh khác',
              icon: Icons.person_add_alt_outlined,
              onPressed: () => showDialog(context: context, builder: (_) => _EntryFormDialog(exam: exam)),
            ),
            // a club's list sent outside the web, typed in once by the office
            if (state.canManageExams)
              AppOutlineButton(
                key: const ValueKey('exam-entries-import-open'),
                label: 'Nhập danh sách từ Excel',
                icon: Icons.table_view_rounded,
                onPressed: () => showExamEntriesImport(context, exam, state.activeClubId!),
              ),
          ]),
        ],
        if (entries.isNotEmpty) ...[
          const SizedBox(height: 14),
          // The judges' grading sheet, by level from the lowest belt up.
          Wrap(
            key: const ValueKey('exam-grading-sheet'),
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Danh sách thi đai (bảng chấm, xếp từ đai thấp lên):', style: AppTextStyle.muted),
              ExportButtons(
                table: () => examGradingSheet(state, exam, entries),
                fileName: exportFileName(['danh sach thi dai cham diem', exam.name]),
              ),
            ],
          ),
        ],
        if (entries.length > 1) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: phone ? double.infinity : 260,
              child: PersonSortDropdown(key: const ValueKey('exam-sort'), value: sort, onChanged: onSort),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (entries.isEmpty)
          const AppEmptyState(
            icon: Icons.assignment_ind_outlined,
            title: 'Chưa có thí sinh',
            message: 'Chọn thành viên từ hồ sơ câu lạc bộ để lập danh sách dự thi.',
          )
        else
          // ten a page like the other long lists; a search box once there is more than one page
          Builder(
            builder: (top) => PagedItems<BeltExamEntry>(
              // another exam or order starts on page 1
              key: ValueKey('exam-entries|${exam.id}|${sort.name}'),
              id: 'exam-entries',
              searchHint: 'Tìm họ tên, năm sinh, câu lạc bộ, cấp đai',
              unit: 'thí sinh',
              items: entries,
              perPage: _perPage,
              searchOf: entries.length > _perPage
                  ? (e) => [e.fullName, '${e.birthYear}', state.clubName(e.clubId), ?e.currentBelt, e.targetBelt, if (e.addedLate) 'Bổ sung'].join(' ')
                  : null,
              // the next page starts at its top, not where the page numbers were
              onPage: (_) => Scrollable.ensureVisible(top),
              builder: (shown) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final e in shown)
                  _EntryRow(
                    entry: e,
                    showResult: official,
                    grade: state.canManageExams && exam.status == ExamStatus.confirmed,
                    onDelete: canChange(e) ? () => _delete(context, e) : null),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final BeltExamEntry entry;

  /// False before the federation published the results: the row reads "Chờ kết quả".
  final bool showResult;

  /// True while the exam waits for grading: the result pill becomes a menu. Once the results are in the
  /// profiles they change only through "Hủy cập nhật vào hồ sơ", so the certificates stay in step.
  final bool grade;
  final VoidCallback? onDelete;

  const _EntryRow({required this.entry, required this.showResult, this.grade = false, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = entry;
    final photo = state.athleteById(e.athleteId)?.portraitPath;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Row(children: [
        StorageImage(
          path: photo,
          width: 42,
          height: 56,
          radius: 6,
          fallback: Container(
            width: 42,
            height: 56,
            decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(6)),
            child: const Icon(Icons.person_rounded, color: UIColor.dashed),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(e.fullName, style: AppTextStyle.bodyStrong),
              if (e.addedLate) AppPill('Bổ sung', key: ValueKey('exam-entry-late:${e.id}')),
            ]),
            Text(
              [
                '${e.birthYear}',
                ?e.gender,
                if (state.isStaff || e.clubId != state.activeClubId) state.clubName(e.clubId),
              ].join(' · '),
              style: AppTextStyle.small,
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              BeltBadge(e.currentBelt),
              const Icon(Icons.arrow_forward_rounded, size: 14, color: UIColor.iconMuted),
              BeltBadge(e.targetBelt),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        if (grade)
          PopupMenuButton<ExamResult>(
            tooltip: 'Cập nhật kết quả',
            onSelected: (r) => runWithFeedback(context, () => AppScope.read(context).setExamResult(e, r)),
            itemBuilder: (_) => [for (final r in ExamResult.values) PopupMenuItem(value: r, child: Text(r.label))],
            child: ResultPill(e.result),
          )
        else
          ResultPill(showResult ? e.result : ExamResult.pending),
        if (onDelete != null) AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: onDelete),
      ]),
    );
  }
}

/// Tick members of the club; each gets the next exam belt ("Thi lên", editable) as target.
class _BulkAddDialog extends StatefulWidget {
  final BeltExam exam;

  const _BulkAddDialog({required this.exam});

  @override
  State<_BulkAddDialog> createState() => _BulkAddDialogState();
}

class _BulkAddDialogState extends State<_BulkAddDialog> {
  final Map<String, String> _targets = {};
  final _search = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    final clubId = state.activeClubId!;
    setState(() {
      _saving = true;
      _error = null;
    });
    var added = 0;
    try {
      for (final entry in _targets.entries.toList()) {
        final a = state.athleteById(entry.key)!;
        await state.repo.saveBeltExamEntry(BeltExamEntry(
          examId: widget.exam.id!,
          clubId: clubId,
          athleteId: a.id,
          fullName: a.fullName,
          birthYear: a.birthYear,
          gender: a.gender,
          currentBelt: normalizeBelt(a.beltRank) ?? a.beltRank,
          targetBelt: entry.value,
        ));
        // saved: a second try after an error goes on with the others
        _targets.remove(entry.key);
        added++;
      }
      await state.refresh();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã thêm $added thí sinh vào danh sách dự thi.')));
      }
    } catch (e) {
      await state.refresh();
      if (mounted) setState(() => _error = '${added > 0 ? 'Đã thêm $added thí sinh. ' : ''}${AppException.from(e).message}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final already = {
      for (final e in state.examEntries)
        if (e.examId == widget.exam.id) e.athleteId,
    };
    final athletes = state.visibleAthletes
        .where((a) =>
            !already.contains(a.id) && examTargetsAbove(a.beltRank).isNotEmpty && searchMatches(a.fullName, _search.text))
        .toList();
    // "Chọn tất cả" takes the members with a known belt below black belt (holders of Huyền đai Nhất đẳng
    // and up are never listed); those without a belt may be black belts, so they are ticked by hand
    final selectable = [for (final a in athletes) if (beltIndex(a.beltRank) >= 0) a];
    final allTicked = selectable.isNotEmpty && selectable.every((a) => _targets.containsKey(a.id));
    final noBelt = athletes.length - selectable.length;
    return AppDialog(
      title: 'Chọn thí sinh dự thi',
      subtitle: '${widget.exam.name} · ${state.clubName(state.activeClubId)}',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(
          controller: _search,
          hint: 'Tìm theo tên',
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        if (selectable.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              AppOutlineButton(
                key: const ValueKey('bulk-add-all'),
                label: allTicked ? 'Bỏ chọn tất cả' : 'Chọn tất cả (${selectable.length})',
                icon: allTicked ? Icons.remove_done_rounded : Icons.done_all_rounded,
                compact: true,
                onPressed: () => setState(() {
                  for (final a in selectable) {
                    if (allTicked) {
                      _targets.remove(a.id);
                    } else {
                      _targets.putIfAbsent(a.id!, () => examTargetsAbove(a.beltRank).first);
                    }
                  }
                }),
              ),
              Text(
                'Không gồm hồ sơ từ Huyền đai Nhất đẳng trở lên'
                '${noBelt > 0 ? ' và $noBelt hồ sơ chưa ghi cấp đai (chọn từng người nếu cần)' : ''}.',
                key: const ValueKey('bulk-add-all-note'),
                style: AppTextStyle.small,
              ),
            ]),
          ),
        if (athletes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              state.visibleAthletes.isEmpty
                  ? 'Câu lạc bộ chưa có hồ sơ. Thêm hồ sơ ở trang "Hồ sơ thành viên" trước.'
                  : 'Không còn thành viên phù hợp (đã có trong danh sách hoặc đã đạt Huyền đai Nhất đẳng trở lên).',
              style: AppTextStyle.muted,
              textAlign: TextAlign.center,
            ),
          )
        else
          for (final a in athletes)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
              child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(
                  width: 250,
                  child: CheckboxListTile(
                    value: _targets.containsKey(a.id),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: UIColor.red,
                    title: Text(a.fullName, style: AppTextStyle.bodyStrong),
                    subtitle: Text('${a.birthYear} · ${normalizeBelt(a.beltRank) ?? a.beltRank ?? 'Chưa có cấp đai'}', style: AppTextStyle.small),
                    onChanged: (v) => setState(() {
                      if (v ?? false) {
                        _targets[a.id!] = examTargetsAbove(a.beltRank).first;
                      } else {
                        _targets.remove(a.id);
                      }
                    }),
                  ),
                ),
                if (_targets.containsKey(a.id))
                  SizedBox(
                    width: 230,
                    child: AppDropdown<String>(
                      value: _targets[a.id],
                      items: [
                        for (final r in examTargetsAbove(a.beltRank)) (r, isExamCheckLevel(r) ? r : 'Thi lên: ${examLevelName(r)}'),
                      ],
                      onChanged: (v) => setState(() => _targets[a.id!] = v!),
                    ),
                  ),
              ]),
            ),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          label: _targets.isEmpty ? 'Thêm vào danh sách' : 'Thêm ${_targets.length} thí sinh',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _targets.isEmpty ? null : _save,
        ),
      ],
    );
  }
}

/// Candidate without a profile yet (name, year, gender, belts).
class _EntryFormDialog extends StatefulWidget {
  final BeltExam exam;

  const _EntryFormDialog({required this.exam});

  @override
  State<_EntryFormDialog> createState() => _EntryFormDialogState();
}

class _EntryFormDialogState extends State<_EntryFormDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _year = TextEditingController();
  String? _gender;
  String? _current;
  String? _target;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.saveExamEntry(BeltExamEntry(
        examId: widget.exam.id!,
        clubId: state.activeClubId!,
        fullName: _name.text,
        birthYear: int.parse(_year.text.trim()),
        gender: _gender,
        currentBelt: _current,
        targetBelt: _target!,
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Thêm thí sinh dự thi',
        subtitle: widget.exam.name,
        maxWidth: 560,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormRow(children: [
              AppTextField(
                label: 'Họ và tên *',
                controller: _name,
                maxLength: 120,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
              ),
              AppTextField(
                label: 'Năm sinh *',
                controller: _year,
                maxLength: 4,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final y = int.tryParse(v?.trim() ?? '');
                  return (y == null || y < 1900 || y > DateTime.now().year) ? 'Năm sinh không hợp lệ.' : null;
                },
              ),
            ]),
            const SizedBox(height: 16),
            FormRow(children: [
              AppDropdown<String>(
                label: 'Giới tính',
                value: _gender,
                hint: 'Chọn giới tính',
                items: [for (final g in kGenders) (g, g)],
                onChanged: (v) => setState(() => _gender = v),
              ),
              AppDropdown<String>(
                label: 'Đai hiện tại',
                value: _current,
                hint: 'Chọn cấp đai',
                items: [for (final r in kBeltRanks) (r, r)],
                onChanged: (v) => setState(() {
                  _current = v;
                  final targets = examTargetsAbove(v);
                  if (!targets.contains(_target)) _target = targets.firstOrNull;
                }),
              ),
            ]),
            const SizedBox(height: 16),
            AppDropdown<String>(
              label: 'Thi lên *',
              value: _target,
              hint: 'Chọn cấp đai dự thi',
              items: [for (final r in examTargetsAbove(_current)) (r, examLevelLabel(r))],
              validator: (v) => v == null ? 'Vui lòng chọn cấp đai dự thi.' : null,
              onChanged: (v) => setState(() => _target = v),
            ),
            const SizedBox(height: 10),
            Text('Nên tạo hồ sơ thành viên trước để kết quả thi tự cập nhật vào hồ sơ.', style: AppTextStyle.small),
            if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: 'Thêm', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}

/// The fee of the club in the bar (every candidate times the exam's fee) with its payment QR code, or
/// the exam's total for staff without a club picked.
class _ExamFeePanel extends StatelessWidget {
  final BeltExam exam;

  const _ExamFeePanel({required this.exam});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final club = state.activeClubId;
    final entries = state.examEntries.where((x) => x.examId == exam.id && (club == null || x.clubId == club)).length;
    if (exam.status == ExamStatus.rejected || entries == 0) return const SizedBox.shrink();
    final accepted = exam.status == ExamStatus.confirmed || exam.status == ExamStatus.completed;
    final total = entries * exam.entryFee;
    final paid = club != null && state.feeConfirmed(FeeKind.exam, exam.id, club);
    final due = club == null ? 0 : state.feeDue(FeeKind.exam, exam.id!, club, total);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: AppPanel(
        key: const ValueKey('exam-fee-panel'),
        padding: EdgeInsets.all(isPhone(context) ? 16 : 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Lệ phí thi thăng đai',
            note: '$entries thí sinh × ${formatVnd(exam.entryFee)} = ${formatVnd(total)}${club == null ? ' · tất cả câu lạc bộ' : ''}',
            trailing: state.isStaff && accepted
                ? AppOutlineButton(
                    key: const ValueKey('exam-fees-open'),
                    label: 'Lệ phí từng CLB',
                    icon: Icons.payments_outlined,
                    compact: true,
                    onPressed: () => showDialog(context: context, builder: (_) => ExamFeesDialog(examId: exam.id!)),
                  )
                : null,
          ),
          if (club != null) ...[
            const SizedBox(height: 14),
            if (!accepted)
              const AppNotice('Mã QR chuyển khoản hiện sau khi Liên đoàn xác nhận kỳ thi.')
            else if (due == 0)
              AppNotice(paid ? 'Liên đoàn đã xác nhận câu lạc bộ nộp đủ lệ phí.' : 'Kỳ thi này không thu lệ phí.')
            else ...[
              if (paid) ...[
                AppNotice('Danh sách tăng sau khi xác nhận lệ phí: còn thiếu ${formatVnd(due)}.', error: true),
                const SizedBox(height: 14),
              ],
              FeePaymentView(payment: FeePayment.exam(state, exam, club)),
            ],
          ],
        ]),
      ),
    );
  }
}

/// The papers of an exam in the order a club goes through them: 1. the application it sends,
/// 2. the federation's decision to hold the exam, 3. the result file it sends from the exam venue
/// for the kế toán to mark, 4. the federation's decision recognising the results.
/// Two per row on wide screens (1 | 2, 3 | 4), one column otherwise.
class _ExamSteps extends StatelessWidget {
  final BeltExam exam;

  const _ExamSteps({required this.exam});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final steps = <Widget>[
          _ApplicationPanel(exam: exam),
          _FederationDecisionPanel(exam: exam, kind: DocumentKind.examPlan),
          _ResultFilePanel(exam: exam),
          _FederationDecisionPanel(exam: exam, kind: DocumentKind.examDecision),
        ];
        if (c.maxWidth < 900) {
          return Column(children: [
            for (final (i, s) in steps.indexed) ...[if (i > 0) const SizedBox(height: 18), s],
          ]);
        }
        return Column(children: [
          for (var i = 0; i < steps.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 18),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: steps[i]),
              const SizedBox(width: 18),
              Expanded(child: steps[i + 1]),
            ]),
          ],
        ]);
      });
}

/// Step 1: export the list, then send the application signed by the coach.
class _ApplicationPanel extends StatelessWidget {
  final BeltExam exam;

  const _ApplicationPanel({required this.exam});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final docs = state.documents
        .where((d) => d.kind == DocumentKind.examApplication && d.examId == exam.id && (clubId == null || d.clubId == clubId))
        .toList();
    final canSend = state.clubFullAccess &&
        (!exam.isClubExam || exam.clubId == clubId) &&
        exam.status != ExamStatus.rejected &&
        exam.status != ExamStatus.completed;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          key: const ValueKey('exam-application'),
          title: '1. Đơn đăng ký thi thăng đai',
          note: state.isClub && exam.isClubExam && exam.clubId == clubId
              ? 'Lập xong danh sách dự thi thì gửi tờ trình cho liên đoàn. Web soạn sẵn, bạn xem lại rồi bấm gửi.'
              : state.isClub
              ? 'Xuất danh sách (xem trước, in), ký tên rồi gửi bản chụp hoặc bản quét cho liên đoàn.'
              : 'Đơn kèm danh sách có chữ ký các câu lạc bộ đã gửi.',
        ),
        // the quick way first, made by the site; the paper way under it
        if (exam.isClubExam) _ExamRequestBlock(exam: exam, canSend: canSend && exam.clubId == clubId),
        const SizedBox(height: 14),
        if (canSend && exam.isClubExam) ...[
          Text('Cách khác: in danh sách, ký tay rồi gửi bản chụp', style: AppTextStyle.small),
          const SizedBox(height: 8),
        ],
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ExportButtons(
            table: () => examExport(state, exam, clubId: clubId),
            fileName: exportFileName(['danh sach thi dai', exam.name, if (clubId != null) state.clubName(clubId)]),
          ),
          if (canSend)
            UploadDocumentButton(
              label: 'Gửi đơn đã ký',
              outlined: exam.isClubExam,
              meta: ClubDocument(
                clubId: clubId,
                toFederation: true,
                kind: DocumentKind.examApplication,
                examId: exam.id,
                title: 'Đơn đăng ký thi đai – ${exam.name}',
                fileName: '',
              ),
            ),
          // a club that sent its request on paper: the office keeps the scan with the exam
          if (state.canManageExams && exam.isClubExam && exam.status != ExamStatus.rejected)
            UploadDocumentButton(
              key: const ValueKey('exam-paper-request'),
              label: 'Tải tờ trình bản giấy của CLB',
              meta: ClubDocument(
                clubId: exam.clubId,
                toFederation: true,
                kind: DocumentKind.examApplication,
                examId: exam.id,
                title: 'Tờ trình bản giấy câu lạc bộ gửi (Văn phòng tải lên) – ${exam.name}',
                fileName: '',
              ),
            ),
        ]),
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(state.isClub ? 'Chưa gửi đơn cho kỳ thi này.' : 'Chưa có đơn nào.', style: AppTextStyle.muted),
          )
        else
          for (final d in docs) DocumentTile(doc: d),
      ]),
    );
  }
}

/// "Tờ trình tổ chức thi lên đai" of a club exam, made by the site on the federation's form from
/// the list as it stands. The club sends it with "Gửi tờ trình & danh sách": the PDF sent keeps the
/// count of that moment, and a later list can be sent again. The signed copy still goes through
/// "Gửi đơn đã ký".
class _ExamRequestBlock extends StatelessWidget {
  final BeltExam exam;
  final bool canSend;

  const _ExamRequestBlock({required this.exam, required this.canSend});

  Future<void> _open(BuildContext context) async {
    final state = AppScope.read(context);
    final request = examRequest(state, exam);
    final fileName = exportFileName(['to trinh to chuc thi len dai', exam.name]);
    // Only the head, from their own account and for the club they work on, may sign it: HLV and
    // trợ giảng share the club's work but not the head's signature.
    final head = canSend && state.isClubHead && state.activeClubId == exam.clubId;
    Uint8List? signature;
    if (head) {
      try {
        signature = await state.repo.mySignature();
      } catch (_) {
        // without it the request is still made, to be signed by hand
      }
    }
    if (!context.mounted) return;
    return showExamRequestPreview(
      context,
      request: request,
      fileName: fileName,
      signed: signature == null ? null : examRequest(state, exam, signature: signature),
      noSignature: head && signature == null,
      send: !canSend
          ? null
          : (pdf, signed) async {
              if (request.rows.isEmpty) throw const AppException('Danh sách dự thi chưa có ai, chưa gửi được tờ trình.');
              await state.sendDocument(
                ClubDocument(
                  clubId: exam.clubId,
                  toFederation: true,
                  kind: DocumentKind.examApplication,
                  examId: exam.id,
                  title: 'Tờ trình tổ chức thi lên đai (bản tự tạo${signed ? ', chữ ký điện tử' : ''}, ${request.rows.length} võ sinh) – ${exam.name}',
                  fileName: '',
                ),
                PickedFile(pdf, '$fileName.pdf', kPdfMime),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Đã gửi tờ trình và danh sách ${request.rows.length} võ sinh cho liên đoàn.'),
                ));
              }
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final count = state.examEntries.where((e) => e.examId == exam.id).length;
    final missing = [
      if ((exam.examTime ?? '').isEmpty) 'giờ thi',
      if ((exam.commune ?? '').isEmpty) 'xã, phường',
      if ((exam.location ?? '').trim().isEmpty) 'địa điểm',
    ];
    return Container(
      key: const ValueKey('exam-request'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: UIColor.page, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Tờ trình tổ chức thi lên đai (tự tạo theo mẫu liên đoàn)', style: AppTextStyle.label),
        const SizedBox(height: 4),
        Text(
          'Danh sách hiện có $count võ sinh. Tờ trình và danh sách đăng ký thi đai lấy số liệu theo danh sách lúc xem hoặc lúc gửi.',
          style: AppTextStyle.small,
        ),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Kỳ thi chưa có ${missing.join(', ')}: tờ trình để dòng chấm. Bổ sung bằng nút "Sửa kỳ thi".',
            key: const ValueKey('exam-request-missing'),
            style: AppTextStyle.small.copyWith(color: UIColor.warning),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: [
          if (canSend)
            AppButton(
              key: const ValueKey('exam-request-open'),
              label: 'Xem & gửi tờ trình',
              icon: Icons.send_rounded,
              onPressed: () => _open(context),
            )
          else
            AppOutlineButton(
              key: const ValueKey('exam-request-open'),
              label: 'Xem tờ trình',
              icon: Icons.description_outlined,
              onPressed: () => _open(context),
            ),
        ]),
      ]),
    );
  }
}

/// Steps 2 and 4: the federation's decisions on an exam, sent by the kế toán (or a master) to the
/// club or to every club. [DocumentKind.examPlan] "Quyết định tổ chức kỳ thi" before the exam,
/// [DocumentKind.examDecision] "Quyết định công nhận kết quả thi" after it. Clubs only read them.
class _FederationDecisionPanel extends StatelessWidget {
  final BeltExam exam;
  final DocumentKind kind;

  const _FederationDecisionPanel({required this.exam, required this.kind});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final plan = kind == DocumentKind.examPlan;
    final docs = state.documents
        .where((d) => d.kind == kind && d.examId == exam.id && (clubId == null || d.clubId == clubId || d.clubId == null))
        .toList();
    final what = plan ? 'quyết định tổ chức kỳ thi' : 'quyết định công nhận kết quả thi';
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          key: ValueKey(plan ? 'exam-plan' : 'exam-decision'),
          title: plan ? '2. Quyết định tổ chức kỳ thi' : '4. Quyết định công nhận kết quả thi',
          note: state.canManageExams
              ? 'Gửi file $what cho ${clubId == null ? 'tất cả câu lạc bộ' : state.clubName(clubId)} (đổi ở thanh phía trên).'
              : plan
                  ? 'Văn phòng Liên đoàn gửi quyết định tổ chức kỳ thi cho câu lạc bộ.'
                  : 'Văn phòng Liên đoàn gửi quyết định công nhận kết quả sau khi chấm; kết quả trên trang này là kết quả liên đoàn công bố.',
        ),
        if (plan && state.canManageExams && exam.judges.isNotEmpty)
          Padding(
            key: const ValueKey('exam-board-summary'),
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Ban giám khảo: ${[for (final j in exam.judges) '${j.role} ${j.name}'].join(' · ')}',
              style: AppTextStyle.small,
            ),
          ),
        if (plan && state.canManageExams && exam.judges.isEmpty && exam.proposedJudges.isNotEmpty)
          Padding(
            key: const ValueKey('exam-proposal-summary'),
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Câu lạc bộ đề xuất: ${[for (final j in exam.proposedJudges) j.line].join('; ')}',
              style: AppTextStyle.small,
            ),
          ),
        if (state.canManageExams) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: plan
                ? Wrap(spacing: 10, runSpacing: 10, children: [
                    // the decision forming the judging board, made by the site from the judges entered
                    AppButton(
                      key: const ValueKey('exam-board-open'),
                      label: exam.judges.isEmpty ? 'Tạo quyết định Ban giám khảo' : 'Ban giám khảo & quyết định',
                      icon: Icons.groups_rounded,
                      onPressed: () => showExamBoardDialog(context, exam),
                    ),
                    UploadDocumentButton(
                      label: 'Gửi quyết định tổ chức',
                      meta: ClubDocument(
                        clubId: clubId,
                        toFederation: false,
                        kind: kind,
                        examId: exam.id,
                        title: 'Quyết định tổ chức kỳ thi – ${exam.name}',
                        fileName: '',
                      ),
                    ),
                  ])
                // the signed copy, or the decision the site builds from the saved results
                : AppButton(
                    key: const ValueKey('exam-send-decision'),
                    label: 'Gửi quyết định công nhận',
                    icon: Icons.upload_file_rounded,
                    onPressed: () => showSendExamDecisionDialog(context, exam, clubId: clubId),
                  ),
          ),
        ],
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Chưa có $what.', style: AppTextStyle.muted),
          )
        else
          for (final d in docs) DocumentTile(doc: d),
      ]),
    );
  }
}

/// Step 3: the result file the club fills in at the exam venue, sent for the kế toán to mark.
/// The club sends it once the federation confirmed the exam, until the deadline the federation
/// chose; afterwards the certificates with QR codes.
class _ResultFilePanel extends StatelessWidget {
  final BeltExam exam;

  const _ResultFilePanel({required this.exam});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final own = !exam.isClubExam || exam.clubId == clubId;
    final docs = state.documents
        .where((d) => d.kind == DocumentKind.examResult && d.examId == exam.id && (clubId == null || d.clubId == clubId))
        .toList();
    final note = switch (exam.status) {
      ExamStatus.proposed => 'Nút "Gửi file kết quả" mở sau khi liên đoàn xác nhận kỳ thi.',
      ExamStatus.rejected => 'Kỳ thi chưa được duyệt.',
      ExamStatus.completed => 'Liên đoàn đã cập nhật kết quả vào hồ sơ thành viên và cấp giấy chứng nhận có mã QR.',
      ExamStatus.confirmed when exam.resultsDue == null => 'Liên đoàn chưa đặt hạn gửi file kết quả.',
      ExamStatus.confirmed when exam.resultsOpen => 'Gửi file kết quả thi trước ${formatDateTime(exam.resultsDue)}.',
      ExamStatus.confirmed => 'Đã hết hạn gửi file kết quả (${formatDateTime(exam.resultsDue)}).',
    };
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          key: const ValueKey('exam-results'),
          title: '3. Kết quả thi đai',
          note: '${state.isClub ? 'Nhập điểm vào "Bảng chấm thi" rồi gửi kèm ảnh bảng giấy đã ký, hoặc chỉ gửi file kết quả, cho Văn phòng Liên đoàn chấm.' : state.canManageExams ? 'File kết quả câu lạc bộ gửi từ nơi thi. Bấm "Chấm kết quả" để chọn kết quả từng võ sinh, lưu và xuất quyết định công nhận.' : 'File kết quả câu lạc bộ gửi từ nơi thi để Văn phòng Liên đoàn chấm kết quả.'}'
              '\n$note',
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (state.canSeeExamMarks(exam) && (exam.status == ExamStatus.confirmed || exam.status == ExamStatus.completed))
            state.canMarkExam(exam)
                ? AppButton(
                    key: const ValueKey('exam-marks'),
                    label: 'Bảng chấm thi',
                    icon: Icons.edit_note_rounded,
                    onPressed: () => showExamMarkSheet(context, exam),
                  )
                : AppOutlineButton(
                    key: const ValueKey('exam-marks'),
                    label: 'Bảng chấm thi',
                    icon: Icons.edit_note_rounded,
                    onPressed: () => showExamMarkSheet(context, exam),
                  ),
          if (state.clubFullAccess && own)
            exam.resultsOpen
                ? UploadDocumentButton(
                    label: 'Gửi file kết quả',
                    meta: ClubDocument(
                      clubId: clubId,
                      toFederation: true,
                      kind: DocumentKind.examResult,
                      examId: exam.id,
                      title: 'Kết quả thi thăng đai – ${exam.name}',
                      fileName: '',
                    ),
                  )
                : const AppButton(label: 'Gửi file kết quả', icon: Icons.upload_file_rounded),
          if (state.canManageExams && exam.status == ExamStatus.confirmed)
            AppButton(
              key: const ValueKey('exam-grade'),
              label: 'Chấm kết quả',
              icon: Icons.fact_check_outlined,
              onPressed: () => showExamGradingDialog(context, exam),
            ),
          if (state.canManageExams && exam.status == ExamStatus.completed)
            AppOutlineButton(
              key: const ValueKey('exam-grade'),
              label: 'Kết quả & in giấy',
              icon: Icons.print_outlined,
              onPressed: () => showExamGradingDialog(context, exam),
            ),
          if (exam.status == ExamStatus.completed && (state.canExport || state.canManageExams || (state.clubFullAccess && own)))
            AppOutlineButton(
              label: 'Giấy chứng nhận (QR)',
              icon: Icons.qr_code_2_rounded,
              onPressed: () => showExamCertificates(context, exam),
            ),
        ]),
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(state.isClub ? 'Chưa gửi file kết quả.' : 'Chưa có file kết quả nào.', style: AppTextStyle.muted),
          )
        else
          for (final d in docs) DocumentTile(doc: d),
      ]),
    );
  }
}
