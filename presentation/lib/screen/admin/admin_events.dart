import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/screen/admin/tournament_accounts.dart';
import 'package:presentation/screen/admin/tournament_overview.dart';
import 'package:presentation/screen/exams/exam_board.dart';
import 'package:presentation/screen/exams/exam_grading.dart';
import 'package:presentation/screen/exams/exam_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Khóa ngay" (deadline = now) or "Mở lại 7 ngày" for a tournament / exam.
class LockButton extends StatelessWidget {
  final bool open;
  final Future<void> Function(DateTime? deadline) onLock;

  const LockButton({super.key, required this.open, required this.onLock});

  @override
  Widget build(BuildContext context) => AppOutlineButton(
        label: open ? 'Khóa ngay' : 'Mở lại 7 ngày',
        icon: open ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
        compact: true,
        danger: open,
        onPressed: () async {
          if (open) {
            final ok = await confirmDialog(
              context,
              title: 'Khóa đăng ký',
              message: 'Khóa đăng ký ngay bây giờ? Câu lạc bộ sẽ không thể thêm, sửa hoặc xóa đăng ký.',
              confirmLabel: 'Khóa',
            );
            if (!ok || !context.mounted) return;
          }
          final now = DateTime.now();
          await runWithFeedback(
            context,
            () => onLock(open ? now : endOfDay(now.add(const Duration(days: 7)))),
            success: open ? 'Đã khóa đăng ký.' : 'Đã mở lại đăng ký trong 7 ngày.',
          );
        },
      );
}

// ------------------------------------------------------------------ registrations

/// The tournament the registration list opens on, among those this account may view: the first one
/// not over yet (by start date) that has registrations, else the first one not over yet, else the latest.
String? currentTournamentId(AppState state, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final seen = [for (final t in state.tournaments) if (state.canViewTournament(t.id)) t];
  if (seen.isEmpty) return null;
  final coming = seen.where((t) => !t.endDate.isBefore(today)).toList()..sort((a, b) => a.startDate.compareTo(b.startDate));
  final busy = {for (final r in state.registrations) r.tournamentId};
  final pick = coming.where((t) => busy.contains(t.id)).firstOrNull ?? coming.firstOrNull;
  if (pick != null) return pick.id;
  seen.sort((a, b) => b.startDate.compareTo(a.startDate));
  return seen.first.id;
}

class RegistrationsAdmin extends StatefulWidget {
  const RegistrationsAdmin({super.key});

  @override
  State<RegistrationsAdmin> createState() => _RegistrationsAdminState();
}

class _RegistrationsAdminState extends State<RegistrationsAdmin> {
  String? _tournamentId;

  /// Set once the user picks in the tournament filter; until then the list opens on the current
  /// tournament, so its overview and exports show at once.
  bool _picked = false;
  String? _clubId;

  Future<void> _delete(Registration r) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa đăng ký',
      message: 'Xóa lượt đăng ký "${r.category}" của ${r.fullName}?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteRegistration(r), success: 'Đã xóa đăng ký.');
  }

  String _categoryText(AppState state, Registration r) => switch (state.tournamentById(r.tournamentId)) {
        _ when r.isCoach => 'Cán bộ: ${r.category}',
        final t? when t.isTeam(r.category) => '${t.categoryLabel(r.category)} · Đội ${r.teamNo ?? 1}',
        final t? => t.categoryLabel(r.category),
        null => r.category,
      };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // followed on every build until the user picks, so data loaded later still counts
    if (!_picked) _tournamentId = currentTournamentId(state);
    // the office also holds the entries of tournaments it only controls the fees of
    final all = state.registrations.where((r) => !state.onlyFeesOf(r.tournamentId)).toList();
    final rows = all
        .where((r) => (_tournamentId == null || r.tournamentId == _tournamentId) && (_clubId == null || r.clubId == _clubId))
        .toList();
    final phone = isPhone(context);
    final tournament = state.tournamentById(_tournamentId);
    return AppPanel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(
              title: 'Danh sách tổng đăng ký (vận động viên và cán bộ đơn vị)',
              note: '${rows.length} / ${all.length} đăng ký',
              trailing: tournament == null ? Text('Chọn một giải để xem tổng quan và xuất danh sách', style: AppTextStyle.small) : null,
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(
                width: phone ? double.infinity : 260,
                child: AppDropdown<String?>(
                  value: _tournamentId,
                  hint: 'Tất cả giải đấu',
                  items: [
                    (null, 'Tất cả giải đấu'),
                    for (final t in state.tournaments)
                      if (state.canViewTournament(t.id)) (t.id, t.name),
                  ],
                  onChanged: (v) => setState(() {
                    _tournamentId = v;
                    _picked = true;
                  }),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 240,
                child: AppDropdown<String?>(
                  value: _clubId,
                  hint: 'Tất cả câu lạc bộ',
                  items: [(null, 'Tất cả câu lạc bộ'), for (final c in state.pickableClubs(keep: _clubId, tournamentId: _tournamentId)) (c.id, c.label)],
                  onChanged: (v) => setState(() => _clubId = v),
                ),
              ),
            ]),
            if (tournament != null) ...[
              const SizedBox(height: 18),
              TournamentOverviewPanel(tournament: tournament, clubId: _clubId),
              if (state.canSeeTournamentAccounts(tournament.id)) ...[
                const SizedBox(height: 18),
                TournamentAccountsSection(tournament: tournament, clubId: _clubId),
              ],
            ],
          ]),
        ),
        const Divider(height: 1, color: UIColor.line),
        if (rows.isEmpty)
          const AppEmptyState(icon: Icons.assignment_outlined, title: 'Chưa có đăng ký phù hợp', message: 'Thử đổi bộ lọc.')
        else
          PagedTable(
            // another filter starts on its first page, without the search
            key: ValueKey('registrations:$_tournamentId:$_clubId'),
            id: 'registrations',
            searchHint: 'Tìm tên, năm sinh, đơn vị, nội dung',
            unit: 'đăng ký',
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            minWidth: 860,
            columnWidths: const {5: FixedColumnWidth(110)},
            columns: const ['Vận động viên', 'Đơn vị', 'Giải đấu', 'Nội dung', 'Ngày đăng ký', 'Thao tác'],
            rows: [
              for (final r in rows)
                (
                  search: '${r.fullName} ${r.birthYear} ${r.gender} ${state.unitName(r.tournamentId, r.clubId)} ${_categoryText(state, r)}',
                  cells: () => [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.fullName, style: AppTextStyle.bodyStrong),
                      Text('${r.birthYear} · ${r.gender}', style: AppTextStyle.small),
                    ]),
                    Text(state.unitName(r.tournamentId, r.clubId)),
                    Text(state.tournamentById(r.tournamentId)?.name ?? 'Giải đấu đã xóa'),
                    Text(_categoryText(state, r)),
                    Text(formatDate(r.createdAt?.toLocal())),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      AppIconButton(
                        icon: Icons.visibility_outlined,
                        tooltip: 'Xem hồ sơ',
                        onPressed: state.athleteById(r.athleteId) == null ? null : () => showAthleteDetail(context, state.athleteById(r.athleteId)!),
                      ),
                      if (state.canManageTournament(r.tournamentId))
                        AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa đăng ký', onPressed: () => _delete(r)),
                    ]),
                  ],
                ),
            ],
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ belt exams

/// "Xác nhận kỳ thi thăng đai": clubs open exams; the federation confirms them with the
/// last day for the result file, marks results, then updates member profiles.
class ExamsAdmin extends StatefulWidget {
  const ExamsAdmin({super.key});

  @override
  State<ExamsAdmin> createState() => _ExamsAdminState();
}

class _ExamsAdminState extends State<ExamsAdmin> {
  ExamStatus? _filter;
  bool _filterSet = false;

  Future<void> _delete(BeltExam e) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa kỳ thi',
      message: 'Xóa ${e.name}? Danh sách dự thi của kỳ thi này cũng bị xóa.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteBeltExam(e.id!), success: 'Đã xóa kỳ thi.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = [...state.beltExams]..sort((a, b) => b.examDate.compareTo(a.examDate));
    int count(ExamStatus s) => all.where((e) => e.status == s).length;
    if (!_filterSet && count(ExamStatus.proposed) > 0) _filter = ExamStatus.proposed;
    final exams = _filter == null ? all : all.where((e) => e.status == _filter).toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Xác nhận kỳ thi thăng đai',
          note: 'Câu lạc bộ mở kỳ thi, lập danh sách và gửi đơn có chữ ký. Liên đoàn xác nhận kỳ thi và chọn ngày kết thúc gửi '
              'file kết quả. Sau kỳ thi, câu lạc bộ gửi file kết quả; bấm "Chấm kết quả" để chọn kết quả từng võ sinh, lưu, '
              'xuất quyết định công nhận kết quả, gửi bản đã ký cho đơn vị tổ chức và cập nhật thành tích vào hồ sơ. '
              'Câu lạc bộ gửi tờ trình bản giấy thì bấm "Tạo kỳ thi" và chọn câu lạc bộ đó.',
          trailing: state.canManageExams
              ? AppButton(
                  key: const ValueKey('exam-create'),
                  label: 'Tạo kỳ thi',
                  icon: Icons.add_rounded,
                  onPressed: () => showExamFormDialog(context),
                )
              : null,
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<ExamStatus?>(
            segments: [
              ButtonSegment(value: ExamStatus.proposed, label: Text('Chờ xác nhận (${count(ExamStatus.proposed)})')),
              ButtonSegment(value: ExamStatus.confirmed, label: Text('Đã xác nhận (${count(ExamStatus.confirmed)})')),
              ButtonSegment(value: ExamStatus.completed, label: Text('Đã có kết quả (${count(ExamStatus.completed)})')),
              ButtonSegment(value: ExamStatus.rejected, label: Text('Không duyệt (${count(ExamStatus.rejected)})')),
              ButtonSegment(value: null, label: Text('Tất cả (${all.length})')),
            ],
            selected: {_filter},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _filter = v.first;
              _filterSet = true;
            }),
          ),
        ),
        const SizedBox(height: 6),
        if (exams.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 14), child: Text('Không có kỳ thi nào.', style: AppTextStyle.muted))
        else
          for (final e in exams) _examRow(state, e),
      ]),
    );
  }

  Widget _examRow(AppState state, BeltExam e) {
    final entries = state.examEntries.where((x) => x.examId == e.id).toList();
    final passed = entries.where((x) => x.result.passes).length;
    final pending = entries.where((x) => x.result == ExamResult.pending).length;
    // Thủ khoa first, then Á khoa.
    final honors = entries.where((x) => x.result.isHonor).toList()..sort((a, b) => a.result.index.compareTo(b.result.index));
    final clubs = entries.map((x) => x.clubId).toSet().length;
    final applications = state.documents.where((d) => d.examId == e.id && d.kind == DocumentKind.examApplication).length;
    final resultFiles = state.documents.where((d) => d.examId == e.id && d.kind == DocumentKind.examResult).length;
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
                '${entries.length} thí sinh · $clubs CLB · $passed đạt · $pending chờ kết quả · '
                '$applications đơn · $resultFiles file kết quả',
                style: AppTextStyle.small,
              ),
              if (honors.isNotEmpty)
                Text(
                  honors.map((x) => '${x.result.label}: ${x.fullName} (${state.clubName(x.clubId)})').join(' · '),
                  style: AppTextStyle.small.copyWith(color: UIColor.warning),
                ),
              if (e.status == ExamStatus.confirmed || e.status == ExamStatus.completed)
                Builder(builder: (context) {
                  final ids = {for (final x in entries) x.clubId};
                  final paid = ids.where((c) => state.feeConfirmed(FeeKind.exam, e.id, c)).length;
                  return Text(
                    'Lệ phí thăng đai: $paid/${ids.length} CLB đã xác nhận',
                    style: AppTextStyle.small.copyWith(color: paid < ids.length ? UIColor.redText : UIColor.success),
                  );
                }),
              if (e.resultsDue != null && e.status == ExamStatus.confirmed)
                Text(
                  'Hạn gửi file kết quả: ${formatDateTime(e.resultsDue)}${e.resultsOpen ? '' : ' (đã hết hạn)'}',
                  style: AppTextStyle.small.copyWith(color: e.resultsOpen ? UIColor.textBody : UIColor.redText),
                ),
              if (e.judges.isEmpty && e.proposedJudges.isNotEmpty)
                Text(
                  'CLB đề xuất Ban giám khảo: ${[for (final j in e.proposedJudges) j.line].join('; ')}',
                  key: ValueKey('exam-proposal:${e.id}'),
                  style: AppTextStyle.small,
                ),
              if (e.note != null) Text('Ghi chú của CLB: ${e.note}', style: AppTextStyle.small),
              if (e.adminNote != null) Text('Liên đoàn ghi chú: ${e.adminNote}', style: AppTextStyle.small),
            ]),
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (state.canManageExams && (e.status == ExamStatus.proposed || e.status == ExamStatus.rejected))
              AppButton(label: 'Xác nhận kỳ thi', icon: Icons.verified_outlined, onPressed: () => showConfirmExamDialog(context, e)),
            if (state.canManageExams && e.status == ExamStatus.proposed)
              AppOutlineButton(label: 'Không duyệt', compact: true, danger: true, onPressed: () => rejectExam(context, e)),
            if (e.status == ExamStatus.confirmed && state.canManageExams)
              AppButton(
                key: ValueKey('exam-grade:${e.id}'),
                label: 'Chấm kết quả',
                icon: Icons.fact_check_outlined,
                onPressed: () => showExamGradingDialog(context, e),
              )
            else
              AppOutlineButton(
                label: 'Danh sách',
                icon: Icons.fact_check_outlined,
                compact: true,
                onPressed: () => state.openExam(e.id!),
              ),
            if (e.status == ExamStatus.completed && state.canManageExams)
              AppOutlineButton(
                key: ValueKey('exam-grade:${e.id}'),
                label: 'Kết quả & in giấy',
                icon: Icons.print_outlined,
                compact: true,
                onPressed: () => showExamGradingDialog(context, e),
              ),
            // the decision forming the judging board, before or after the exam is confirmed
            if (state.canManageExams && e.status != ExamStatus.rejected)
              AppOutlineButton(
                key: ValueKey('exam-board:${e.id}'),
                label: e.judges.isEmpty ? 'QĐ Ban giám khảo' : 'Ban giám khảo (${e.judges.length})',
                icon: Icons.groups_rounded,
                compact: true,
                onPressed: () => showExamBoardDialog(context, e),
              ),
            if (e.status == ExamStatus.confirmed || e.status == ExamStatus.completed)
              AppOutlineButton(
                label: 'Lệ phí thăng đai',
                icon: Icons.payments_outlined,
                compact: true,
                onPressed: () => showDialog(context: context, builder: (_) => ExamFeesDialog(examId: e.id!)),
              ),
            if (state.canManageExams && e.status == ExamStatus.confirmed) ...[
              AppOutlineButton(
                label: 'Hạn gửi kết quả',
                icon: Icons.event_outlined,
                compact: true,
                onPressed: () => showConfirmExamDialog(context, e),
              ),
            ],
            if (e.status == ExamStatus.completed)
              AppOutlineButton(
                label: 'Giấy chứng nhận (QR)',
                icon: Icons.qr_code_2_rounded,
                compact: true,
                onPressed: () => showExamCertificates(context, e),
              ),
            if (state.canManageExams && e.status != ExamStatus.completed)
              AppOutlineButton(label: 'Sửa', compact: true, onPressed: () => showExamFormDialog(context, exam: e)),
            if (state.canManageExams) AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => _delete(e)),
          ]),
        ],
      ),
    );
  }
}

/// Belt-exam fees per club: kế toán confirms full payment, then the belt certificates'
/// QR codes of that club become valid.
class ExamFeesDialog extends StatelessWidget {
  final String examId;

  const ExamFeesDialog({super.key, required this.examId});

  Future<void> _toggle(BuildContext context, BeltExam e, String clubId, bool paid) async {
    final state = AppScope.read(context);
    final club = state.clubName(clubId);
    final ok = await confirmDialog(
      context,
      title: paid ? 'Hủy xác nhận lệ phí' : 'Xác nhận lệ phí thăng đai',
      message: paid
          ? 'Hủy xác nhận lệ phí thi thăng đai của $club? Mã QR trên giấy chứng nhận đai của đơn vị sẽ báo chưa hợp lệ.'
          : '$club đã nộp đủ ${formatVnd(state.examFeeOf(e, clubId))} lệ phí thi thăng đai ${e.name}? Mã QR trên giấy chứng nhận đai của đơn vị sẽ hợp lệ.',
      confirmLabel: paid ? 'Hủy xác nhận' : 'Xác nhận',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(
      context,
      () => paid
          ? state.cancelFee(FeeKind.exam, e.id!, clubId)
          : state.confirmFee(FeeKind.exam, e.id!, clubId, amount: state.examFeeOf(e, clubId)),
      success: paid ? 'Đã hủy xác nhận lệ phí của $club.' : 'Đã xác nhận lệ phí của $club.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = state.examById(examId);
    if (e == null) return AppDialog(title: 'Lệ phí thăng đai', body: Text('Không tìm thấy kỳ thi.', style: AppTextStyle.muted));
    final entries = state.examEntries.where((x) => x.examId == e.id).toList();
    final clubs = {for (final x in entries) x.clubId}.toList()..sort((a, b) => compareVi(state.clubName(a), state.clubName(b)));
    final canConfirm = state.canConfirmExamFees;
    return AppDialog(
      title: 'Lệ phí thi thăng đai',
      subtitle: '${e.name} · ngày thi ${formatDate(e.examDate)}',
      maxWidth: 940,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Mã QR trên giấy chứng nhận thăng đai chỉ hợp lệ sau khi Văn phòng Liên đoàn xác nhận câu lạc bộ đã nộp đủ lệ phí thi.'
          '${canConfirm ? '' : ' Chế độ chỉ xem.'}',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        const PaymentAccountBar(tournamentId: null),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Lệ phí: ${formatVnd(e.entryFee)} / thí sinh', style: AppTextStyle.bodyStrong),
          if (canConfirm)
            AppOutlineButton(
              key: const ValueKey('exam-fee-edit'),
              label: 'Đổi mức lệ phí',
              icon: Icons.edit_outlined,
              compact: true,
              onPressed: () => showExamEntryFeeDialog(context, e),
            ),
        ]),
        const SizedBox(height: 10),
        if (clubs.isEmpty)
          Text('Kỳ thi chưa có thí sinh.', style: AppTextStyle.muted)
        else
          AppTable(
            minWidth: 860,
            columnWidths: const {0: FlexColumnWidth(5), 1: FlexColumnWidth(2), 2: FlexColumnWidth(2), 3: FlexColumnWidth(3), 4: FlexColumnWidth(7)},
            columns: const ['Câu lạc bộ', 'Thí sinh', 'Đạt', 'Lệ phí', 'Trạng thái'],
            rows: [
              for (final c in clubs)
                [
                  Text(state.clubName(c), style: AppTextStyle.bodyStrong),
                  Text('${entries.where((x) => x.clubId == c).length}'),
                  Text('${entries.where((x) => x.clubId == c && x.result.passes).length}'),
                  Text(formatVnd(state.examFeeOf(e, c)), style: AppTextStyle.bodyStrong),
                  Builder(builder: (context) {
                    final paid = state.feeConfirmed(FeeKind.exam, e.id, c);
                    if (!canConfirm) return AppPill(paid ? 'Đã nộp đủ' : 'Chưa xác nhận', red: !paid);
                    return FeeStatusCell(
                      payment: FeePayment.exam(state, e, c),
                      paid: paid,
                      onToggle: (confirm) => _toggle(context, e, c, !confirm),
                    );
                  }),
                ],
            ],
          ),
        if (clubs.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Tổng cộng: ${formatVnd(entries.length * e.entryFee)} · đã xác nhận '
            '${clubs.where((c) => state.feeConfirmed(FeeKind.exam, e.id, c)).length}/${clubs.length} câu lạc bộ.',
            style: AppTextStyle.bodyStrong,
          ),
        ],
      ]),
    );
  }
}
