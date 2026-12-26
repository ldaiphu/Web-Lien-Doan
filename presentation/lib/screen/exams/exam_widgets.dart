import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/e_certificate.dart' show makeECertificateViews;
import 'package:presentation/screen/exams/judge_rows.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:presentation/widgets/time_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// Status pill of an exam: "Chờ xác nhận", "Đã xác nhận", "Chưa được duyệt", "Đã cập nhật kết quả".
class ExamStatusPill extends StatelessWidget {
  final BeltExam exam;

  const ExamStatusPill(this.exam, {super.key});

  @override
  Widget build(BuildContext context) => switch (exam.status) {
        ExamStatus.confirmed when !exam.isClubExam => DeadlinePill(exam.registrationDeadline),
        ExamStatus.rejected => AppPill(exam.status.label, red: true),
        ExamStatus.proposed => AppPill(exam.status.label, red: true),
        _ => AppPill(exam.status.label),
      };
}

// ------------------------------------------------------------------ open / edit an exam

/// Club: opens a new exam (sent to the federation for confirmation) or edits its own proposal.
/// Federation (exam rights): edits any exam, including the decision number and result deadline.
Future<void> showExamFormDialog(BuildContext context, {BeltExam? exam}) =>
    showDialog(context: context, builder: (_) => _ExamFormDialog(exam: exam));

class _ExamFormDialog extends StatefulWidget {
  final BeltExam? exam;

  const _ExamFormDialog({this.exam});

  @override
  State<_ExamFormDialog> createState() => _ExamFormDialogState();
}

class _ExamFormDialogState extends State<_ExamFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.exam?.name);
  late final _date = TextEditingController(text: widget.exam == null ? '' : formatDate(widget.exam!.examDate));
  late final _location = TextEditingController(text: widget.exam?.location);
  late final _time = TextEditingController(text: widget.exam?.examTime);
  late String? _commune = widget.exam?.commune;
  late final List<String> _guests = [...?widget.exam?.guestClubIds];
  late final _deadline = TextEditingController(
    text: widget.exam?.registrationDeadline == null ? '' : formatDate(widget.exam!.registrationDeadline!.toLocal()),
  );
  late final _decision = TextEditingController(text: widget.exam?.decisionNo);
  late final _resultsDue = TextEditingController(
    text: widget.exam?.resultsDue == null ? '' : formatDate(widget.exam!.resultsDue!.toLocal()),
  );
  late final _note = TextEditingController(text: widget.exam?.note);
  late final List<JudgeRow> _judges = [for (final j in widget.exam?.proposedJudges ?? const <ExamJudge>[]) JudgeRow(j)];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final r in _judges) {
      r.dispose();
    }
    for (final c in [_name, _date, _location, _time, _deadline, _decision, _resultsDue, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final judges = [for (final r in _judges) if (!r.blank) r.value];
    if (judges.any((j) => j.name.isEmpty)) {
      setState(() => _error = 'Điền họ và tên cho mỗi giám khảo đề xuất (hoặc xóa dòng còn trống).');
      return;
    }
    final state = AppScope.read(context);
    final old = widget.exam;
    final federation = state.canManageExams;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.saveBeltExam(BeltExam(
        id: old?.id,
        name: _name.text,
        examDate: parseDate(_date.text)!,
        location: _location.text,
        examTime: parseExamTime(_time.text),
        commune: _commune,
        registrationDeadline: endOfDay(parseDate(_deadline.text)),
        note: _note.text,
        clubId: old?.clubId ?? (federation ? null : state.activeClubId),
        guestClubIds: (old?.clubId ?? (federation ? null : state.activeClubId)) == null ? const [] : _guests,
        status: old?.status ?? (federation ? ExamStatus.confirmed : ExamStatus.proposed),
        decisionNo: federation ? _decision.text : old?.decisionNo,
        resultsDue: federation ? endOfDay(parseDate(_resultsDue.text)) : old?.resultsDue,
        adminNote: old?.adminNote,
        proposedJudges: judges,
      ));
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(old != null
              ? 'Đã cập nhật kỳ thi.'
              : (federation ? 'Đã tạo kỳ thi.' : 'Đã mở kỳ thi. Lập danh sách dự thi rồi gửi đơn để liên đoàn xác nhận.')),
        ));
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// "CLB cùng tham gia": federation clubs the organizer [club] invites to enter their own candidates.
  Widget _guestPicker(AppState state, String club) {
    // Club accounts read other clubs through the public directory; staff also have the club list.
    final names = <String, String>{
      for (final c in state.directory) c.id: c.name,
      for (final c in state.clubs)
        if (!c.guest) c.id: c.name,
    }..remove(club);
    final byName = {for (final e in names.entries) if (!_guests.contains(e.key)) e.value: e.key};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SearchPickField(
        key: const ValueKey('exam-guest-add'),
        label: 'CLB cùng tham gia',
        title: 'Mời câu lạc bộ cùng tham gia kỳ thi',
        hint: _guests.isEmpty ? 'Chỉ câu lạc bộ tổ chức. Chọn để mời thêm' : 'Mời thêm câu lạc bộ',
        value: null,
        options: [...byName.keys]..sort(compareVi),
        onChanged: (v) {
          final id = byName[v];
          if (id != null) setState(() => _guests.add(id));
        },
      ),
      if (_guests.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final id in _guests)
            InputChip(
              key: ValueKey('exam-guest:$id'),
              label: Text(names[id] ?? state.clubName(id), style: AppTextStyle.small),
              onDeleted: () => setState(() => _guests.remove(id)),
              deleteButtonTooltipMessage: 'Bỏ mời',
            ),
        ]),
      ],
      const SizedBox(height: 6),
      Text(
        'Câu lạc bộ được mời tự thêm thí sinh của mình khi kỳ thi còn "Chờ xác nhận" và chưa hết hạn chốt danh sách. '
        'Tờ trình gửi liên đoàn tính cả thí sinh của các câu lạc bộ này.',
        style: AppTextStyle.small,
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final federation = state.canManageExams;
    final editing = widget.exam != null;
    final club = widget.exam?.clubId ?? (federation ? null : state.activeClubId);
    return AppDialog(
      title: editing ? 'Sửa kỳ thi thăng đai' : 'Mở kỳ thi thăng đai',
      subtitle: club == null ? 'Kỳ thi của liên đoàn' : 'Đơn vị tổ chức: ${state.clubName(club)}',
      maxWidth: 640,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Tên kỳ thi *',
            controller: _name,
            maxLength: 200,
            hint: 'VD: Kỳ thi thăng đai quý I/2027',
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
          ),
          const SizedBox(height: 16),
          FormRow(children: [
            DateField(label: 'Ngày thi *', controller: _date, required: true),
            DateField(label: 'Hạn chốt danh sách (hết ngày)', controller: _deadline),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            TimeField(key: const ValueKey('exam-time'), label: 'Giờ thi', controller: _time),
            SearchPickField(
              key: const ValueKey('exam-commune'),
              label: 'Xã, phường, đặc khu',
              title: 'Xã, phường, đặc khu tổ chức thi (tỉnh Lâm Đồng)',
              hint: 'Chọn xã, phường, đặc khu',
              value: _commune,
              options: kLamDongCommunes,
              onChanged: (v) => setState(() => _commune = v),
            ),
          ]),
          const SizedBox(height: 16),
          AppTextField(label: 'Địa điểm thi', controller: _location, maxLength: 200, hint: 'VD: Nhà thi đấu …, số … đường …'),
          if (club != null) ...[const SizedBox(height: 16), _guestPicker(state, club)],
          if (federation) ...[
            const SizedBox(height: 16),
            FormRow(children: [
              AppTextField(label: 'Số quyết định', controller: _decision, maxLength: 100),
              DateField(label: 'Hạn gửi file kết quả (hết ngày)', controller: _resultsDue),
            ]),
          ],
          const SizedBox(height: 16),
          if (club != null) ...[
            JudgeRowsEditor(
              rows: _judges,
              title: 'Đề xuất Ban giám khảo',
              keyPrefix: 'exam-propose',
              stacked: true,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 6),
            Text('Không bắt buộc, chỉ câu lạc bộ của bạn và liên đoàn thấy. Liên đoàn xem đề xuất rồi ra quyết định thành lập Ban giám khảo.', style: AppTextStyle.small),
            const SizedBox(height: 16),
          ],
          AppTextField(key: const ValueKey('exam-note'), label: 'Ghi chú (lệ phí, trang phục…)', controller: _note, maxLength: 2000),
          if (!federation && !editing) ...[
            const SizedBox(height: 12),
            const AppNotice('Kỳ thi ở trạng thái "Chờ xác nhận" cho tới khi liên đoàn xác nhận. '
                'Trong thời gian này câu lạc bộ vẫn sửa được kỳ thi và danh sách dự thi.'),
          ],
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(label: editing ? 'Lưu' : 'Mở kỳ thi', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

// ------------------------------------------------------------------ federation: confirm / reject

/// "Xác nhận kỳ thi": decision number, the last day the club may send its result file,
/// and an optional note. Also used to move the deadline of a confirmed exam.
Future<void> showConfirmExamDialog(BuildContext context, BeltExam exam) =>
    showDialog(context: context, builder: (_) => _ConfirmExamDialog(exam: exam));

class _ConfirmExamDialog extends StatefulWidget {
  final BeltExam exam;

  const _ConfirmExamDialog({required this.exam});

  @override
  State<_ConfirmExamDialog> createState() => _ConfirmExamDialogState();
}

class _ConfirmExamDialogState extends State<_ConfirmExamDialog> {
  final _form = GlobalKey<FormState>();
  late final _decision = TextEditingController(text: widget.exam.decisionNo);
  late final _due = TextEditingController(
    text: formatDate((widget.exam.resultsDue ?? widget.exam.examDate.add(const Duration(days: 7))).toLocal()),
  );
  late final _note = TextEditingController(text: widget.exam.adminNote);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _decision.dispose();
    _due.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final confirming = widget.exam.status != ExamStatus.confirmed;
    try {
      await AppScope.read(context).saveBeltExam(widget.exam.copyWith(
        status: ExamStatus.confirmed,
        decisionNo: _decision.text,
        resultsDue: endOfDay(parseDate(_due.text)),
        adminNote: _note.text,
      ));
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(confirming ? 'Đã xác nhận kỳ thi. Câu lạc bộ đã được thông báo.' : 'Đã cập nhật hạn gửi file kết quả.'),
        ));
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = widget.exam;
    final confirming = e.status != ExamStatus.confirmed;
    return AppDialog(
      title: confirming ? 'Xác nhận kỳ thi thăng đai' : 'Hạn gửi file kết quả',
      subtitle: '${e.name} · ${formatDate(e.examDate)}${e.clubId == null ? '' : ' · ${state.clubName(e.clubId)}'}',
      maxWidth: 560,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormRow(children: [
            AppTextField(label: 'Số quyết định', controller: _decision, maxLength: 100),
            DateField(
              label: 'Hạn gửi file kết quả (hết ngày) *',
              controller: _due,
              required: true,
              firstDate: DateTime.now().subtract(const Duration(days: 365)),
            ),
          ]),
          const SizedBox(height: 16),
          AppTextField(label: 'Ghi chú gửi câu lạc bộ', controller: _note, maxLength: 1000),
          const SizedBox(height: 12),
          Text(
            'Sau khi xác nhận, danh sách dự thi được chốt; câu lạc bộ gửi file kết quả thi tới hết ngày đã chọn.',
            style: AppTextStyle.small,
          ),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          label: confirming ? 'Xác nhận kỳ thi' : 'Lưu',
          icon: Icons.verified_outlined,
          loading: _saving,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// "Không duyệt" with the reason shown to the club.
Future<void> rejectExam(BuildContext context, BeltExam exam) async {
  final reason = await promptText(
    context,
    title: 'Không duyệt kỳ thi',
    label: 'Lý do (gửi câu lạc bộ) *',
    confirmLabel: 'Không duyệt',
  );
  if (reason == null || !context.mounted) return;
  await runWithFeedback(
    context,
    () => AppScope.read(context).saveBeltExam(exam.copyWith(status: ExamStatus.rejected, adminNote: reason)),
    success: 'Đã trả lời câu lạc bộ.',
  );
}

/// Asks for one line of text; null when cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  required String label,
  String confirmLabel = 'Lưu',
  String? initial,
}) async {
  final controller = TextEditingController(text: initial);
  final form = GlobalKey<FormState>();
  final value = await showDialog<String>(
    context: context,
    builder: (ctx) => AppDialog(
      title: title,
      maxWidth: 480,
      body: Form(
        key: form,
        child: AppTextField(
          label: label,
          controller: controller,
          maxLength: 1000,
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
        ),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop()),
        AppButton(
          label: confirmLabel,
          onPressed: () {
            if (form.currentState!.validate()) Navigator.of(ctx).pop(controller.text.trim());
          },
        ),
      ],
    ),
  );
  controller.dispose();
  return value;
}

/// "Cập nhật thành tích vào hồ sơ": new belts for passed members, QR certificates,
/// then the certificate list (Excel with QR codes) opens in the preview.
Future<void> publishExamAndExport(BuildContext context, BeltExam exam) async {
  final ok = await confirmDialog(
    context,
    title: 'Cập nhật thành tích vào hồ sơ',
    message: 'Ghi cấp đai mới vào hồ sơ của mọi thành viên "Đạt", "Thủ khoa", "Á khoa" trong ${exam.name}, '
        'cấp giấy chứng nhận có mã QR và kết thúc kỳ thi?',
    confirmLabel: 'Cập nhật',
  );
  if (!ok || !context.mounted) return;
  final state = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final n = await state.publishExamResults(exam.id!);
    messenger.showSnackBar(SnackBar(content: Text('Đã cập nhật $n hồ sơ và cấp giấy chứng nhận.')));
    if (!context.mounted) return;
    // the clubs' view copies, made at once so they see the certificates in their members' profiles
    unawaited(makeECertificateViews(context, state.examById(exam.id) ?? exam));
    await showExamCertificates(context, state.examById(exam.id) ?? exam);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
  }
}

/// Excel (or Word / PDF) list of the exam's certificates, each row with its QR code.
Future<void> showExamCertificates(BuildContext context, BeltExam exam) => showExportPreview(
      context,
      table: examCertificatesExport(AppScope.read(context), exam),
      fileName: exportFileName(['giay chung nhan thang dai', exam.name]),
      initial: ExportFormat.excel,
    );

// ------------------------------------------------------------------ live statistics

/// Real-time numbers of one exam for federation staff (refreshed with the app's poll).
class ExamLiveStats extends StatefulWidget {
  final BeltExam exam;

  const ExamLiveStats({super.key, required this.exam});

  @override
  State<ExamLiveStats> createState() => _ExamLiveStatsState();
}

class _ExamLiveStatsState extends State<ExamLiveStats> {
  ExamStats? _stats;
  DateTime? _at;
  int _tick = -1;
  String? _loadedFor;

  Future<void> _load() async {
    final id = widget.exam.id!;
    try {
      final s = await AppScope.read(context).examStats(id);
      if (mounted && widget.exam.id == id) {
        setState(() {
          _stats = s;
          _at = DateTime.now();
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (_tick != state.pollTick || _loadedFor != widget.exam.id) {
      if (_loadedFor != widget.exam.id) _stats = null;
      _tick = state.pollTick;
      _loadedFor = widget.exam.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    final s = _stats;
    String n(int? v) => v?.toString() ?? '…';
    final belts = s == null
        ? const <MapEntry<String, int>>[]
        : (s.byBelt.entries.toList()..sort((a, b) => beltIndex(a.key).compareTo(beltIndex(b.key))));
    final honors = [
      if (s != null && s.top > 0) 'Thủ khoa: ${s.top}',
      if (s != null && s.runnerUp > 0) 'Á khoa: ${s.runnerUp}',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Số liệu trực tiếp · ${widget.exam.name}',
        note: _at == null ? 'Đang tải…' : 'Tự cập nhật mỗi phút · lần cuối ${formatDateTime(_at)}',
        trailing: AppOutlineButton(label: 'Làm mới', icon: Icons.refresh_rounded, compact: true, onPressed: _load),
      ),
      const SizedBox(height: 14),
      ResponsiveGrid(columns: isPhone(context) ? 2 : 4, children: [
        AppStatCard(label: 'Câu lạc bộ', value: n(s?.clubs), icon: Icons.apartment_outlined),
        AppStatCard(label: 'Thí sinh Nam / Nữ', value: s == null ? '…' : '${s.male} / ${s.female}', icon: Icons.people_outline_rounded),
        AppStatCard(label: 'Tổng thí sinh', value: n(s?.entries), icon: Icons.assignment_ind_outlined),
        AppStatCard(
          label: 'Đạt / Không đạt',
          value: s == null ? '…' : '${s.passed} / ${s.failed}',
          icon: Icons.verified_outlined,
          red: true,
        ),
      ]),
      if (belts.isNotEmpty || honors.isNotEmpty) ...[
        const SizedBox(height: 14),
        AppPanel(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final h in honors) AppPill(h),
            for (final e in belts) AppPill('Thi lên ${e.key}: ${e.value}'),
          ]),
        ),
      ],
    ]);
  }
}
