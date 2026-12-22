import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/tournaments/certificate_print.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// One candidate whose form the federation prints: the key it is ticked by, the entry, its certificate.
typedef ExamPrintEntry = ({String key, BeltExamEntry entry, Certificate? certificate});

/// Who gets [kind] for [exam]: the belt certificate for every pass that gives a belt (check levels
/// give none), the certificate of merit for every Thủ khoa. Highest level first, then by club and
/// name: the order the numbers are given in. An entry holding a valid belt certificate is printed even
/// when its result was changed after the certificate was issued: the certificate is what counts.
List<ExamPrintEntry> examPrintEntries(AppState s, BeltExam exam, CertificateFormKind kind) {
  final entries = [
    for (final e in s.examEntries)
      if (e.examId == exam.id &&
          !isExamCheckLevel(e.targetBelt) &&
          (kind == CertificateFormKind.beltHonor
              ? e.result == ExamResult.top
              : e.result.passes || s.certificateFor(forBelt: true, sourceId: e.id)?.revoked == false))
        e,
  ];
  int level(BeltExamEntry e) => kExamTargetBelts.indexOf(e.targetBelt);
  entries.sort((a, b) {
    final byLevel = level(b).compareTo(level(a));
    if (byLevel != 0) return byLevel;
    final byClub = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
    return byClub != 0 ? byClub : compareVi(a.fullName, b.fullName);
  });
  return [
    for (final e in entries)
      (
        key: e.id ?? e.fullName,
        entry: e,
        certificate: switch (s.certificateFor(forBelt: true, sourceId: e.id)) {
          final c? when !c.revoked => c,
          _ => null,
        },
      ),
  ];
}

/// Day and month as official papers write them: a day under 10 and January, February with a 0.
String _day(DateTime d) => d.day < 10 ? '0${d.day}' : '${d.day}';
String _month(DateTime d) => d.month <= 2 ? '0${d.month}' : '${d.month}';

/// What goes on [kind]'s form for [e].
CertificatePrintRow examPrintRow(
  AppState s,
  BeltExam exam,
  ExamPrintEntry e, {
  required String at,
  required DateTime? issued,
  required String decisionNo,
  required DateTime? decisionDate,
}) {
  final c = e.certificate;
  final unit = (c?.clubName?.trim().isNotEmpty ?? false) ? c!.clubName!.trim() : s.clubName(e.entry.clubId);
  return CertificatePrintRow({
    CertificateSlot.name: c?.fullName ?? e.entry.fullName,
    CertificateSlot.birthYear: '${e.entry.birthYear}',
    CertificateSlot.birthplace: at,
    CertificateSlot.unit: unit,
    CertificateSlot.examDate: formatDate(exam.examDate),
    CertificateSlot.venue: at,
    CertificateSlot.belt: examLevelName(e.entry.targetBelt),
    CertificateSlot.honor: switch (e.entry.result) {
      ExamResult.top => 'Danh hiệu: Thủ khoa',
      ExamResult.runnerUp => 'Danh hiệu: Á khoa',
      _ => '',
    },
    if (issued != null) ...{
      CertificateSlot.day: _day(issued),
      CertificateSlot.month: _month(issued),
      CertificateSlot.year: '${issued.year}',
    },
    CertificateSlot.decisionNo: decisionNo.trim(),
    if (decisionDate != null) CertificateSlot.decisionDate: formatDate(decisionDate),
    if (c?.serialNo != null) CertificateSlot.number: '${c!.serialNo}',
  }, qrLink: c == null ? null : certificateLink(c.code));
}

/// "In lên phôi" of a belt exam: the federation's belt certificates, or its certificates of merit
/// for Thủ khoa. Only those who manage exams print: printing numbers the belt certificates.
Future<void> showExamCertificatePrintDialog(BuildContext context, BeltExam exam, CertificateFormKind kind) async {
  final state = AppScope.read(context);
  await runWithFeedback(context, state.loadCertificateForms);
  if (!context.mounted) return;
  await showDialog(context: context, builder: (_) => _ExamPrintDialog(examId: exam.id!, kind: kind));
}

/// "Căn chỉnh vị trí in" of one of the federation's forms, kept once for every exam.
Future<void> showFederationFormLayout(BuildContext context, CertificateFormKind kind, CertificatePrintRow sample) {
  final state = AppScope.read(context);
  final form = state.certificateFormOf(kind);
  return showCertificateFormLayout(
    context,
    CertificateFormSetup(
      name: '${kind.label} của liên đoàn (dùng cho mọi kỳ thi)',
      layout: form.layout,
      formPath: form.formPath,
      sample: sample,
      saveLabel: 'Lưu cho liên đoàn',
      save: (layout, path) => state.saveCertificateForm(kind, layout, path),
      upload: (file) => state.uploadFederationCertificateForm(kind, file),
      formNote: 'Ảnh phôi trống cả trang (khổ A4), đã bỏ chữ ký và con dấu. Hiện làm nền ở đây để căn chỉnh, và làm nền của '
          'giấy chứng nhận bản điện tử trong hồ sơ thành viên (chữ và mã QR đặt đúng các vị trí này). Không bao giờ được in ra; '
          'chỉ Văn phòng Liên đoàn, Tổng thư ký, Chủ tịch và admin Liên đoàn xem được.',
    ),
  );
}

class _ExamPrintDialog extends StatefulWidget {
  final String examId;
  final CertificateFormKind kind;

  const _ExamPrintDialog({required this.examId, required this.kind});

  @override
  State<_ExamPrintDialog> createState() => _ExamPrintDialogState();
}

class _ExamPrintDialogState extends State<_ExamPrintDialog> {
  final _form = GlobalKey<FormState>();
  late final BeltExam _exam0 = AppScope.read(context).examById(widget.examId)!;
  late final _decisionNo = TextEditingController(text: _exam0.recognitionNo);
  late final _decisionDate = TextEditingController(text: _exam0.recognitionDate == null ? '' : formatDate(_exam0.recognitionDate));
  late final _issued = TextEditingController(text: formatDate(_exam0.recognitionDate ?? DateTime.now()));
  final _at = TextEditingController(text: kCertificatePlaceDefault);
  String? _level;
  Set<String>? _picked;
  bool _busy = false;

  /// The next number of the issue year's series, as last read (belt certificates only).
  int? _series;
  int? _seriesYear;
  bool _seriesLoaded = false;

  bool get _belt => widget.kind == CertificateFormKind.belt;

  @override
  void initState() {
    super.initState();
    _issued.addListener(_loadSeries);
    _loadSeries();
  }

  @override
  void dispose() {
    _issued.removeListener(_loadSeries);
    for (final c in [_decisionNo, _decisionDate, _issued, _at]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _year => (parseDate(_issued.text) ?? DateTime.now()).year;

  Future<void> _loadSeries() async {
    if (!_belt) return;
    final year = _year;
    if (year == _seriesYear && _seriesLoaded) return;
    _seriesYear = year;
    final next = await AppScope.read(context).certificateSeriesNext(year);
    if (mounted && year == _seriesYear) {
      setState(() {
        _series = next;
        _seriesLoaded = true;
      });
    }
  }

  Future<void> _setSeries() async {
    final year = _year;
    final next = await showDialog<int>(context: context, builder: (_) => _SeriesDialog(year: year, current: _series));
    if (next == null || !mounted) return;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).setCertificateSeries(year, next),
      success: 'Số giấy tiếp theo năm $year: $next.',
    );
    if (ok && mounted) {
      _seriesLoaded = false;
      await _loadSeries();
    }
  }

  List<CertificatePrintRow> _rows(AppState state, BeltExam exam, List<ExamPrintEntry> entries) => [
        for (final e in entries)
          examPrintRow(
            state,
            exam,
            e,
            at: _at.text.trim(),
            issued: parseDate(_issued.text),
            decisionNo: _decisionNo.text,
            decisionDate: parseDate(_decisionDate.text),
          ),
      ];

  Future<void> _print(BeltExam exam, List<ExamPrintEntry> chosen, {bool test = false}) async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    setState(() => _busy = true);
    var entries = chosen;
    final ok = test ||
        await runWithFeedback(context, () async {
          await state.saveExamRecognition(exam, _decisionNo.text, parseDate(_decisionDate.text));
          final fresh = [for (final e in chosen) if (e.certificate case final c? when c.serialNo == null) c.code];
          if (_belt && fresh.isNotEmpty) await state.numberBeltCertificates(fresh, _year);
          // read again: the numbers just given, the decision just saved
          final now = {for (final e in examPrintEntries(state, state.examById(exam.id) ?? exam, widget.kind)) e.key: e};
          entries = [for (final e in chosen) now[e.key] ?? e];
        });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    if (_belt && !test) _loadSeries();
    final layout = state.certificateFormOf(widget.kind).layout;
    final (dx, dy) = state.certificateOffset;
    final rows = _rows(state, state.examById(exam.id) ?? exam, entries);
    if (!mounted) return;
    await showPdfPreview(
      context,
      title: test ? 'Trang thử: in trên giấy trắng' : 'In ${rows.length} ${widget.kind.label.toLowerCase()} lên phôi',
      subtitle: test
          ? 'Đặt tờ in chồng lên phôi, soi trước ánh sáng để xem chữ có vào đúng dòng không.'
          : 'Chỉ có chữ và mã QR, không có khung, chữ ký hay con dấu: in thẳng lên phôi của liên đoàn.',
      fileName: exportFileName([test ? 'trang thu phoi' : widget.kind.label, exam.name]),
      note: certificatePrintNote(landscape: layout.landscape),
      build: () async => layout.toPdf(test ? rows.take(1).toList() : rows, await certificatePrintFonts(), dx: dx, dy: dy, test: test),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final exam = state.examById(widget.examId) ?? _exam0;
    final kind = widget.kind;
    final all = examPrintEntries(state, exam, kind);
    final levels = [for (final b in kExamTargetBelts.reversed) if (all.any((e) => e.entry.targetBelt == b)) b];
    final level = levels.contains(_level) ? _level : null;
    final shown = [for (final e in all) if (level == null || e.entry.targetBelt == level) e];
    final picked = _picked ?? {for (final e in all) e.key};
    final chosen = [for (final e in all) if (picked.contains(e.key)) e];
    final unnumbered = _belt ? chosen.where((e) => e.certificate != null && e.certificate!.serialNo == null).length : 0;
    final withoutQr = chosen.where((e) => e.certificate == null).length;
    final allShownPicked = shown.isNotEmpty && shown.every((e) => picked.contains(e.key));
    final (dx, dy) = state.certificateOffset;
    // the first person as sample, with the demo values where a line is still empty (no number or
    // decision yet), so every line shows on the alignment screen
    final first = all.isEmpty ? null : _rows(state, exam, [all.first]).first;
    final sample = first == null
        ? kind.sample
        : CertificatePrintRow(
            {...kind.sample.values, for (final MapEntry(:key, :value) in first.values.entries) if (value.isNotEmpty) key: value},
            qrLink: first.qrLink ?? kind.sample.qrLink,
          );
    final phone = isPhone(context);
    Widget pair(Widget a, Widget b) => phone
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

    return AppDialog(
      key: ValueKey('exam-print:${kind.value}'),
      title: 'In ${kind.label.toLowerCase()} lên phôi',
      subtitle: '${exam.name} · ${kind == CertificateFormKind.belt ? 'mọi võ sinh đạt (trừ cấp kiểm tra)' : 'các võ sinh Thủ khoa'}; '
          'trang chỉ in chữ vào chỗ trống của phôi',
      maxWidth: 860,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (all.isEmpty)
            AppNotice(kind == CertificateFormKind.belt ? 'Kỳ thi chưa có võ sinh nào đạt để in.' : 'Kỳ thi chưa có Thủ khoa nào.')
          else ...[
            if (withoutQr > 0)
              const AppNotice(
                'Một số võ sinh chưa có giấy chứng nhận (chưa cập nhật thành tích vào hồ sơ): giấy in ra sẽ thiếu mã QR '
                'và số giấy.',
              ),
            const SizedBox(height: 12),
            CertificateOffsetLine(dx: dx, dy: dy, onLayout: () => showFederationFormLayout(context, kind, sample)),
            const SizedBox(height: 14),
            pair(
              AppField(
                label: 'Số quyết định công nhận',
                child: TextFormField(
                  key: const ValueKey('exam-print-decision-no'),
                  controller: _decisionNo,
                  style: AppTextStyle.input,
                  maxLength: 40,
                  decoration: const InputDecoration(counterText: '', hintText: 'VD: 125'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              DateField(key: const ValueKey('exam-print-decision-date'), label: 'Ngày quyết định', controller: _decisionDate),
            ),
            const SizedBox(height: 12),
            pair(
              DateField(
                key: const ValueKey('exam-print-issued'),
                label: 'Ngày cấp ("Lâm Đồng, ngày … tháng … năm …")',
                controller: _issued,
                required: true,
              ),
              AppField(
                label: 'Tại (at): nơi sinh và nơi thi',
                child: TextFormField(
                  key: const ValueKey('exam-print-at'),
                  controller: _at,
                  style: AppTextStyle.input,
                  maxLength: 60,
                  decoration: const InputDecoration(counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
            if (_belt) ...[const SizedBox(height: 12), _seriesLine(state)],
            const SizedBox(height: 14),
            if (levels.length > 1) ...[
              AppDropdown<String?>(
                label: 'Cấp đai',
                value: level,
                items: [(null, 'Tất cả cấp đai (${all.length} người)'), for (final b in levels) (b, examLevelName(b))],
                onChanged: (v) => setState(() => _level = v),
              ),
              const SizedBox(height: 8),
            ],
            CheckboxListTile(
              key: const ValueKey('exam-print-all'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: allShownPicked,
              title: Text('Chọn ${level == null ? 'tất cả' : 'cả'} ${shown.length} người', style: AppTextStyle.label),
              onChanged: (v) => setState(() {
                final next = {...picked};
                for (final e in shown) {
                  v == true ? next.add(e.key) : next.remove(e.key);
                }
                _picked = next;
              }),
            ),
            const Divider(height: 1, color: UIColor.line),
            for (final e in shown)
              CheckboxListTile(
                key: ValueKey('exam-print:${e.key}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: picked.contains(e.key),
                onChanged: (v) => setState(() => _picked = v == true ? {...picked, e.key} : ({...picked}..remove(e.key))),
                title: Text(e.entry.fullName, style: AppTextStyle.bodyStrong),
                subtitle: Text(
                  [
                    state.clubName(e.entry.clubId),
                    'sinh ${e.entry.birthYear}',
                    examLevelName(e.entry.targetBelt),
                    if (e.entry.result == ExamResult.top) 'Thủ khoa' else if (e.entry.result == ExamResult.runnerUp) 'Á khoa',
                    if (_belt && e.certificate?.serialNo != null) 'Số ${e.certificate!.serialLabel}',
                    if (_belt && e.certificate != null && e.certificate!.serialNo == null) 'chưa có số',
                    if (e.certificate == null) 'chưa có mã QR',
                  ].join(' · '),
                  style: AppTextStyle.small,
                ),
                secondary: Icon(
                  kind == CertificateFormKind.belt ? Icons.workspace_premium_outlined : Icons.emoji_events_outlined,
                  color: e.entry.result == ExamResult.top ? UIColor.medalGold : UIColor.iconMuted,
                ),
              ),
          ],
        ]),
      ),
      actions: [
        AppOutlineButton(
          key: const ValueKey('exam-print-layout'),
          label: 'Căn chỉnh vị trí in',
          icon: Icons.tune_rounded,
          onPressed: () => showFederationFormLayout(context, kind, sample),
        ),
        AppOutlineButton(
          key: const ValueKey('exam-print-test'),
          label: 'In trang thử',
          icon: Icons.grid_on_rounded,
          onPressed: _busy ? null : () => _print(exam, chosen.take(1).toList(), test: true),
        ),
        AppButton(
          key: const ValueKey('exam-print-go'),
          label: chosen.isEmpty
              ? 'In ${kind.label.toLowerCase()}'
              : 'In ${chosen.length} giấy${unnumbered > 0 ? ' ($unnumbered cấp số mới)' : ''}',
          icon: Icons.print_rounded,
          loading: _busy,
          onPressed: chosen.isEmpty || _busy || (unnumbered > 0 && _seriesLoaded && _series == null) ? null : () => _print(exam, chosen),
        ),
      ],
    );
  }

  /// The next number of the issue year, and a way to set it from the federation's book.
  Widget _seriesLine(AppState state) {
    final year = _year;
    final text = !_seriesLoaded
        ? 'Đang đọc sổ cấp số…'
        : _series == null
            ? 'Năm $year chưa có số giấy tiếp theo. Bấm "Đặt số tiếp theo" và nhập số kế tiếp trong sổ cấp giấy chứng nhận '
                'của liên đoàn: trang sẽ đánh số tiếp từ đó, mỗi giấy giữ nguyên số khi in lại.'
            : 'Giấy in lần đầu nhận số tiếp theo của năm $year, bắt đầu từ ${_series!} ("Số (Number): ${_series!}/$year/LĐK"). '
                'Giấy đã có số giữ nguyên số khi in lại.';
    return Container(
      key: const ValueKey('exam-series'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _seriesLoaded && _series == null ? UIColor.deadlineBg : UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        const Icon(Icons.numbers_rounded, size: 20, color: UIColor.iconMuted),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: AppTextStyle.small.copyWith(color: UIColor.textBody))),
        TextButton(
          key: const ValueKey('exam-series-set'),
          onPressed: state.canManageExams ? _setSeries : null,
          child: Text(
            _series == null ? 'Đặt số tiếp theo' : 'Đổi số',
            style: AppTextStyle.label.copyWith(color: UIColor.red),
          ),
        ),
      ]),
    );
  }
}

/// Asks for the next number of [year]'s series.
class _SeriesDialog extends StatefulWidget {
  final int year;
  final int? current;

  const _SeriesDialog({required this.year, required this.current});

  @override
  State<_SeriesDialog> createState() => _SeriesDialogState();
}

class _SeriesDialogState extends State<_SeriesDialog> {
  final _form = GlobalKey<FormState>();
  late final _next = TextEditingController(text: widget.current?.toString() ?? '');

  @override
  void dispose() {
    _next.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(int.parse(_next.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Số giấy chứng nhận tiếp theo năm ${widget.year}',
        subtitle: 'Số in ở "Số (Number): … /${widget.year}/LĐK" của giấy in lần đầu tiếp theo.',
        maxWidth: 460,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              'Xem số cuối cùng đã cấp trong sổ của liên đoàn năm ${widget.year} và nhập số kế tiếp. Số phải lớn hơn mọi số trang '
              'đã cấp trong năm.',
              style: AppTextStyle.small.copyWith(color: UIColor.textBody),
            ),
            const SizedBox(height: 12),
            AppField(
              label: 'Số tiếp theo',
              child: TextFormField(
                key: const ValueKey('exam-series-next'),
                controller: _next,
                autofocus: true,
                style: AppTextStyle.input,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  return n == null || n < 1 || n > 9999999 ? 'Nhập một số từ 1 trở lên.' : null;
                },
                onFieldSubmitted: (_) => _save(),
              ),
            ),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('exam-series-save'), label: 'Lưu', icon: Icons.save_outlined, onPressed: _save),
        ],
      );
}
