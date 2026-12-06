import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// 23:59:59 local time of [day] (deadlines are inclusive).
DateTime? endOfDay(DateTime? day) => day == null ? null : DateTime(day.year, day.month, day.day, 23, 59, 59);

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

// ------------------------------------------------------------------ tournaments

class TournamentsAdmin extends StatefulWidget {
  const TournamentsAdmin({super.key});

  @override
  State<TournamentsAdmin> createState() => _TournamentsAdminState();
}

class _TournamentsAdminState extends State<TournamentsAdmin> {
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _days = TextEditingController(text: '1');
  final _category = TextEditingController();
  final _search = TextEditingController();
  final _location = TextEditingController();
  final _decision = TextEditingController();
  final _deadline = TextEditingController();
  final _description = TextEditingController();
  List<String> _categories = [];
  String? _editingId;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _date, _days, _category, _search, _location, _decision, _deadline, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    _name.clear();
    _date.clear();
    _days.text = '1';
    _category.clear();
    for (final c in [_location, _decision, _deadline, _description]) {
      c.clear();
    }
    setState(() {
      _categories = [];
      _editingId = null;
    });
  }

  void _addCategory() {
    final c = _category.text.trim();
    if (c.isEmpty || _categories.contains(c)) return;
    setState(() => _categories = [..._categories, c]);
    _category.clear();
  }

  Future<void> _save() async {
    final date = parseDate(_date.text);
    final days = int.tryParse(_days.text.trim());
    final deadlineDay = parseDate(_deadline.text);
    if (_name.text.trim().isEmpty || date == null || days == null || days < 1 || days > 365 || _categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nhập tên, ngày bắt đầu, số ngày (1–365) và thêm ít nhất một nội dung thi đấu.'),
        backgroundColor: UIColor.redText,
      ));
      return;
    }
    if (_deadline.text.trim().isNotEmpty && deadlineDay == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Hạn đăng ký không hợp lệ (dd/mm/yyyy).'),
        backgroundColor: UIColor.redText,
      ));
      return;
    }
    setState(() => _saving = true);
    final editing = _editingId != null;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveTournament(
        Tournament(
          id: _editingId,
          name: _name.text,
          startDate: date,
          days: days,
          categories: _categories,
          location: _location.text,
          decisionNo: _decision.text,
          description: _description.text,
          registrationDeadline: endOfDay(deadlineDay),
        ),
      ),
      success: editing ? 'Đã cập nhật giải đấu.' : 'Đã thêm giải đấu.',
    );
    if (ok) _reset();
    if (mounted) setState(() => _saving = false);
  }

  void _edit(Tournament t) {
    _name.text = t.name;
    _date.text = formatDate(t.startDate);
    _days.text = '${t.days}';
    _location.text = t.location ?? '';
    _decision.text = t.decisionNo ?? '';
    _description.text = t.description ?? '';
    _deadline.text = t.registrationDeadline == null ? '' : formatDate(t.registrationDeadline!.toLocal());
    setState(() {
      _editingId = t.id;
      _categories = [...t.categories];
    });
  }

  Future<void> _delete(Tournament t) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa giải đấu',
      message: 'Xóa ${t.name}? Các đăng ký đã lưu vẫn còn và hiển thị với nhãn "Giải đấu đã xóa".',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteTournament(t.id!), success: 'Đã xóa giải đấu.');
    if (_editingId == t.id) _reset();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.tournaments.where((t) => searchMatches(t.name, _search.text)).toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: _editingId == null ? 'Quản lý thông tin giải đấu' : 'Chỉnh sửa giải đấu',
          note: 'Theo quyết định tổ chức của liên đoàn. Sau hạn đăng ký, trang đăng ký của câu lạc bộ tự khóa.',
        ),
        const SizedBox(height: 18),
        FormRow(children: [
          AppTextField(label: 'Tên giải đấu *', controller: _name, maxLength: 200),
          AppTextField(label: 'Số quyết định tổ chức', controller: _decision, maxLength: 100, hint: 'VD: 25/QĐ-LĐKLĐ'),
        ]),
        const SizedBox(height: 16),
        FormRow(children: [
          DateField(label: 'Ngày bắt đầu thi đấu *', controller: _date),
          AppTextField(label: 'Số ngày thi đấu *', controller: _days, keyboardType: TextInputType.number, maxLength: 3),
          DateField(label: 'Hạn đăng ký (hết ngày)', controller: _deadline),
        ]),
        const SizedBox(height: 16),
        FormRow(children: [
          AppTextField(label: 'Địa điểm', controller: _location, maxLength: 200),
          AppTextField(label: 'Ghi chú cho câu lạc bộ', controller: _description, maxLength: 2000),
        ]),
        const SizedBox(height: 16),
        AppField(
          label: 'Nội dung thi đấu',
          child: Row(children: [
            Expanded(
              child: AppTextField(
                controller: _category,
                hint: 'VD: Kata cá nhân nam lứa tuổi trên 18',
                maxLength: 200,
                onSubmitted: (_) => _addCategory(),
              ),
            ),
            const SizedBox(width: 8),
            AppOutlineButton(label: 'Thêm', icon: Icons.add_rounded, onPressed: _addCategory),
          ]),
        ),
        const SizedBox(height: 10),
        if (_categories.isEmpty)
          Text('Chưa có nội dung nào.', style: AppTextStyle.small)
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in _categories)
              InputChip(
                label: Text(c, style: AppTextStyle.small.copyWith(color: UIColor.ink)),
                backgroundColor: UIColor.iconBg,
                side: const BorderSide(color: UIColor.line),
                deleteIcon: const Icon(Icons.close_rounded, size: 15),
                onDeleted: () => setState(() => _categories = _categories.where((x) => x != c).toList()),
              ),
          ]),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          AppButton(label: _editingId == null ? 'Thêm giải đấu' : 'Lưu thay đổi', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
          if (_editingId != null) AppOutlineButton(label: 'Hủy chỉnh sửa', onPressed: _reset),
        ]),
        const SizedBox(height: 20),
        const Divider(height: 1, color: UIColor.line),
        const SizedBox(height: 16),
        SizedBox(
          width: 320,
          child: AppTextField(
            controller: _search,
            hint: 'Tìm giải đấu',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (list.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Không có giải đấu phù hợp.', style: AppTextStyle.muted))
        else
          for (final t in list)
            Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: AppTextStyle.bodyStrong),
                    const SizedBox(height: 4),
                    Text(
                      '${formatDateRange(t.startDate, t.days)} · ${t.categories.length} nội dung · '
                      '${state.registrations.where((r) => r.tournamentId == t.id).length} lượt đăng ký',
                      style: AppTextStyle.small,
                    ),
                    const SizedBox(height: 5),
                    Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      DeadlinePill(t.registrationDeadline),
                      if (t.registrationDeadline != null)
                        Text('Hạn: ${formatDateTime(t.registrationDeadline)}', style: AppTextStyle.small),
                    ]),
                  ]),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    LockButton(
                      open: t.isOpen,
                      onLock: (deadline) => AppScope.read(context).saveTournament(Tournament(
                        id: t.id,
                        name: t.name,
                        startDate: t.startDate,
                        days: t.days,
                        categories: t.categories,
                        location: t.location,
                        decisionNo: t.decisionNo,
                        description: t.description,
                        registrationDeadline: deadline,
                      )),
                    ),
                    AppOutlineButton(label: 'Chỉnh sửa', compact: true, onPressed: () => _edit(t)),
                    AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => _delete(t)),
                  ]),
                ],
              ),
            ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ registrations

class RegistrationsAdmin extends StatefulWidget {
  const RegistrationsAdmin({super.key});

  @override
  State<RegistrationsAdmin> createState() => _RegistrationsAdminState();
}

class _RegistrationsAdminState extends State<RegistrationsAdmin> {
  String? _tournamentId;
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.registrations;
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
              title: 'Danh sách tổng vận động viên đăng ký',
              note: '${rows.length} / ${all.length} đăng ký',
              trailing: tournament == null
                  ? Text('Chọn một giải để xuất danh sách', style: AppTextStyle.small)
                  : ExportButtons(
                      table: () => tournamentExport(state, tournament, clubId: _clubId),
                      fileName: exportFileName(['danh sach thi dau', tournament.name, if (_clubId != null) state.clubName(_clubId)]),
                    ),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(
                width: phone ? double.infinity : 260,
                child: AppDropdown<String?>(
                  value: _tournamentId,
                  hint: 'Tất cả giải đấu',
                  items: [(null, 'Tất cả giải đấu'), for (final t in state.tournaments) (t.id, t.name)],
                  onChanged: (v) => setState(() => _tournamentId = v),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 240,
                child: AppDropdown<String?>(
                  value: _clubId,
                  hint: 'Tất cả câu lạc bộ',
                  items: [(null, 'Tất cả câu lạc bộ'), for (final c in state.clubs) (c.id, c.name)],
                  onChanged: (v) => setState(() => _clubId = v),
                ),
              ),
            ]),
          ]),
        ),
        const Divider(height: 1, color: UIColor.line),
        if (rows.isEmpty)
          const AppEmptyState(icon: Icons.assignment_outlined, title: 'Chưa có đăng ký phù hợp', message: 'Thử đổi bộ lọc.')
        else
          AppTable(
            minWidth: 860,
            columnWidths: const {5: FixedColumnWidth(110)},
            columns: const ['Vận động viên', 'Câu lạc bộ', 'Giải đấu', 'Nội dung', 'Ngày đăng ký', 'Thao tác'],
            rows: [
              for (final r in rows)
                [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.fullName, style: AppTextStyle.bodyStrong),
                    Text('${r.birthYear} · ${r.gender}', style: AppTextStyle.small),
                  ]),
                  Text(state.clubName(r.clubId)),
                  Text(state.tournamentById(r.tournamentId)?.name ?? 'Giải đấu đã xóa'),
                  Text(r.category),
                  Text(formatDate(r.createdAt?.toLocal())),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    AppIconButton(
                      icon: Icons.visibility_outlined,
                      tooltip: 'Xem hồ sơ',
                      onPressed: state.athleteById(r.athleteId) == null ? null : () => showAthleteDetail(context, state.athleteById(r.athleteId)!),
                    ),
                    if (state.canManage)
                      AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa đăng ký', onPressed: () => _delete(r)),
                  ]),
                ],
            ],
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ belt exams

class ExamsAdmin extends StatefulWidget {
  const ExamsAdmin({super.key});

  @override
  State<ExamsAdmin> createState() => _ExamsAdminState();
}

class _ExamsAdminState extends State<ExamsAdmin> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _location = TextEditingController();
  final _decision = TextEditingController();
  final _deadline = TextEditingController();
  final _note = TextEditingController();
  String? _editingId;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _date, _location, _decision, _deadline, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    for (final c in [_name, _date, _location, _decision, _deadline, _note]) {
      c.clear();
    }
    setState(() => _editingId = null);
  }

  void _edit(BeltExam e) {
    _name.text = e.name;
    _date.text = formatDate(e.examDate);
    _location.text = e.location ?? '';
    _decision.text = e.decisionNo ?? '';
    _deadline.text = e.registrationDeadline == null ? '' : formatDate(e.registrationDeadline!.toLocal());
    _note.text = e.note ?? '';
    setState(() => _editingId = e.id);
  }

  BeltExam _copy(BeltExam e, {required DateTime? deadline}) => BeltExam(
        id: e.id,
        name: e.name,
        examDate: e.examDate,
        location: e.location,
        decisionNo: e.decisionNo,
        registrationDeadline: deadline,
        note: e.note,
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_name.text.trim().isEmpty || parseDate(_date.text) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nhập tên kỳ thi và ngày thi.'), backgroundColor: UIColor.redText),
      );
      return;
    }
    setState(() => _saving = true);
    final editing = _editingId != null;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveBeltExam(BeltExam(
        id: _editingId,
        name: _name.text,
        examDate: parseDate(_date.text)!,
        location: _location.text,
        decisionNo: _decision.text,
        registrationDeadline: endOfDay(parseDate(_deadline.text)),
        note: _note.text,
      )),
      success: editing ? 'Đã cập nhật kỳ thi.' : 'Đã tạo kỳ thi.',
    );
    if (ok) _reset();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _delete(BeltExam e) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa kỳ thi',
      message: 'Xóa ${e.name}? Danh sách dự thi của kỳ thi này cũng bị xóa.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteBeltExam(e.id!), success: 'Đã xóa kỳ thi.');
    if (_editingId == e.id) _reset();
  }

  Future<void> _applyBelts(BeltExam e) async {
    final ok = await confirmDialog(
      context,
      title: 'Cập nhật cấp đai',
      message: 'Ghi cấp đai mới vào hồ sơ của mọi võ sinh "Đạt" trong ${e.name}?',
      confirmLabel: 'Cập nhật',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final n = await AppScope.read(context).applyPassedBelts(e.id!);
      messenger.showSnackBar(SnackBar(content: Text(n == 0 ? 'Không có hồ sơ nào cần cập nhật.' : 'Đã cập nhật cấp đai cho $n hồ sơ.')));
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.from(err).message), backgroundColor: UIColor.redText));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final exams = [...state.beltExams]..sort((a, b) => b.examDate.compareTo(a.examDate));
    return AppPanel(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: _editingId == null ? 'Tạo kỳ thi thăng đai' : 'Chỉnh sửa kỳ thi',
            note: 'Công bố kỳ thi, hạn nộp danh sách; sau kỳ thi chấm kết quả, cập nhật cấp đai và gửi quyết định cho HLV.',
          ),
          const SizedBox(height: 18),
          FormRow(children: [
            AppTextField(label: 'Tên kỳ thi *', controller: _name, maxLength: 200, hint: 'VD: Kỳ thi thăng đai quý I/2027'),
            AppTextField(label: 'Số quyết định', controller: _decision, maxLength: 100),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            DateField(label: 'Ngày thi *', controller: _date, required: true),
            DateField(label: 'Hạn nộp danh sách (hết ngày)', controller: _deadline),
            AppTextField(label: 'Địa điểm', controller: _location, maxLength: 200),
          ]),
          const SizedBox(height: 16),
          AppTextField(label: 'Ghi chú (lệ phí, trang phục, giấy tờ…)', controller: _note, maxLength: 2000),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(label: _editingId == null ? 'Tạo kỳ thi' : 'Lưu thay đổi', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
            if (_editingId != null) AppOutlineButton(label: 'Hủy chỉnh sửa', onPressed: _reset),
          ]),
          const SizedBox(height: 20),
          const Divider(height: 1, color: UIColor.line),
          if (exams.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 14), child: Text('Chưa có kỳ thi nào.', style: AppTextStyle.muted))
          else
            for (final e in exams) _examRow(state, e),
        ]),
      ),
    );
  }

  Widget _examRow(AppState state, BeltExam e) {
    final entries = state.examEntries.where((x) => x.examId == e.id).toList();
    final passed = entries.where((x) => x.result == ExamResult.passed).length;
    final pending = entries.where((x) => x.result == ExamResult.pending).length;
    final clubs = entries.map((x) => x.clubId).toSet().length;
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
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.name, style: AppTextStyle.bodyStrong),
            Text(
              'Ngày thi ${formatDate(e.examDate)}${e.location == null ? '' : ' · ${e.location}'}'
              '${e.decisionNo == null ? '' : ' · QĐ ${e.decisionNo}'}',
              style: AppTextStyle.small,
            ),
            Text('${entries.length} võ sinh · $clubs CLB · $passed đạt · $pending chờ kết quả', style: AppTextStyle.small),
            const SizedBox(height: 5),
            DeadlinePill(e.registrationDeadline),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(
              label: 'Chấm kết quả & quyết định',
              icon: Icons.fact_check_outlined,
              compact: true,
              onPressed: () => state.openExam(e.id!),
            ),
            if (passed > 0)
              AppOutlineButton(
                label: 'Cập nhật đai vào hồ sơ',
                icon: Icons.upgrade_rounded,
                compact: true,
                onPressed: () => _applyBelts(e),
              ),
            LockButton(
              open: e.isOpen,
              onLock: (deadline) => AppScope.read(context).saveBeltExam(_copy(e, deadline: deadline)),
            ),
            AppOutlineButton(label: 'Chỉnh sửa', compact: true, onPressed: () => _edit(e)),
            AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => _delete(e)),
          ]),
        ],
      ),
    );
  }
}
