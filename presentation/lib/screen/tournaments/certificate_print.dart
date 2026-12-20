import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart' show placeColor;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// One certificate to print: the key it is ticked by, the key its print mark is kept under (the
/// result and the name, the same before and after the results go into profiles), the result it
/// comes from, and what goes on the form.
typedef CertificatePrintEntry = ({String key, String printKey, TournamentResult result, CertificatePrintRow row});

/// What to print on [t]'s certificate forms: one per certificate issued (every member of a team),
/// or one per result while the results are not written into profiles yet (then without a QR code).
/// Categories come in the order their results were entered, as on the results sheet.
List<CertificatePrintEntry> certificatePrintEntries(AppState s, Tournament t) {
  final order = resultCategoryOrder(s, t);
  final results = s.resultsOf(t.id)
    ..sort((a, b) {
      final c = order.indexOf(a.category).compareTo(order.indexOf(b.category));
      return c != 0 ? c : a.place.compareTo(b.place);
    });
  final out = <CertificatePrintEntry>[];
  for (final r in results) {
    CertificatePrintEntry entry(Certificate? c) => (
          key: c?.code ?? 'result:${r.id}',
          printKey: '${r.id}|${c?.fullName ?? r.fullName}',
          result: r,
          row: CertificatePrintRow.achievement(
            name: c?.fullName ?? r.fullName,
            unit: (r.clubName?.trim().isNotEmpty ?? false) ? r.clubName!.trim() : (c?.clubName ?? s.clubName(r.clubId)),
            achievement: r.medal.label,
            category: t.categoryLabel(r.category),
            qrLink: c == null || c.revoked ? null : certificateLink(c.code),
          ),
        );
    final members = s.certificates.where((c) => !c.forBelt && !c.revoked && c.resultId == r.id).toList()
      ..sort((a, b) => compareVi(a.fullName, b.fullName));
    if (members.isEmpty) {
      out.add(entry(s.certificateFor(forBelt: false, sourceId: r.id)));
    } else {
      out.addAll(members.map(entry));
    }
  }
  return out;
}

/// How to print onto a form of that orientation.
String certificatePrintNote({required bool landscape}) =>
    'Khi in: khổ A4 ${landscape ? 'ngang' : 'dọc'}, tỉ lệ 100% (Kích thước thực / Actual size, không chọn "Vừa trang"), '
    'lề "Không". Đặt phôi vào khay đúng chiều, in thử một tờ trước khi in cả xấp.';

String _mm(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} mm';

/// "In lên phôi": ticks who to print, then makes a PDF of the fill-in text and QR codes only.
Future<void> showCertificatePrintDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _PrintDialog(tournamentId: t.id!));

class _PrintDialog extends StatefulWidget {
  final String tournamentId;

  const _PrintDialog({required this.tournamentId});

  @override
  State<_PrintDialog> createState() => _PrintDialogState();
}

class _PrintDialogState extends State<_PrintDialog> {
  String? _category;

  /// The ticks the user changed; null = the default (every certificate not printed yet).
  Set<String>? _picked;

  /// The print marks could not be read: everything reads as not printed.
  bool _marksFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMarks());
  }

  Future<void> _loadMarks() async {
    try {
      await AppScope.read(context).loadCertificatePrints(widget.tournamentId);
    } catch (_) {
      if (mounted) setState(() => _marksFailed = true);
    }
  }

  /// Prints [entries]; once "In" or "Tải PDF" is pressed they are marked as printed, so the next
  /// time they are not ticked. A test page marks nothing.
  Future<void> _print(Tournament t, List<CertificatePrintEntry> entries, {bool test = false}) async {
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final (dx, dy) = state.certificateOffset;
    final layout = t.certificatePrint;
    final rows = [for (final e in entries) e.row];
    var marked = false;
    await showPdfPreview(
      context,
      title: test ? 'Trang thử: in trên giấy trắng' : 'In ${rows.length} giấy chứng nhận lên phôi',
      subtitle: test
          ? 'Đặt tờ in chồng lên phôi, soi trước ánh sáng để xem chữ có vào đúng dòng không.'
          : 'Chỉ có chữ và mã QR, không có khung: in thẳng lên phôi của giải. '
              'Bấm "In" hoặc "Tải PDF" là các giấy này được ghi "đã in" và lần sau không được chọn sẵn.',
      fileName: exportFileName([test ? 'trang thu phoi' : 'giay chung nhan', t.name]),
      note: certificatePrintNote(landscape: layout.landscape),
      build: () async => layout.toPdf(rows, await certificatePrintFonts(), dx: dx, dy: dy, test: test),
      onSent: test
          ? null
          : () async {
              if (marked) return;
              marked = true;
              try {
                await state.markCertificatesPrinted(t.id!, [for (final e in entries) e.printKey]);
              } catch (e) {
                marked = false;
                messenger.showSnackBar(SnackBar(
                  content: Text('Chưa ghi được "đã in": ${AppException.from(e).message}'),
                  backgroundColor: UIColor.redText,
                ));
              }
            },
    );
    // the ticks go back to the default: what was just printed is no longer picked
    if (marked && mounted) setState(() => _picked = null);
  }

  Future<void> _unmark(Tournament t, List<CertificatePrintEntry> entries) async {
    final ok = await confirmDialog(
      context,
      title: 'Bỏ đánh dấu đã in',
      message: '${entries.length} giấy đang chọn sẽ được coi là chưa in, và được chọn sẵn ở lần in sau.',
      confirmLabel: 'Bỏ đánh dấu',
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    await runWithFeedback(context, () => state.unmarkCertificatesPrinted(t.id!, [for (final e in entries) e.printKey]));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournamentId);
    if (t == null) return AppDialog(title: 'In giấy chứng nhận', body: Text('Không tìm thấy giải đấu.', style: AppTextStyle.muted));
    final all = certificatePrintEntries(state, t);
    // in the order the forms print (results as they came in)
    final categories = {for (final e in all) e.result.category}.toList();
    final category = categories.contains(_category) ? _category : null;
    final shown = [for (final e in all) if (category == null || e.result.category == category) e];
    final marks = state.certificatePrintsOf(t.id);
    final marksReady = marks != null || _marksFailed;
    DateTime? printedAt(CertificatePrintEntry e) => marks?[e.printKey];
    final printed = all.where((e) => printedAt(e) != null).length;
    // by default only what has not been printed yet is ticked
    final picked = _picked ?? {for (final e in all) if (printedAt(e) == null) e.key};
    final chosen = [for (final e in all) if (picked.contains(e.key)) e];
    final chosenPrinted = [for (final e in chosen) if (printedAt(e) != null) e];
    final withoutQr = chosen.where((e) => e.row.qrLink == null).length;
    final (dx, dy) = state.certificateOffset;
    final allShownPicked = shown.isNotEmpty && shown.every((e) => picked.contains(e.key));
    return AppDialog(
      key: const ValueKey('certificate-print'),
      title: 'In giấy chứng nhận lên phôi',
      subtitle: '${t.name} · trang chỉ in họ tên, đơn vị, thành tích, nội dung và mã QR vào chỗ trống của phôi',
      maxWidth: 820,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (all.isEmpty)
          const AppNotice('Giải đấu chưa có kết quả nào để in.')
        else ...[
          if (all.any((e) => e.row.qrLink == null))
            const AppNotice(
              'Một số giấy chưa có mã QR: bấm "Cập nhật thành tích vào hồ sơ" để cấp mã, rồi mở lại mục này. '
              'Nội dung đồng đội được in cho từng thành viên sau khi cập nhật.',
            ),
          const SizedBox(height: 12),
          CertificateOffsetLine(dx: dx, dy: dy, onLayout: () => showCertificateLayoutDialog(context, t)),
          const SizedBox(height: 14),
          AppDropdown<String?>(
            label: 'Nội dung',
            value: category,
            items: [(null, 'Tất cả nội dung (${all.length} giấy)'), for (final c in categories) (c, t.categoryLabel(c))],
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 8),
          if (!marksReady)
            const LinearProgressIndicator(key: ValueKey('certificate-print-marks-loading'))
          else if (_marksFailed)
            Text('Chưa đọc được danh sách giấy đã in: mọi giấy đều được chọn sẵn.', style: AppTextStyle.small.copyWith(color: UIColor.redText))
          else if (printed > 0)
            Text(
              key: const ValueKey('certificate-print-printed'),
              'Đã in $printed/${all.length} giấy. Giấy đã in không được chọn sẵn; muốn in lại thì tick vào giấy đó.',
              style: AppTextStyle.small,
            ),
          CheckboxListTile(
            key: const ValueKey('certificate-print-all'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: allShownPicked,
            title: Text(category == null ? 'Chọn tất cả ${shown.length} giấy' : 'Chọn cả ${shown.length} giấy của nội dung này',
                style: AppTextStyle.label),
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
              key: ValueKey('certificate-print:${e.key}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: picked.contains(e.key),
              onChanged: (v) => setState(() => _picked = v == true ? {...picked, e.key} : ({...picked}..remove(e.key))),
              title: Text(e.row.name, style: AppTextStyle.bodyStrong),
              subtitle: Text(
                [
                  e.row[CertificateSlot.unit],
                  e.row[CertificateSlot.achievement],
                  e.row[CertificateSlot.category],
                  if (e.row.qrLink == null) 'chưa có mã QR',
                  if (printedAt(e) case final at?) 'đã in ${formatDateTime(at)}',
                ].join(' · '),
                style: AppTextStyle.small,
              ),
              secondary: Row(mainAxisSize: MainAxisSize.min, children: [
                if (printedAt(e) != null)
                  Padding(
                    key: ValueKey('certificate-printed:${e.key}'),
                    padding: const EdgeInsets.only(right: 8),
                    child: const AppPill('Đã in'),
                  ),
                Icon(Icons.military_tech_rounded, color: placeColor(e.result.place)),
              ]),
            ),
        ],
      ]),
      actions: [
        AppOutlineButton(
          key: const ValueKey('certificate-layout'),
          label: 'Căn chỉnh vị trí in',
          icon: Icons.tune_rounded,
          onPressed: () => showCertificateLayoutDialog(context, t),
        ),
        AppOutlineButton(
          key: const ValueKey('certificate-test-page'),
          label: 'In trang thử',
          icon: Icons.grid_on_rounded,
          onPressed: () => _print(t, chosen.take(1).toList(), test: true),
        ),
        if (chosenPrinted.isNotEmpty)
          AppOutlineButton(
            key: const ValueKey('certificate-unmark'),
            label: 'Bỏ đánh dấu đã in (${chosenPrinted.length})',
            icon: Icons.restart_alt_rounded,
            onPressed: () => _unmark(t, chosenPrinted),
          ),
        AppButton(
          key: const ValueKey('certificate-print-go'),
          label: chosen.isEmpty ? 'In giấy chứng nhận' : 'In ${chosen.length} giấy${withoutQr > 0 ? ' ($withoutQr chưa có QR)' : ''}',
          icon: Icons.print_rounded,
          onPressed: chosen.isEmpty || !marksReady ? null : () => _print(t, chosen),
        ),
      ],
    );
  }
}

/// This computer's printer offset, with a way to the layout screen.
class CertificateOffsetLine extends StatelessWidget {
  final double dx;
  final double dy;
  final VoidCallback onLayout;

  const CertificateOffsetLine({super.key, required this.dx, required this.dy, required this.onLayout});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: UIColor.surfaceSoft, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          const Icon(Icons.print_outlined, size: 20, color: UIColor.iconMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              dx == 0 && dy == 0
                  ? 'Máy in của máy tính này chưa được căn lệch. Nên in một trang thử trước.'
                  : 'Máy in của máy tính này được bù lệch: ngang ${_mm(dx)}, dọc ${_mm(dy)}.',
              style: AppTextStyle.small.copyWith(color: UIColor.textBody),
            ),
          ),
          TextButton(onPressed: onLayout, child: Text('Căn chỉnh', style: AppTextStyle.label.copyWith(color: UIColor.red))),
        ]),
      );
}

// ------------------------------------------------------------------ layout screen

/// What the layout window edits: one form's layout and picture, and how they are kept.
class CertificateFormSetup {
  /// Shown under the title: the tournament, or the federation's form.
  final String name;
  final CertificatePrintLayout layout;
  final String? formPath;

  /// The text shown on the page while moving the lines.
  final CertificatePrintRow sample;
  final String saveLabel;
  final Future<void> Function(CertificatePrintLayout layout, String? formPath) save;
  final Future<String> Function(PickedFile file) upload;

  /// What the form picture is for, under "Ảnh phôi trống" (a default for the tournaments' forms).
  final String? formNote;

  const CertificateFormSetup({
    required this.name,
    required this.layout,
    required this.formPath,
    required this.sample,
    required this.saveLabel,
    required this.save,
    required this.upload,
    this.formNote,
  });
}

/// "Căn chỉnh vị trí in" for [t]'s achievement certificates: the layout is kept per tournament.
Future<void> showCertificateLayoutDialog(BuildContext context, Tournament t) {
  final state = AppScope.read(context);
  final entries = certificatePrintEntries(state, t);
  return showCertificateFormLayout(
    context,
    CertificateFormSetup(
      name: t.name,
      layout: t.certificatePrint,
      formPath: t.certificateFormPath,
      sample: entries.isEmpty ? CertificateFormKind.achievement.sample : entries.first.row,
      saveLabel: 'Lưu cho giải này',
      save: (layout, path) => state.saveCertificateSetup(state.tournamentById(t.id) ?? t, layout, path),
      upload: (file) => state.uploadCertificateForm(t, file),
    ),
  );
}

/// "Căn chỉnh vị trí in": moves each line and the QR code over a picture of the blank form, saved
/// with [setup], and sets this computer's printer offset, kept on the computer.
Future<void> showCertificateFormLayout(BuildContext context, CertificateFormSetup setup) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LayoutDialog(setup: setup),
    );

class _LayoutDialog extends StatefulWidget {
  final CertificateFormSetup setup;

  const _LayoutDialog({required this.setup});

  @override
  State<_LayoutDialog> createState() => _LayoutDialogState();
}

class _LayoutDialogState extends State<_LayoutDialog> {
  CertificateFormSetup get _s => widget.setup;
  late CertificatePrintLayout _layout = _s.layout;
  late String? _formPath = _s.formPath;
  String? _formUrl;

  /// A picture uploaded here and not saved yet (deleted when the dialog closes unsaved).
  String? _uploaded;
  CertificateSlot _slot = CertificateSlot.name;
  bool _saving = false;
  bool _uploading = false;
  final _focus = FocusNode();

  bool get _dirty => _layout.toJson().toString() != _s.layout.toJson().toString() || _formPath != _s.formPath;

  @override
  void initState() {
    super.initState();
    _resolveForm();
    PrintFaces.loadSerif().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _resolveForm() async {
    final path = _formPath;
    final url = path == null ? null : await AppScope.read(context).certificateFormUrl(path);
    if (mounted && path == _formPath) setState(() => _formUrl = url);
  }

  CertificatePrintRow get _sample => _s.sample;

  void _set(CertificatePrintLayout l) => setState(() => _layout = l);

  void _move(CertificateSlot slot, double dx, double dy) {
    final p = _layout.place(slot);
    double round(double v) => (v * 10).roundToDouble() / 10;
    _set(_layout.withPlace(
      slot,
      p.copyWith(x: round((p.x + dx).clamp(0, _layout.pageWidth)), y: round((p.y + dy).clamp(0, _layout.pageHeight))),
    ));
  }

  Future<void> _pickForm() async {
    final file = await pickFile(accept: 'image/jpeg,image/png', maxBytes: 5 * 1024 * 1024);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    final state = AppScope.read(context);
    final ok = await runWithFeedback(context, () async {
      final path = await _s.upload(file);
      if (_uploaded != null) await state.discardCertificateForm(_uploaded!);
      _uploaded = path;
      _formPath = path;
    });
    if (!mounted) return;
    setState(() => _uploading = false);
    if (ok) _resolveForm();
  }

  Future<void> _removeForm() async {
    final state = AppScope.read(context);
    if (_uploaded != null) await state.discardCertificateForm(_uploaded!);
    _uploaded = null;
    setState(() {
      _formPath = null;
      _formUrl = null;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => _s.save(_layout, _formPath),
      success: 'Đã lưu vị trí in.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      _uploaded = null;
      Navigator.of(context).pop();
    }
  }

  Future<void> _close() async {
    if (_saving) return;
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ các thay đổi?',
        message: 'Vị trí in và ảnh phôi vừa đổi chưa được lưu sẽ mất.',
        confirmLabel: 'Bỏ thay đổi',
      );
      if (!ok || !mounted) return;
    }
    if (_uploaded != null) await AppScope.read(context).discardCertificateForm(_uploaded!);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _testPage() async {
    final (dx, dy) = AppScope.read(context).certificateOffset;
    final layout = _layout;
    final sample = _sample;
    await showPdfPreview(
      context,
      title: 'Trang thử: in trên giấy trắng',
      subtitle: 'Theo vị trí đang chỉnh (kể cả khi chưa lưu) và độ lệch máy in của máy này.',
      fileName: exportFileName(['trang thu phoi', _s.name]),
      note: certificatePrintNote(landscape: layout.landscape),
      build: () async => layout.toPdf([sample], await certificatePrintFonts(), dx: dx, dy: dy, test: true),
    );
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final step = HardwareKeyboard.instance.isShiftPressed ? 2.0 : 0.5;
    final move = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => (-step, 0.0),
      LogicalKeyboardKey.arrowRight => (step, 0.0),
      LogicalKeyboardKey.arrowUp => (0.0, -step),
      LogicalKeyboardKey.arrowDown => (0.0, step),
      _ => null,
    };
    if (move == null) return KeyEventResult.ignored;
    _move(_slot, move.$1, move.$2);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= 980;
    // a portrait form stays within about three quarters of the window's height
    final maxCanvas = _layout.landscape ? double.infinity : screen.height * 0.75 * _layout.pageWidth / _layout.pageHeight;
    final canvas = Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxCanvas),
          child: _FormCanvas(
            key: const ValueKey('certificate-canvas'),
            layout: _layout,
            row: _sample,
            formUrl: _formUrl,
            selected: _slot,
            onSelect: (s) {
              _focus.requestFocus();
              setState(() => _slot = s);
            },
            onDrag: (s, dx, dy) => _move(s, dx, dy),
          ),
        ),
      ),
    );
    final controls = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _slotPicker(),
      const SizedBox(height: 10),
      _slotControls(),
      const SizedBox(height: 16),
      const Divider(height: 1, color: UIColor.line),
      const SizedBox(height: 14),
      _lookControls(),
      const SizedBox(height: 16),
      const Divider(height: 1, color: UIColor.line),
      const SizedBox(height: 14),
      _formControls(),
      const SizedBox(height: 16),
      const Divider(height: 1, color: UIColor.line),
      const SizedBox(height: 14),
      _offsetControls(state),
    ]);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('certificate-layout-dialog'),
        title: 'Căn chỉnh vị trí in ${_layout.kind == CertificateFormKind.beltHonor ? 'giấy khen' : 'giấy chứng nhận'}',
        subtitle: '${_s.name} · bấm vào một dòng rồi kéo, hoặc dùng các nút / phím mũi tên (0,5 mm; giữ Shift: 2 mm)',
        maxWidth: 1240,
        body: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: canvas),
                const SizedBox(width: 20),
                SizedBox(width: 330, child: controls),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [canvas, const SizedBox(height: 18), controls]),
        actions: [
          AppOutlineButton(
            key: const ValueKey('certificate-layout-reset'),
            label: 'Khôi phục mặc định',
            icon: Icons.restart_alt_rounded,
            onPressed: () => _set(CertificatePrintLayout.standardFor(_layout.kind)),
          ),
          AppOutlineButton(
            key: const ValueKey('certificate-layout-test'),
            label: 'In trang thử',
            icon: Icons.grid_on_rounded,
            onPressed: _testPage,
          ),
          AppOutlineButton(label: 'Hủy', onPressed: _close),
          AppButton(
            key: const ValueKey('certificate-layout-save'),
            label: _s.saveLabel,
            icon: Icons.save_outlined,
            loading: _saving,
            onPressed: _saving || _uploading ? null : _save,
          ),
        ],
      ),
    );
  }

  Widget _slotPicker() => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final s in _layout.slots)
          ChoiceChip(
            key: ValueKey('certificate-slot:${s.value}'),
            label: Text(s.label, style: AppTextStyle.label),
            selected: _slot == s,
            showCheckmark: false,
            onSelected: (_) => setState(() => _slot = s),
          ),
      ]);

  Widget _stepper(String label, String value, VoidCallback onLess, VoidCallback onMore, {String? keyName}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: AppTextStyle.small.copyWith(color: UIColor.textBody))),
          IconButton(
            key: keyName == null ? null : ValueKey('$keyName-less'),
            onPressed: onLess,
            icon: const Icon(Icons.remove_rounded, size: 18),
            visualDensity: VisualDensity.compact,
            tooltip: 'Giảm',
          ),
          SizedBox(
            width: 74,
            child: Text(value, textAlign: TextAlign.center, style: AppTextStyle.label.copyWith(color: UIColor.ink)),
          ),
          IconButton(
            key: keyName == null ? null : ValueKey('$keyName-more'),
            onPressed: onMore,
            icon: const Icon(Icons.add_rounded, size: 18),
            visualDensity: VisualDensity.compact,
            tooltip: 'Tăng',
          ),
        ]),
      );

  Widget _slotControls() {
    final s = _slot;
    final p = _layout.place(s);
    String n(double v, [String unit = 'mm']) => '${v.toStringAsFixed(1).replaceAll('.', ',')} $unit';
    void put(CertificatePlace next) => _set(_layout.withPlace(s, next));
    // steppers change the place as it is at the tap, not at the build
    void change(CertificatePlace Function(CertificatePlace now) f) => _set(_layout.withPlace(s, f(_layout.place(s))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _stepper(
          switch (s.isText ? p.align : CertificateAlign.left) {
            CertificateAlign.left => 'Cách mép trái',
            CertificateAlign.center => 'Tâm dòng, cách mép trái',
            CertificateAlign.right => 'Cuối dòng, cách mép trái',
          },
          n(p.x),
          () => _move(s, -0.5, 0), () => _move(s, 0.5, 0),
          keyName: 'certificate-x'),
      _stepper(s.isText ? 'Chân chữ, cách mép trên' : 'Mép trên, cách mép trên giấy', n(p.y), () => _move(s, 0, -0.5),
          () => _move(s, 0, 0.5),
          keyName: 'certificate-y'),
      if (s.isText) ...[
        _stepper('Cỡ chữ', n(p.size, 'pt'), () => change((q) => q.copyWith(size: (q.size - 0.5).clamp(6, 48))),
            () => change((q) => q.copyWith(size: (q.size + 0.5).clamp(6, 48))),
            keyName: 'certificate-size'),
        // 1 mm steps for the short lines (day, month), 5 mm for the others
        _stepper('Dài tối đa (chữ tự co)', n(p.width),
            () => change((q) => q.copyWith(width: (q.width - (q.width <= 20 ? 1 : 5)).clamp(2, 400))),
            () => change((q) => q.copyWith(width: (q.width + (q.width < 20 ? 1 : 5)).clamp(2, 400)))),
        const SizedBox(height: 4),
        SegmentedButton<CertificateAlign>(
          segments: [
            for (final a in CertificateAlign.values) ButtonSegment(value: a, label: Text(a.label, style: AppTextStyle.label)),
          ],
          selected: {p.align},
          showSelectedIcon: false,
          onSelectionChanged: (v) {
            // keep the line's room where it is on the page when the alignment changes
            final left = p.align.leftOf(p.x, p.width);
            final x = switch (v.first) {
              CertificateAlign.left => left,
              CertificateAlign.center => left + p.width / 2,
              CertificateAlign.right => left + p.width,
            };
            put(p.copyWith(align: v.first, x: x.clamp(0, _layout.pageWidth)));
          },
        ),
      ] else
        _stepper('Cạnh mã QR', n(p.size), () => change((q) => q.copyWith(size: (q.size - 1).clamp(12, 50))),
            () => change((q) => q.copyWith(size: (q.size + 1).clamp(12, 50))),
            keyName: 'certificate-qr-size'),
      SwitchListTile(
        key: const ValueKey('certificate-shown'),
        contentPadding: EdgeInsets.zero,
        value: p.shown,
        title: Text(s.isText ? 'In dòng này' : 'In mã QR (kèm "Quét để xác nhận")', style: AppTextStyle.label),
        onChanged: (v) => put(p.copyWith(shown: v)),
      ),
    ]);
  }

  Widget _lookControls() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Kiểu chữ in', style: AppTextStyle.label),
        const SizedBox(height: 8),
        AppDropdown<CertificateFace>(
          value: _layout.face,
          items: [for (final f in CertificateFace.values) (f, f.label)],
          onChanged: (v) => _set(_layout.copyWith(face: v)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final i in CertificateInk.values)
            ChoiceChip(
              key: ValueKey('certificate-ink:${i.value}'),
              avatar: CircleAvatar(backgroundColor: Color(i.argb), radius: 7),
              label: Text(i.label, style: AppTextStyle.label),
              selected: _layout.ink == i,
              showCheckmark: false,
              onSelected: (_) => _set(_layout.copyWith(ink: i)),
            ),
        ]),
        SwitchListTile(
          key: const ValueKey('certificate-upper'),
          contentPadding: EdgeInsets.zero,
          value: _layout.nameUpper,
          title: Text('Họ tên viết hoa', style: AppTextStyle.label),
          onChanged: (v) => _set(_layout.copyWith(nameUpper: v)),
        ),
      ]);

  Widget _formControls() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Ảnh phôi trống', style: AppTextStyle.label),
        const SizedBox(height: 4),
        Text(
          _s.formNote ??
              'Ảnh chụp hoặc tệp thiết kế của phôi, cả trang (khổ A4). Chỉ hiện làm nền ở đây để căn chỉnh, không bao giờ được in ra; '
                  'chỉ người quản lý giải xem được.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: const ValueKey('certificate-form-pick'),
            label: _formPath == null ? 'Tải ảnh phôi' : 'Đổi ảnh phôi',
            icon: Icons.image_outlined,
            loading: _uploading,
            compact: true,
            onPressed: _uploading ? null : _pickForm,
          ),
          if (_formPath != null)
            AppOutlineButton(label: 'Gỡ ảnh phôi', icon: Icons.delete_outline_rounded, compact: true, danger: true, onPressed: _removeForm),
        ]),
      ]);

  Widget _offsetControls(AppState state) {
    final (dx, dy) = state.certificateOffset;
    // read the offset at the tap, not at the build: two taps may come before the next frame
    void nudge(double byX, double byY) {
      final (x, y) = state.certificateOffset;
      double round(double v) => ((v * 10).round() / 10).clamp(-30.0, 30.0);
      state.certificateOffset = (round(x + byX), round(y + byY));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Độ lệch máy in của máy tính này', style: AppTextStyle.label),
      const SizedBox(height: 4),
      Text(
        'In trang thử trên giấy trắng. Dấu chữ thập phải cách mép giấy đúng 10 mm: nếu đo được 11,5 mm từ mép trái thì giảm '
        'lệch ngang 1,5 mm; từ mép trên thì giảm lệch dọc. Lưu ngay trên máy này, máy khác căn riêng.',
        style: AppTextStyle.small,
      ),
      const SizedBox(height: 6),
      _stepper('Ngang (dương: sang phải)', _mm(dx), () => nudge(-0.5, 0), () => nudge(0.5, 0), keyName: 'certificate-dx'),
      _stepper('Dọc (dương: xuống dưới)', _mm(dy), () => nudge(0, -0.5), () => nudge(0, 0.5), keyName: 'certificate-dy'),
    ]);
  }
}

/// The page with every line where it will print, over the form picture when there is one.
class _FormCanvas extends StatefulWidget {
  final CertificatePrintLayout layout;
  final CertificatePrintRow row;
  final String? formUrl;
  final CertificateSlot selected;
  final ValueChanged<CertificateSlot> onSelect;
  final void Function(CertificateSlot slot, double dx, double dy) onDrag;

  const _FormCanvas({
    super.key,
    required this.layout,
    required this.row,
    required this.formUrl,
    required this.selected,
    required this.onSelect,
    required this.onDrag,
  });

  @override
  State<_FormCanvas> createState() => _FormCanvasState();
}

class _FormCanvasState extends State<_FormCanvas> {
  /// The line being dragged (kept here: the parent rebuilds on every move).
  CertificateSlot? _dragging;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final layout = widget.layout;
        final row = widget.row;
        final selected = widget.selected;
        final formUrl = widget.formUrl;
        final w = c.maxWidth;
        final scale = w / layout.pageWidth;
        final h = layout.pageHeight * scale;
        final boxes = _boxes(layout, row, scale);
        CertificateSlot? hit(Offset at) {
          for (final s in [selected, ...layout.slots]) {
            if (boxes[s]?.inflate(4).contains(at) ?? false) return s;
          }
          return null;
        }

        return SizedBox(
          width: w,
          height: h,
          child: GestureDetector(
            onTapDown: (d) {
              final s = hit(d.localPosition);
              if (s != null) widget.onSelect(s);
            },
            onPanStart: (d) {
              _dragging = hit(d.localPosition);
              if (_dragging case final s?) widget.onSelect(s);
            },
            onPanUpdate: (d) {
              if (_dragging case final s?) widget.onDrag(s, d.delta.dx / scale, d.delta.dy / scale);
            },
            onPanEnd: (_) => _dragging = null,
            child: Container(
              decoration: BoxDecoration(
                color: UIColor.white,
                border: Border.all(color: UIColor.line),
                boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 14, offset: Offset(0, 4))],
              ),
              clipBehavior: Clip.hardEdge,
              child: Stack(fit: StackFit.expand, children: [
                // kept in proportion, as a printer's "fit to page" puts a design a little off A4 onto A4
                if (formUrl != null)
                  Image.network(formUrl, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox())
                else
                  CustomPaint(painter: _GridPainter(scale)),
                CustomPaint(painter: _FieldsPainter(layout: layout, row: row, scale: scale, selected: selected, boxes: boxes)),
              ]),
            ),
          ),
        );
      });
}

/// pt → mm.
const double _ptMm = 25.4 / 72;

/// Laid-out text of a line as on paper: shrunk to its width like the PDF.
TextPainter certificateLinePainter(CertificatePrintLayout layout, CertificatePrintRow row, CertificateSlot s, double scale) {
  final p = layout.place(s);
  final text = row.text(s, nameUpper: layout.nameUpper);
  TextPainter lay(double pt) => TextPainter(
        text: TextSpan(
          text: text,
          style: PrintFaces.style(serif: layout.face == CertificateFace.serif, size: pt * _ptMm * scale, color: Color(layout.ink.argb)),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
  var tp = lay(p.size);
  final room = p.width * scale;
  if (tp.width > room && tp.width > 0) {
    final pt = (p.size * room / tp.width).clamp(p.size * 0.6, p.size);
    tp.dispose();
    tp = lay(pt);
  }
  return tp;
}

/// Where each shown line or the QR code sits on the canvas.
Map<CertificateSlot, Rect> _boxes(CertificatePrintLayout layout, CertificatePrintRow row, double scale) {
  final out = <CertificateSlot, Rect>{};
  for (final s in layout.slots) {
    final p = layout.place(s);
    if (!s.isText) {
      out[s] = Rect.fromLTWH(p.x * scale, p.y * scale, p.size * scale, p.size * scale);
      continue;
    }
    final tp = certificateLinePainter(layout, row, s, scale);
    final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final left = p.align.leftOf(p.x * scale, tp.width);
    out[s] = Rect.fromLTWH(left, p.y * scale - base, tp.width, tp.height);
    tp.dispose();
  }
  return out;
}

class _GridPainter extends CustomPainter {
  final double scale;

  const _GridPainter(this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = UIColor.lineSoft
      ..strokeWidth = 1;
    for (var mm = 10.0; mm * scale < size.width; mm += 10) {
      canvas.drawLine(Offset(mm * scale, 0), Offset(mm * scale, size.height), line);
    }
    for (var mm = 10.0; mm * scale < size.height; mm += 10) {
      canvas.drawLine(Offset(0, mm * scale), Offset(size.width, mm * scale), line);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.scale != scale;
}

class _FieldsPainter extends CustomPainter {
  final CertificatePrintLayout layout;
  final CertificatePrintRow row;
  final double scale;
  final CertificateSlot selected;
  final Map<CertificateSlot, Rect> boxes;

  _FieldsPainter({required this.layout, required this.row, required this.scale, required this.selected, required this.boxes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in layout.slots) {
      final p = layout.place(s);
      final box = boxes[s]!;
      if (s.isText) {
        final tp = certificateLinePainter(layout, row, s, scale);
        if (p.shown) tp.paint(canvas, box.topLeft);
        tp.dispose();
      } else if (p.shown) {
        _qr(canvas, box);
      }
      if (s == selected || !p.shown) {
        final frame = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s == selected ? 1.6 : 1
          ..color = s == selected ? UIColor.red : UIColor.textFaint;
        canvas.drawRect(box.inflate(3), frame);
        if (s == selected && s.isText) {
          // the room the line may take before it shrinks
          final left = p.align.leftOf(p.x, p.width) * scale;
          final y = p.y * scale + 3;
          canvas.drawLine(Offset(left, y), Offset(left + p.width * scale, y), Paint()..color = UIColor.redLine);
        }
      }
    }
  }

  /// A stand-in for the QR code: its three corner squares.
  void _qr(Canvas canvas, Rect r) {
    canvas.drawRect(r, Paint()..color = UIColor.white);
    final ink = Paint()..color = UIColor.ink;
    final m = r.width / 7;
    for (final corner in [r.topLeft, r.topRight - Offset(m * 2.4, 0), r.bottomLeft - Offset(0, m * 2.4)]) {
      final outer = Rect.fromLTWH(corner.dx, corner.dy, m * 2.4, m * 2.4);
      canvas
        ..drawRect(outer, ink)
        ..drawRect(outer.deflate(m * 0.35), Paint()..color = UIColor.white)
        ..drawRect(outer.deflate(m * 0.75), ink);
    }
    canvas.drawRect(Rect.fromCenter(center: r.center + Offset(m, m), width: m * 1.2, height: m * 1.2), ink);
    canvas.drawRect(r, Paint()
      ..style = PaintingStyle.stroke
      ..color = UIColor.line);
  }

  @override
  bool shouldRepaint(_FieldsPainter old) => true;
}
