import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/belt.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// Belt promotion exams: public schedule, then (signed in) the club's entry list,
/// the signed application and the federation's decision.
class ExamsPage extends StatefulWidget {
  const ExamsPage({super.key});

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> {
  final _anchor = GlobalKey();
  String? _examId;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _examId = state.focusExamId;
    state.focusExamId = null;
  }

  BeltExam? _selected(AppState state) {
    final chosen = state.examById(_examId);
    if (chosen != null) return chosen;
    final open = state.beltExams.where((e) => e.isOpen).toList()..sort((a, b) => a.examDate.compareTo(b.examDate));
    return open.firstOrNull ?? state.beltExams.firstOrNull;
  }

  void _open(BeltExam e) {
    setState(() => _examId = e.id);
    Scrollable.ensureVisible(_anchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    final exam = _selected(state);
    final exams = [...state.beltExams]..sort((a, b) => b.examDate.compareTo(a.examDate));
    return PageBody(children: [
      const AppPageHeader(
        eyebrow: 'Liên đoàn Karate Lâm Đồng',
        title: 'Thi thăng đai',
        subtitle: 'Kỳ thi theo quyết định của liên đoàn. Huấn luyện viên lập danh sách dự thi, gửi đơn có chữ ký và nhận quyết định thăng đai.',
      ),
      const SizedBox(height: 22),
      if (exams.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.workspace_premium_outlined,
            title: 'Chưa có kỳ thi',
            message: 'Liên đoàn chưa công bố kỳ thi thăng đai nào.',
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
                message: 'Huấn luyện viên đăng nhập để lập danh sách dự thi, gửi đơn đăng ký có chữ ký và nhận quyết định thăng đai.',
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const ClubBar(),
                if (exam != null) ...[
                  const SizedBox(height: 18),
                  _EntriesPanel(
                    exam: exam,
                    exams: exams,
                    onExam: (id) => setState(() => _examId = id),
                  ),
                  const SizedBox(height: 18),
                  LayoutBuilder(builder: (context, c) {
                    final application = _ApplicationPanel(exam: exam);
                    final decision = _DecisionPanel(exam: exam);
                    if (c.maxWidth < 900) {
                      return Column(children: [application, const SizedBox(height: 18), decision]);
                    }
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: application),
                      const SizedBox(width: 18),
                      Expanded(child: decision),
                    ]);
                  }),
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = exam;
    final mine = state.visibleExamEntries.where((x) => x.examId == e.id).length;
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
              DeadlinePill(e.registrationDeadline),
              const SizedBox(height: 7),
              Text(e.name, style: AppTextStyle.h3.copyWith(fontSize: 16)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        if (e.decisionNo != null) line(Icons.gavel_rounded, 'Quyết định số ${e.decisionNo}'),
        if (e.location != null) line(Icons.place_outlined, e.location!),
        if (e.registrationDeadline != null) line(Icons.timer_outlined, 'Hạn đăng ký: ${formatDateTime(e.registrationDeadline)}'),
        if (e.note != null) ...[
          const SizedBox(height: 8),
          Text(e.note!, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTextStyle.muted),
        ],
        if (state.hasDataAccess) ...[
          const SizedBox(height: 8),
          Text(mine == 0 ? 'Chưa có võ sinh đăng ký' : '$mine võ sinh đã đăng ký', style: AppTextStyle.meta),
        ],
        const SizedBox(height: 14),
        e.isOpen
            ? AppButton(label: 'Lập danh sách dự thi', icon: Icons.arrow_forward_rounded, onPressed: onOpen)
            : AppOutlineButton(label: 'Xem danh sách & kết quả', icon: Icons.list_alt_rounded, onPressed: onOpen),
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
        ExamResult.pending => Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(20)),
            child: Text('Chờ kết quả', style: AppTextStyle.pill.copyWith(color: UIColor.textMuted)),
          ),
      };
}

/// The club's candidates for one exam: add (one or many from profiles), remove, results.
class _EntriesPanel extends StatelessWidget {
  final BeltExam exam;
  final List<BeltExam> exams;
  final ValueChanged<String?> onExam;

  const _EntriesPanel({required this.exam, required this.exams, required this.onExam});

  Future<void> _delete(BuildContext context, BeltExamEntry e) async {
    final ok = await confirmDialog(context, title: 'Xóa khỏi danh sách', message: 'Xóa ${e.fullName} khỏi danh sách dự thi?');
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteExamEntry(e.id!), success: 'Đã xóa khỏi danh sách.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final locked = !exam.isOpen && !state.canManage;
    final canChange = state.canEdit && !locked;
    final entries = state.visibleExamEntries.where((e) => e.examId == exam.id).toList()
      ..sort((a, b) {
        final c = compareVi(state.clubName(a.clubId), state.clubName(b.clubId));
        return c != 0 ? c : compareVi(a.fullName, b.fullName);
      });
    final passed = entries.where((e) => e.result == ExamResult.passed).length;
    final phone = isPhone(context);
    return AppPanel(
      padding: EdgeInsets.all(phone ? 16 : 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Danh sách dự thi',
          note: '${entries.length} võ sinh${passed > 0 ? ' · $passed đạt' : ''}'
              '${state.activeClubId == null && state.isStaff ? ' · tất cả câu lạc bộ' : ''}',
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
        if (locked)
          AppNotice('Kỳ thi đã hết hạn đăng ký lúc ${formatDateTime(exam.registrationDeadline)}. Danh sách đã khóa.', error: true)
        else if (!state.canEdit)
          const AppNotice('Tài khoản chỉ xem: không thể thay đổi danh sách.')
        else if (state.activeClubId == null)
          const AppNotice('Chọn một câu lạc bộ ở thanh phía trên để thêm võ sinh vào danh sách.')
        else
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(
              label: 'Chọn nhanh từ hồ sơ',
              icon: Icons.playlist_add_check_rounded,
              onPressed: () => showDialog(context: context, builder: (_) => _BulkAddDialog(exam: exam)),
            ),
            AppOutlineButton(
              label: 'Nhập võ sinh khác',
              icon: Icons.person_add_alt_outlined,
              onPressed: () => showDialog(context: context, builder: (_) => _EntryFormDialog(exam: exam)),
            ),
          ]),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          const AppEmptyState(
            icon: Icons.assignment_ind_outlined,
            title: 'Chưa có võ sinh dự thi',
            message: 'Chọn võ sinh từ hồ sơ câu lạc bộ để lập danh sách.',
          )
        else
          for (final e in entries)
            _EntryRow(entry: e, onDelete: canChange ? () => _delete(context, e) : null),
      ]),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final BeltExamEntry entry;
  final VoidCallback? onDelete;

  const _EntryRow({required this.entry, this.onDelete});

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
            Text(e.fullName, style: AppTextStyle.bodyStrong),
            Text(
              [
                '${e.birthYear}',
                ?e.gender,
                if (state.isStaff) state.clubName(e.clubId),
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
        if (state.canManage)
          PopupMenuButton<ExamResult>(
            tooltip: 'Cập nhật kết quả',
            onSelected: (r) => runWithFeedback(context, () => AppScope.read(context).setExamResult(e, r)),
            itemBuilder: (_) => [for (final r in ExamResult.values) PopupMenuItem(value: r, child: Text(r.label))],
            child: ResultPill(e.result),
          )
        else
          ResultPill(e.result),
        if (onDelete != null) AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: onDelete),
      ]),
    );
  }
}

/// Tick athletes of the club; each gets the next rank (editable) as target belt.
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
      for (final entry in _targets.entries) {
        final a = state.athleteById(entry.key)!;
        await state.repo.saveBeltExamEntry(BeltExamEntry(
          examId: widget.exam.id!,
          clubId: clubId,
          athleteId: a.id,
          fullName: a.fullName,
          birthYear: a.birthYear,
          gender: a.gender,
          currentBelt: a.beltRank,
          targetBelt: entry.value,
        ));
        added++;
      }
      await state.refresh();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã thêm $added võ sinh vào danh sách dự thi.')));
      }
    } catch (e) {
      await state.refresh();
      if (mounted) setState(() => _error = '${added > 0 ? 'Đã thêm $added võ sinh. ' : ''}${AppException.from(e).message}');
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
    final athletes = state.visibleAthletes.where((a) => !already.contains(a.id) && searchMatches(a.fullName, _search.text)).toList();
    return AppDialog(
      title: 'Chọn võ sinh dự thi',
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
        if (athletes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              state.visibleAthletes.isEmpty
                  ? 'Câu lạc bộ chưa có hồ sơ võ sinh. Thêm hồ sơ ở trang "Hồ sơ võ sinh" trước.'
                  : 'Tất cả võ sinh phù hợp đã có trong danh sách.',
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
                    subtitle: Text('${a.birthYear} · ${a.beltRank ?? 'Chưa có cấp đai'}', style: AppTextStyle.small),
                    onChanged: (v) => setState(() {
                      if (v ?? false) {
                        _targets[a.id!] = nextBeltRank(a.beltRank) ?? kBeltRanks.last;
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
                      items: [for (final r in kBeltRanks) (r, 'Thi lên: $r')],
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
          label: _targets.isEmpty ? 'Thêm vào danh sách' : 'Thêm ${_targets.length} võ sinh',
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
        title: 'Thêm võ sinh dự thi',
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
                  _target ??= nextBeltRank(v);
                }),
              ),
            ]),
            const SizedBox(height: 16),
            AppDropdown<String>(
              label: 'Đai dự thi *',
              value: _target,
              hint: 'Chọn cấp đai dự thi',
              items: [for (final r in kBeltRanks) (r, r)],
              validator: (v) => v == null ? 'Vui lòng chọn cấp đai dự thi.' : null,
              onChanged: (v) => setState(() => _target = v),
            ),
            const SizedBox(height: 10),
            Text('Nên tạo hồ sơ võ sinh trước để kết quả thi tự cập nhật vào hồ sơ.', style: AppTextStyle.small),
            if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: 'Thêm', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}

/// Export the list, then send the application signed by the coach.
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
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Đơn đăng ký thi đai',
          note: state.isClub
              ? 'Xuất danh sách, in và ký tên, rồi gửi bản chụp hoặc bản quét cho liên đoàn.'
              : 'Đơn có chữ ký HLV các câu lạc bộ đã gửi.',
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ExportButtons(
            table: () => examExport(state, exam, clubId: clubId),
            fileName: exportFileName(['danh sach thi dai', exam.name, if (clubId != null) state.clubName(clubId)]),
          ),
          if (state.isClub)
            UploadDocumentButton(
              label: 'Gửi đơn đã ký',
              meta: ClubDocument(
                clubId: clubId,
                toFederation: true,
                kind: DocumentKind.examApplication,
                examId: exam.id,
                title: 'Đơn đăng ký thi đai – ${exam.name}',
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

/// Decisions of the federation for this exam (sent to the club or to every club).
class _DecisionPanel extends StatelessWidget {
  final BeltExam exam;

  const _DecisionPanel({required this.exam});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final docs = state.documents
        .where((d) =>
            d.kind == DocumentKind.examDecision &&
            d.examId == exam.id &&
            (clubId == null || d.clubId == clubId || d.clubId == null))
        .toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Quyết định thăng đai',
          note: state.canManage
              ? 'Gửi quyết định cho ${clubId == null ? 'tất cả câu lạc bộ' : state.clubName(clubId)} (đổi ở thanh phía trên).'
              : 'Quyết định do liên đoàn ban hành sau kỳ thi.',
        ),
        if (state.canManage) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: UploadDocumentButton(
              label: 'Gửi quyết định',
              meta: ClubDocument(
                clubId: clubId,
                toFederation: false,
                kind: DocumentKind.examDecision,
                examId: exam.id,
                title: 'Quyết định thăng đai – ${exam.name}',
                fileName: '',
              ),
            ),
          ),
        ],
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Chưa có quyết định cho kỳ thi này.', style: AppTextStyle.muted),
          )
        else
          for (final d in docs) DocumentTile(doc: d),
      ]),
    );
  }
}
