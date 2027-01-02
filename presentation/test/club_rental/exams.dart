// "Thi lên đai": the club's own belt exams. Candidates from the profiles, the fee, the marks, then
// closing the results gives the new belts and the certificates with their QR codes.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/tuition_sheet.dart' show parseAmount;
import 'package:presentation/screen/exams/exam_groups.dart';
import 'package:presentation/screen/exams/exam_judging.dart' show ExamJudgeLinksDialog;
import 'package:presentation/screen/exams/exam_result_screen.dart';
import 'package:presentation/screen/exams/exams_page.dart' show ResultPill;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

import 'store.dart';
import 'verify.dart' show showCertificateQr;

/// Levels offered: colour belts up to the first black belt.
List<String> _targets(String? current) =>
    [for (final b in kBeltRanks.take(8)) if (beltIndex(b) > beltIndex(current ?? kBeltRanks.first)) b];

/// Training sessions attended in the 60 days before the exam.
int _sessions(ClubBook book, String athleteId, DateTime until) {
  final from = until.subtract(const Duration(days: 60));
  return book.marks.where((m) => m.athleteId == athleteId && m.mark == AttendanceMark.present && m.day.isAfter(from) && !m.day.isAfter(until)).length;
}

class ExamsView extends StatefulWidget {
  /// The exam shown, or the list. [onOpen] asks for another one: each is a page of the browser's history.
  final String? open;
  final ValueChanged<String?> onOpen;

  const ExamsView({super.key, required this.open, required this.onOpen});

  @override
  State<ExamsView> createState() => _ExamsViewState();
}

class _ExamsViewState extends State<ExamsView> {
  ClubBook? _book;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    state.loadClubBook(state.activeClubId!).then((b) {
      if (mounted) setState(() => _book = b);
    });
  }

  Future<void> _edit([BeltExam? exam]) async {
    final id = await showDialog<String>(context: context, builder: (_) => _ExamDialog(exam: exam));
    if (id != null && mounted && id != widget.open) widget.onOpen(id);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    // the address may name an exam of another club of the account
    final exam = state.clubExams.where((e) => e.id == widget.open).firstOrNull;
    if (exam != null) {
      return _ExamDetail(key: ValueKey(exam.id), exam: exam, book: _book, onBack: () => widget.onOpen(null), onEdit: () => _edit(exam));
    }
    return PageBody(children: [
      AppPageHeader(
        eyebrow: kProductName,
        title: 'Thi lên đai',
        subtitle: 'Lập danh sách, thu lệ phí, chấm điểm. Chốt kết quả thì hồ sơ lên đai và có giấy chứng nhận mã QR.',
        trailing: state.canEdit
            ? AppButton(key: const ValueKey('exam-new'), label: 'Mở kỳ thi', icon: Icons.add_rounded, onPressed: _edit)
            : null,
      ),
      const SizedBox(height: 20),
      if (state.clubExams.isEmpty)
        const AppPanel(child: AppEmptyState(icon: Icons.military_tech_outlined, title: 'Chưa có kỳ thi', message: 'Bấm "Mở kỳ thi" để bắt đầu.')),
      for (final e in state.clubExams)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _ExamCard(exam: e, onOpen: () => widget.onOpen(e.id)),
        ),
    ]);
  }
}

class _ExamCard extends StatelessWidget {
  final BeltExam exam;
  final VoidCallback onOpen;

  const _ExamCard({required this.exam, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final list = state.candidatesOf(exam);
    final closed = exam.status == ExamStatus.completed;
    final passed = list.where((e) => e.result.passes).length;
    final owing = list.where((e) => state.owesFee(exam, e)).length;
    return AppPanel(
      child: Wrap(spacing: 16, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(exam.name, style: AppTextStyle.h2),
              AppPill(closed ? 'Đã chốt kết quả' : 'Đang mở', red: !closed),
            ]),
            const SizedBox(height: 6),
            Text([formatDate(exam.examDate), ?exam.location].join(' · '), style: AppTextStyle.body),
            Text(
              '${list.length} thí sinh · $passed đạt${owing > 0 ? ' · $owing em chưa đóng lệ phí' : ''}',
              style: AppTextStyle.small,
            ),
          ]),
        ),
        AppOutlineButton(key: ValueKey('exam-open:${exam.id}'), label: 'Mở danh sách', icon: Icons.arrow_forward_rounded, onPressed: onOpen),
      ]),
    );
  }
}

enum _Filter {
  all('Tất cả'),
  owing('Chưa đóng lệ phí'),
  ungraded('Chưa chấm');

  final String label;

  const _Filter(this.label);
}

class _ExamDetail extends StatefulWidget {
  final BeltExam exam;
  final ClubBook? book;
  final VoidCallback onBack;
  final VoidCallback onEdit;

  const _ExamDetail({super.key, required this.exam, required this.book, required this.onBack, required this.onEdit});

  @override
  State<_ExamDetail> createState() => _ExamDetailState();
}

class _ExamDetailState extends State<_ExamDetail> {
  _Filter _filter = _Filter.all;

  Future<void> _close(RentalState state, List<BeltExamEntry> list) async {
    final onlyPaid = await showDialog<bool>(context: context, builder: (_) => _CloseDialog(exam: widget.exam, list: list));
    if (onlyPaid == null || !mounted) return;
    await runWithFeedback(
      context,
      () => state.closeExam(widget.exam, onlyPaid: onlyPaid),
      success: 'Đã chốt kết quả: hồ sơ đã lên đai, giấy chứng nhận đã có mã QR.',
    );
  }

  Future<void> _pull(RentalState state) async {
    final ok = await confirmDialog(
      context,
      title: 'Lấy điểm giám khảo',
      message: 'Điểm mỗi em là trung bình các giám khảo đã chấm, thay điểm đang có trong danh sách. Kết quả tính lại theo điểm mới, bạn vẫn đổi được.',
      confirmLabel: 'Lấy điểm',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    var n = 0;
    if (!await runWithFeedback(context, () async => n = await state.pullJudgeMarks(widget.exam))) return;
    messenger.showSnackBar(SnackBar(content: Text(n == 0 ? 'Giám khảo chưa chấm em nào.' : 'Đã lấy điểm của $n em.')));
  }

  Future<void> _reopen(RentalState state) async {
    final ok = await confirmDialog(
      context,
      title: 'Mở lại kỳ thi',
      message: 'Các giấy chứng nhận của kỳ thi bị thu hồi và cấp đai trở về như trước khi thi. Chốt lại thì giấy có mã QR mới.',
      confirmLabel: 'Mở lại',
    );
    if (ok && mounted) await runWithFeedback(context, () => state.reopenExam(widget.exam), success: 'Đã mở lại kỳ thi.');
  }

  Future<void> _delete(RentalState state) async {
    final ok = await confirmDialog(context, title: 'Xóa kỳ thi', message: 'Xóa "${widget.exam.name}" cùng danh sách thí sinh, điểm và lệ phí đã ghi?');
    if (!ok || !mounted) return;
    if (await runWithFeedback(context, () => state.removeExam(widget.exam), success: 'Đã xóa kỳ thi.')) widget.onBack();
  }

  /// The results on the big screen; goes on while this exam stays open.
  ExamProjector? _projector;

  /// Candidates the judges still mark or are split on.
  Set<String> _held = const {};

  @override
  void dispose() {
    _projector?.dispose();
    super.dispose();
  }

  Future<void> _project(RentalState state, {required bool canEdit}) {
    final exam = widget.exam;
    BeltExamEntry? entry(String id) => state.candidatesOf(exam).where((e) => e.id == id).firstOrNull;
    final projector = _projector ??= ExamProjector(
      state: state,
      exam: exam,
      entries: () => state.candidatesOf(exam),
      groups: () => state.groupsOf(exam),
      resultOf: (id) => entry(id)?.result ?? ExamResult.pending,
      readyOf: (id) {
        final e = entry(id);
        return e != null && e.result != ExamResult.pending && (!_held.contains(id) || state.marksOf(e).marks.isEmpty);
      },
      pull: canEdit ? () async => _held = await state.pullFinished(exam) : null,
    );
    return showDialog<void>(
      context: context,
      builder: (_) => ExamResultControl(
        projector: projector,
        averageOf: (id) => entry(id) == null ? null : state.marksOf(entry(id)!).average,
        onHonor: canEdit ? (id, honor) => state.setResult(entry(id)!, honor ?? ExamResult.passed) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final exam = widget.exam;
    final groups = state.groupsOf(exam);
    // in calling order once there are groups
    final list = groups.isEmpty ? state.candidatesOf(exam) : [for (final (_, e) in examCallOrder(groups, state.candidatesOf(exam))) e];
    final closed = exam.status == ExamStatus.completed;
    final canEdit = state.canEdit && !closed;
    final graded = list.where((e) => e.result != ExamResult.pending).length;
    final owing = [for (final e in list) if (state.owesFee(exam, e)) e];
    final total = list.fold(0, (sum, e) => sum + state.feeOf(exam, e));
    final missing = owing.fold(0, (sum, e) => sum + state.feeOf(exam, e));
    final shown = [
      for (final e in list)
        if (switch (_filter) { _Filter.all => true, _Filter.owing => owing.contains(e), _Filter.ungraded => e.result == ExamResult.pending }) e,
    ];
    return PageBody(children: [
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlineButton(key: const ValueKey('exam-back'), label: 'Các kỳ thi', icon: Icons.arrow_back_rounded, compact: true, onPressed: widget.onBack),
      ),
      const SizedBox(height: 14),
      AppPageHeader(eyebrow: 'Thi lên đai', title: exam.name, subtitle: [formatDate(exam.examDate), ?exam.location].join(' · ')),
      const SizedBox(height: 18),
      AppStatRow(stats: [
        AppStatCard(label: 'Đã chấm', value: '$graded/${list.length}', icon: Icons.fact_check_outlined),
        AppStatCard(label: 'Đạt', value: '${list.where((e) => e.result.passes).length}', icon: Icons.military_tech_outlined),
        if (total > 0) AppStatCard(label: 'Đã đóng lệ phí', value: '${list.length - owing.length}/${list.length}', icon: Icons.payments_outlined, red: missing > 0),
      ]),
      if (total > 0) ...[
        const SizedBox(height: 12),
        AppNotice(missing == 0
            ? 'Đã thu đủ lệ phí: ${formatVnd(total)}.'
            : 'Lệ phí đã thu ${formatVnd(total - missing)}. Còn ${owing.length} em chưa đóng, tổng ${formatVnd(missing)}; các em vẫn chấm thi bình thường.'),
      ],
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (canEdit) ...[
              AppButton(
                key: const ValueKey('exam-add'),
                label: 'Chọn thí sinh',
                icon: Icons.person_add_alt_1_outlined,
                onPressed: () => showDialog<void>(context: context, builder: (_) => _PickDialog(exam: exam, book: widget.book)),
              ),
              AppButton(
                key: const ValueKey('exam-close'),
                label: 'Chốt kết quả',
                icon: Icons.verified_outlined,
                onPressed: graded == 0 ? null : () => _close(state, list),
              ),
              if (list.isNotEmpty) ...[
                AppOutlineButton(
                  key: const ValueKey('exam-groups'),
                  label: 'Chia nhóm thi',
                  icon: Icons.groups_2_outlined,
                  onPressed: () async {
                    await showExamGroups(context, exam, state.candidatesOf(exam));
                    if (mounted) setState(() {});
                  },
                ),
                AppOutlineButton(
                  key: const ValueKey('exam-judges'),
                  label: 'Link cho giám khảo',
                  icon: Icons.qr_code_2_rounded,
                  onPressed: () => showDialog<void>(context: context, builder: (_) => ExamJudgeLinksDialog(exam: exam)),
                ),
                AppOutlineButton(
                  key: const ValueKey('exam-pull'),
                  label: 'Lấy điểm giám khảo',
                  icon: Icons.download_rounded,
                  onPressed: () => _pull(state),
                ),
              ],
              AppOutlineButton(key: const ValueKey('exam-edit'), label: 'Sửa kỳ thi', icon: Icons.edit_outlined, onPressed: widget.onEdit),
              AppOutlineButton(label: 'Xóa', icon: Icons.delete_outline_rounded, danger: true, onPressed: () => _delete(state)),
            ],
            if (list.isNotEmpty && state.canEdit)
              AppOutlineButton(
                key: const ValueKey('exam-project'),
                label: groups.isEmpty ? 'Chiếu kết quả (chia nhóm trước)' : 'Chiếu kết quả',
                icon: Icons.connected_tv_outlined,
                onPressed: groups.isEmpty ? null : () => _project(state, canEdit: canEdit),
              ),
            if (closed && state.canEdit)
              AppOutlineButton(key: const ValueKey('exam-reopen'), label: 'Mở lại', icon: Icons.lock_open_rounded, onPressed: () => _reopen(state)),
            if (list.isNotEmpty) ExportButtons(table: () => _examTable(state, exam, list), fileName: exportFileName(['thi len dai', exam.name])),
          ]),
          if (canEdit && list.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Bản chạy thử: link chấm thi chỉ mở được trên trình duyệt này.', style: AppTextStyle.small),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in _Filter.values)
              if (f != _Filter.owing || total > 0)
                ChoiceChip(
                  key: ValueKey('exam-filter:${f.name}'),
                  label: Text(f.label),
                  selected: f == _filter,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _filter = f),
                ),
          ]),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(list.isEmpty ? 'Chưa có thí sinh. Bấm "Chọn thí sinh" để lấy từ hồ sơ.' : 'Không còn em nào ở mục này.', style: AppTextStyle.muted),
            )
          else
            PagedItems<BeltExamEntry>(
              key: ValueKey('exam-list:${_filter.name}'),
              id: 'exam-candidates',
              unit: 'thí sinh',
              searchHint: 'Tìm theo tên',
              perPage: 20,
              items: shown,
              searchOf: (e) => e.fullName,
              builder: (page) => Column(children: [for (final e in page) _Candidate(exam: exam, entry: e, groups: groups, canEdit: canEdit, closed: closed)]),
            ),
        ]),
      ),
    ]);
  }
}

class _Candidate extends StatelessWidget {
  final BeltExam exam;
  final BeltExamEntry entry;
  final ExamGrouping groups;
  final bool canEdit;
  final bool closed;

  const _Candidate({required this.exam, required this.entry, required this.groups, required this.canEdit, required this.closed});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final e = entry;
    final fee = state.feeOf(exam, e);
    final paid = state.paidOn(e) != null;
    final marks = state.marksOf(e).summary;
    final certificate = state.certificateOf(e);
    final group = groups.groupOf(e.id);
    bool on(ExamResult r) => r == ExamResult.passed ? e.result.passes : e.result == r;
    Widget verdict(ExamResult r) => ChoiceChip(
          key: ValueKey('result:${e.id}:${r.name}'),
          label: Text(on(r) ? e.result.label : r.label),
          selected: on(r),
          showCheckmark: false,
          selectedColor: r.passes ? UIColor.successSoft : UIColor.redSoft,
          backgroundColor: UIColor.white,
          side: BorderSide(color: on(r) ? (r.passes ? UIColor.success : UIColor.red) : UIColor.line),
          labelStyle: AppTextStyle.label.copyWith(color: on(r) ? (r.passes ? UIColor.success : UIColor.redText) : UIColor.ink),
          // a second tap takes the result back
          onSelected: (_) => runWithFeedback(context, () => state.setResult(e, e.result == r ? ExamResult.pending : r)),
        );
    return Container(
      key: ValueKey('candidate:${e.id}'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Wrap(spacing: 14, runSpacing: 10, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220, maxWidth: 380),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e.fullName} (${e.birthYear})', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 3),
            Text('${e.currentBelt ?? 'Chưa có đai'}, thi lên ${e.targetBelt}', style: AppTextStyle.body),
            if (group != null) Text('${examGroupLabel(groups, group)} · Số báo danh ${groups.numberOf(e.id)}', style: AppTextStyle.small),
            if (marks.isNotEmpty) Text(marks, style: AppTextStyle.small),
          ]),
        ),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (canEdit) ...[
            verdict(ExamResult.passed),
            verdict(ExamResult.failed),
            AppOutlineButton(
              key: ValueKey('marks:${e.id}'),
              label: 'Điểm',
              icon: Icons.edit_note_rounded,
              compact: true,
              onPressed: () => showDialog<void>(context: context, builder: (_) => _MarksDialog(entry: e)),
            ),
          ] else
            ResultPill(e.result),
          if (fee == 0 && exam.entryFee > 0 && !state.canEdit)
            const AppPill('Miễn lệ phí')
          else if (exam.entryFee > 0 || fee > 0)
            AppOutlineButton(
              key: ValueKey('fee:${e.id}'),
              label: fee == 0 ? 'Miễn lệ phí' : paid ? 'Đã đóng ${formatVnd(fee)}' : 'Chưa đóng ${formatVnd(fee)}',
              icon: fee == 0 || paid ? Icons.check_circle_outline_rounded : Icons.qr_code_rounded,
              danger: fee > 0 && !paid,
              compact: true,
              onPressed: state.canEdit ? () => showDialog<void>(context: context, builder: (_) => _FeeDialog(exam: exam, entry: e)) : null,
            ),
          if (canEdit)
            IconButton(
              tooltip: 'Bỏ khỏi danh sách',
              icon: const Icon(Icons.close_rounded, size: 19, color: UIColor.textMuted),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Bỏ thí sinh', message: 'Bỏ ${e.fullName} khỏi danh sách thi? Điểm và lệ phí đã ghi cho em này cũng bị xóa.', confirmLabel: 'Bỏ');
                if (ok && context.mounted) await runWithFeedback(context, () => state.removeCandidate(e));
              },
            ),
          if (certificate != null)
            AppOutlineButton(
              key: ValueKey('exam-cert:${e.id}'),
              label: 'Mã QR giấy',
              icon: Icons.qr_code_2_rounded,
              compact: true,
              onPressed: () => showCertificateQr(context, certificate),
            )
          else if (closed && e.result.passes && state.canEdit)
            AppButton(
              key: ValueKey('exam-award:${e.id}'),
              label: 'Lên đai & cấp giấy',
              onPressed: () => runWithFeedback(context, () => state.awardPassed(exam, e), success: 'Đã cấp giấy chứng nhận cho ${e.fullName}.'),
            ),
        ]),
      ]),
    );
  }
}

/// Name, day, place and fee of an exam. Closes with the exam's id.
class _ExamDialog extends StatefulWidget {
  final BeltExam? exam;

  const _ExamDialog({this.exam});

  @override
  State<_ExamDialog> createState() => _ExamDialogState();
}

class _ExamDialogState extends State<_ExamDialog> {
  late final _name = TextEditingController(text: widget.exam?.name);
  late final _date = TextEditingController(text: formatDate(widget.exam?.examDate ?? DateTime.now()));
  late final _place = TextEditingController(text: widget.exam?.location);
  late final _fee = TextEditingController(text: '${widget.exam?.entryFee ?? 150000}');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _date, _place, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final day = parseDate(_date.text);
    final fee = _fee.text.trim().isEmpty ? 0 : parseAmount(_fee.text);
    if (_name.text.trim().isEmpty || day == null || fee == null) {
      return setState(() => _error = _name.text.trim().isEmpty
          ? 'Nhập tên kỳ thi.'
          : day == null
              ? 'Nhập ngày thi theo dạng ngày/tháng/năm.'
              : 'Nhập lệ phí bằng số, ví dụ 150000. Không thu thì để 0.');
    }
    setState(() => _busy = true);
    try {
      final place = _place.text.trim();
      final id = await (AppScope.read(context) as RentalState)
          .saveExam(id: widget.exam?.id, name: _name.text.trim(), day: day, place: place.isEmpty ? null : place, fee: fee);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.exam == null ? 'Mở kỳ thi' : 'Sửa kỳ thi',
        maxWidth: 520,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(key: const ValueKey('exam-name'), label: 'Tên kỳ thi *', controller: _name, hint: 'VD: Kỳ thi lên đai quý I', maxLength: 120),
          const SizedBox(height: 12),
          DateField(label: 'Ngày thi', controller: _date, required: true),
          const SizedBox(height: 12),
          AppTextField(label: 'Địa điểm', controller: _place, maxLength: 160),
          const SizedBox(height: 12),
          AppTextField(key: const ValueKey('exam-fee'), label: 'Lệ phí mỗi em (đồng)', controller: _fee, keyboardType: TextInputType.number, maxLength: 13),
          const SizedBox(height: 6),
          Text('Không thu lệ phí thì để 0. Em nào giảm hoặc miễn thì sửa riêng trong danh sách.', style: AppTextStyle.small),
          if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        ]),
        actions: [AppButton(key: const ValueKey('exam-save'), label: 'Lưu', onPressed: _busy ? null : _save)],
      );
}

/// Members to enter, each with the next belt suggested and the sessions attended lately.
class _PickDialog extends StatefulWidget {
  final BeltExam exam;
  final ClubBook? book;

  const _PickDialog({required this.exam, required this.book});

  @override
  State<_PickDialog> createState() => _PickDialogState();
}

class _PickDialogState extends State<_PickDialog> {
  /// Target belt by athlete id.
  final _picked = <String, String>{};
  final _search = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _save(List<Athlete> free) async {
    setState(() => _busy = true);
    try {
      await (AppScope.read(context) as RentalState)
          .addCandidates(widget.exam, {for (final a in free) a: ?_picked[a.id]});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final entered = {for (final e in state.candidatesOf(widget.exam)) e.athleteId};
    final free = [
      for (final a in state.visibleAthletes)
        if (a.position == MemberPosition.student && !entered.contains(a.id) && _targets(a.beltRank).isNotEmpty) a,
    ]..sort((a, b) => compareVi(a.fullName, b.fullName));
    final shown = [for (final a in free) if (searchMatches(a.fullName, _search.text)) a];
    final book = widget.book;
    return AppDialog(
      title: 'Chọn thí sinh từ hồ sơ',
      subtitle: 'Cấp đai kế tiếp được gợi ý sẵn, đổi được từng em.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(controller: _search, hint: 'Tìm theo tên', prefixIcon: Icons.search_rounded, onChanged: (_) => setState(() {})),
        const SizedBox(height: 8),
        if (shown.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('Không còn võ sinh phù hợp.', style: AppTextStyle.muted)),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: shown.length,
            itemBuilder: (context, i) {
              final a = shown[i];
              final target = _picked[a.id];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  CheckboxListTile(
                    key: ValueKey('pick:${a.id}'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value: target != null,
                    title: Text('${a.fullName} (${a.birthYear})', style: AppTextStyle.bodyStrong),
                    subtitle: Text(
                      [a.beltRank ?? 'Chưa có đai', if (book != null) 'tập ${_sessions(book, a.id!, widget.exam.examDate)} buổi trong 60 ngày'].join(' · '),
                      style: AppTextStyle.small,
                    ),
                    onChanged: (v) => setState(() => v ?? false ? _picked[a.id!] = _targets(a.beltRank).first : _picked.remove(a.id)),
                  ),
                  if (target != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 44, bottom: 4),
                      child: AppDropdown<String>(
                        value: target,
                        items: [for (final b in _targets(a.beltRank)) (b, 'Thi lên $b')],
                        onChanged: (b) => setState(() => _picked[a.id!] = b!),
                      ),
                    ),
                ]),
              );
            },
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppButton(
          key: const ValueKey('pick-save'),
          label: 'Thêm ${_picked.length} em',
          onPressed: _busy || _picked.isEmpty ? null : () => _save(free),
        ),
      ],
    );
  }
}

/// One candidate's fee: reduced or free, its QR code to the club's own account, and "Đã đóng".
class _FeeDialog extends StatefulWidget {
  final BeltExam exam;
  final BeltExamEntry entry;

  const _FeeDialog({required this.exam, required this.entry});

  @override
  State<_FeeDialog> createState() => _FeeDialogState();
}

class _FeeDialogState extends State<_FeeDialog> {
  late final RentalState _state = AppScope.read(context) as RentalState;
  late final _amount = TextEditingController(text: '${_state.feeOf(widget.exam, widget.entry)}');
  late final bool _paid = _state.paidOn(widget.entry) != null;
  PaymentAccount? _account;

  @override
  void initState() {
    super.initState();
    _state.loadClubBook(widget.exam.clubId!).then((b) {
      if (mounted) setState(() => _account = b.account);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save(int amount, {required bool paid}) {
    _state.saveFee(widget.exam, widget.entry, amount: amount, paid: paid);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final amount = _amount.text.trim().isEmpty ? 0 : parseAmount(_amount.text);
    final account = _account;
    final name = transferText(e.fullName);
    final content = 'THI DAI ${name.length > 17 ? name.substring(name.length - 17).trim() : name}';
    return AppDialog(
      title: 'Lệ phí thi của ${e.fullName}',
      subtitle: widget.exam.name,
      maxWidth: 520,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_paid)
          AppNotice('Đã đóng ${formatVnd(_state.feeOf(widget.exam, e))} ngày ${formatDate(_state.paidOn(e))}.')
        else ...[
          AppTextField(
            key: const ValueKey('fee-amount'),
            label: 'Số tiền (giảm thì sửa, miễn thì để 0)',
            controller: _amount,
            keyboardType: TextInputType.number,
            maxLength: 13,
            onChanged: (_) => setState(() {}),
          ),
          if (amount != null && amount > 0 && account != null) ...[
            const SizedBox(height: 12),
            TransferQrView(
              account: account,
              amount: amount,
              content: content,
              fileName: 'qr le phi thi ${e.fullName}',
              message: 'Lệ phí ${widget.exam.name} của ${e.fullName} là ${formatVnd(amount)}.\n'
                  'Chuyển khoản: ${account.bankName}, số tài khoản ${account.accountNo}, ${account.accountName}.\n'
                  'Nội dung: $content',
            ),
            const SizedBox(height: 10),
            Text('Tiền về thẳng tài khoản của câu lạc bộ. Nhận được tiền thì bấm "Đã đóng".', style: AppTextStyle.small),
          ],
        ],
      ]),
      actions: [
        if (_paid)
          AppOutlineButton(key: const ValueKey('fee-undo'), label: 'Ghi lại là chưa đóng', onPressed: () => _save(_state.feeOf(widget.exam, e), paid: false))
        else ...[
          AppOutlineButton(key: const ValueKey('fee-save'), label: 'Lưu số tiền', onPressed: amount == null ? null : () => _save(amount, paid: false)),
          AppButton(
            key: const ValueKey('fee-paid'),
            label: 'Đã đóng',
            icon: Icons.check_rounded,
            onPressed: amount == null || amount == 0 ? null : () => _save(amount, paid: true),
          ),
        ],
      ],
    );
  }
}

/// Optional scores of the parts: a part left empty is not judged.
class _MarksDialog extends StatefulWidget {
  final BeltExamEntry entry;

  const _MarksDialog({required this.entry});

  @override
  State<_MarksDialog> createState() => _MarksDialogState();
}

class _MarksDialogState extends State<_MarksDialog> {
  late final ExamMarks _old = (AppScope.read(context) as RentalState).marksOf(widget.entry);
  late final _scores = {
    for (final p in ExamPart.values)
      p: TextEditingController(text: switch (_old.marks[p]?.score) { final s? => ExamMark.scoreText(s), null => '' }),
  };
  late final _note = TextEditingController(text: _old.note);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [..._scores.values, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Null when a field holds no score.
  ExamMarks? get _marks {
    var m = _old.withNote(_note.text.trim());
    for (final MapEntry(key: p, value: c) in _scores.entries) {
      final text = c.text.trim();
      final score = ExamMark.parseScore(text);
      if (text.isNotEmpty && score == null) return null;
      m = m.withMark(p, score == null ? null : ExamMark.score(score));
    }
    return m;
  }

  Future<void> _save() async {
    final marks = _marks;
    if (marks == null) return setState(() => _error = 'Điểm là số từ 0 đến 10, ví dụ 7 hoặc 7,5.');
    setState(() => _busy = true);
    try {
      await (AppScope.read(context) as RentalState).saveMarks(widget.entry, marks);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final marks = _marks;
    return AppDialog(
      title: 'Điểm của ${widget.entry.fullName}',
      subtitle: 'Thi lên ${widget.entry.targetBelt}. Phần nào không chấm thì để trống.',
      maxWidth: 460,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final MapEntry(key: p, value: c) in _scores.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(child: Text(p.label, style: AppTextStyle.bodyStrong)),
              SizedBox(
                width: 120,
                child: AppTextField(
                  key: ValueKey('score:${p.name}'),
                  controller: c,
                  hint: '0 đến 10',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
          ),
        AppTextField(label: 'Ghi chú', controller: _note, maxLength: 300),
        const SizedBox(height: 10),
        if (marks != null && marks.marks.isNotEmpty)
          Row(children: [Text('Kết quả tính theo điểm: ', style: AppTextStyle.body), ResultPill(marks.computed)]),
        const SizedBox(height: 4),
        Text('Mỗi phần từ 5 điểm trở lên là đạt. Lưu xong vẫn đổi Đạt / Không đạt được.', style: AppTextStyle.small),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [AppButton(key: const ValueKey('marks-save'), label: 'Lưu điểm', onPressed: _busy ? null : _save)],
    );
  }
}

/// Last look before the belts change. Closes with true to leave out who still owes the fee.
class _CloseDialog extends StatelessWidget {
  final BeltExam exam;
  final List<BeltExamEntry> list;

  const _CloseDialog({required this.exam, required this.list});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context) as RentalState;
    final passed = [for (final e in list) if (e.result.passes) e];
    final owing = [for (final e in passed) if (state.owesFee(exam, e)) e];
    final ungraded = list.where((e) => e.result == ExamResult.pending).length;
    return AppDialog(
      title: 'Chốt kết quả',
      subtitle: exam.name,
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${passed.length} em đạt sẽ lên đai trong hồ sơ và có giấy chứng nhận mã QR.', style: AppTextStyle.body),
        if (ungraded > 0) ...[const SizedBox(height: 10), AppNotice('Còn $ungraded em chưa chấm: chốt xong phải bấm "Mở lại" mới chấm tiếp được.')],
        if (owing.isNotEmpty) ...[
          const SizedBox(height: 10),
          AppNotice('Còn ${owing.length} em đạt chưa đóng lệ phí: ${[for (final e in owing) e.fullName].join(', ')}.'),
          const SizedBox(height: 8),
          Text('Chọn "Chỉ em đã đóng" thì các em này chờ lại, đóng xong bạn cấp giấy từng em.', style: AppTextStyle.small),
        ],
      ]),
      actions: [
        if (owing.isNotEmpty)
          AppOutlineButton(key: const ValueKey('close-paid'), label: 'Chỉ em đã đóng', onPressed: () => Navigator.pop(context, true)),
        AppButton(
          key: const ValueKey('close-all'),
          label: owing.isEmpty ? 'Chốt kết quả' : 'Cấp cho tất cả',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
  }
}

ExportTable _examTable(RentalState state, BeltExam exam, List<BeltExamEntry> list) {
  final closed = exam.status == ExamStatus.completed;
  final fees = exam.entryFee > 0 || list.any((e) => state.feeOf(exam, e) > 0);
  final certificates = [for (final e in list) state.certificateOf(e)];
  final parts = [for (final p in ExamPart.values) if (list.any((e) => state.marksOf(e).marks[p] != null)) p];
  return ExportTable(
    issuer: [state.store.unit.name],
    title: closed ? 'Kết quả thi lên đai' : 'Danh sách thi lên đai',
    subtitle: [exam.name, formatDate(exam.examDate), ?exam.location].join(' · '),
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 24),
      const ExportColumn('Năm sinh', width: 10, center: true),
      const ExportColumn('Đai hiện tại', width: 16),
      const ExportColumn('Thi lên', width: 16),
      for (final p in parts) ExportColumn(p.label, width: 9, center: true),
      const ExportColumn('Kết quả', width: 13, center: true),
      if (fees) ...[const ExportColumn('Lệ phí', width: 12, money: true), const ExportColumn('Đã đóng', width: 13, center: true)],
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          e.currentBelt,
          e.targetBelt,
          for (final p in parts) state.marksOf(e).marks[p]?.label ?? '',
          e.result == ExamResult.pending ? '' : e.result.label,
          if (fees) ...[
            state.feeOf(exam, e),
            state.feeOf(exam, e) == 0 ? 'Miễn' : state.paidOn(e) == null ? 'Chưa' : formatDate(state.paidOn(e)),
          ],
        ],
    ],
    totalRow: fees
        ? ['', 'Tổng lệ phí', '', '', '', for (final _ in parts) '', '', list.fold<int>(0, (s, e) => s + state.feeOf(exam, e)), '']
        : null,
    qrLinks: closed ? [for (final c in certificates) c == null ? null : certificateLink(c.code)] : null,
    unit: 'thí sinh',
    signers: ['Giám khảo', state.store.unit.title],
  );
}
