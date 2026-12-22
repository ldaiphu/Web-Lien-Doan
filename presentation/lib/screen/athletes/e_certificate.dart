import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/exams/exam_certificate_print.dart' show examPrintRow, showFederationFormLayout;
import 'package:presentation/screen/tournaments/card_painter.dart' show CardImages;
import 'package:presentation/screen/tournaments/certificate_print.dart' show certificateLinePainter;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tải giấy chứng nhận (bản điện tử)": the federation's belt certificate, and a Thủ khoa's
/// certificate of merit, as the paper ones: the picture of the blank form the federation keeps for
/// "In lên phôi" (its signature and stamp taken out), with the lines and the QR code where the
/// printer puts them ([CertificateFormSetting.layout]). Drawn from the data on the site when it is
/// opened, so it always matches it, and nothing is stored. The QR code checks it; the signed and
/// stamped paper stays the legal one. Only kế toán and above download it
/// ([AppState.canDownloadECertificates]).

/// The exam entry behind a belt certificate, when this account can read it.
BeltExamEntry? certificateEntryOf(AppState state, Certificate c) => state.examEntries.where((e) => e.id == c.sourceId).firstOrNull;

/// "Thủ khoa" / "Á khoa" of a belt certificate: from its exam entry, else from its line.
ExamResult? certificateHonorOf(AppState state, Certificate c) {
  final r = certificateEntryOf(state, c)?.result;
  if (r != null) return r == ExamResult.top || r == ExamResult.runnerUp ? r : null;
  if (c.detail.contains('Thủ khoa')) return ExamResult.top;
  if (c.detail.contains('Á khoa')) return ExamResult.runnerUp;
  return null;
}

/// The belt on a belt certificate's line ("Đạt Đai cam – Thủ khoa" → "Đai cam").
String certificateBeltOf(Certificate c) => c.detail.replaceFirst(RegExp(r'^Đạt\s+'), '').split('–').first.trim();

/// What the forms of [c] carry, filled in as "In giấy chứng nhận" fills the paper ones by default:
/// "Lâm Đồng" after "Tại (at)", the recognition decision's number and date, and that date as the day
/// of issue (else the day the certificate was issued).
CertificatePrintRow eCertificateRow(AppState state, Certificate c) {
  final entry = certificateEntryOf(state, c);
  final exam = entry == null ? null : state.examById(entry.examId);
  final issued = exam?.recognitionDate ?? c.issuedOn;
  if (entry != null && exam != null) {
    return examPrintRow(
      state,
      exam,
      (key: entry.id ?? entry.fullName, entry: entry, certificate: c),
      at: kCertificatePlaceDefault,
      issued: issued,
      decisionNo: exam.recognitionNo ?? '',
      decisionDate: exam.recognitionDate,
    );
  }
  // the certificate alone (its exam is not loaded): what its own line says
  String two(int n) => n < 10 ? '0$n' : '$n';
  final club = c.clubName?.trim() ?? '';
  return CertificatePrintRow({
    CertificateSlot.name: c.fullName,
    if (c.birthYear != null) CertificateSlot.birthYear: '${c.birthYear}',
    CertificateSlot.birthplace: kCertificatePlaceDefault,
    CertificateSlot.unit: club.isNotEmpty ? club : state.clubName(c.clubId),
    if (c.eventDate != null) CertificateSlot.examDate: formatDate(c.eventDate),
    CertificateSlot.venue: kCertificatePlaceDefault,
    CertificateSlot.belt: certificateBeltOf(c),
    if (certificateHonorOf(state, c) case final h?) CertificateSlot.honor: 'Danh hiệu: ${h.label}',
    if (issued != null) ...{
      CertificateSlot.day: two(issued.day),
      CertificateSlot.month: issued.month <= 2 ? two(issued.month) : '${issued.month}',
      CertificateSlot.year: '${issued.year}',
    },
    if (c.serialNo != null) CertificateSlot.number: '${c.serialNo}',
  }, qrLink: certificateLink(c.code));
}

/// Everything one electronic copy needs.
class ECertificate {
  /// [CertificateFormKind.belt] or [CertificateFormKind.beltHonor].
  final CertificateFormKind kind;
  final CertificatePrintLayout layout;
  final CertificatePrintRow row;

  /// The blank form, drawn over the whole page as the layout window shows it.
  final ui.Image? form;
  final String code;
  final String name;
  final bool revoked;

  /// The exam fee is not confirmed yet: the QR page says the certificate is not valid yet.
  final bool feePending;

  const ECertificate({
    required this.kind,
    required this.layout,
    required this.row,
    required this.form,
    required this.code,
    required this.name,
    this.revoked = false,
    this.feePending = false,
  });

  String get fileName => exportFileName([kind == CertificateFormKind.beltHonor ? 'giay khen thu khoa' : 'giay chung nhan', name, code]);
}

// ------------------------------------------------------------------ drawing

/// Millimetres per typographic point.
const double _pt = 25.4 / 72;

/// Draws [d] scaled to [size] (any size with the page's ratio): white paper, the form picture kept
/// in proportion (as a printer's "fit to page" puts it on A4), then the lines and the QR code as
/// [CertificatePrintLayout.toPdf] prints them, without the printer offset.
void paintECertificate(Canvas canvas, Size size, ECertificate d) {
  final layout = d.layout;
  final scale = size.width / layout.pageWidth;
  final page = Offset.zero & size;
  canvas.drawRect(page, Paint()..color = UIColor.white);
  if (d.form case final form?) {
    paintImage(canvas: canvas, rect: page, image: form, fit: BoxFit.contain, filterQuality: FilterQuality.high);
  }
  for (final s in layout.slots) {
    final p = layout.place(s);
    if (!p.shown) continue;
    if (s.isText) {
      if (d.row.text(s, nameUpper: layout.nameUpper).trim().isEmpty) continue;
      final tp = certificateLinePainter(layout, d.row, s, scale);
      final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      tp.paint(canvas, Offset(p.align.leftOf(p.x * scale, tp.width), p.y * scale - base));
      tp.dispose();
    } else if (d.row.qrLink case final link?) {
      _qr(canvas, link, Rect.fromLTWH(p.x * scale, p.y * scale, p.size * scale, p.size * scale), scale);
    }
  }
  if (d.revoked || d.feePending) _stamp(canvas, page, scale, revoked: d.revoked);
}

/// The QR code with "Quét để xác nhận" under it, as on paper. A narrow white edge keeps it readable
/// on the form's rays.
void _qr(Canvas canvas, String link, Rect box, double scale) {
  canvas.drawRect(box.inflate(1.2 * scale), Paint()..color = UIColor.certQrBg);
  final modules = qrModules(link);
  final cell = box.width / modules.length;
  final dark = Paint()
    ..color = UIColor.certQr
    ..isAntiAlias = false;
  for (final (r, row) in modules.indexed) {
    for (final (c, on) in row.indexed) {
      if (on) canvas.drawRect(Rect.fromLTWH(box.left + c * cell, box.top + r * cell, cell + 0.5, cell + 0.5), dark);
    }
  }
  final caption = TextPainter(
    text: TextSpan(text: 'Quét để xác nhận', style: PrintFaces.style(serif: false, size: 6.5 * _pt * scale, color: UIColor.certNote)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final base = caption.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  caption.paint(canvas, Offset(box.center.dx - caption.width / 2, box.bottom + 8 * _pt * scale - base));
  caption.dispose();
}

/// "ĐÃ THU HỒI" or "CHƯA CÓ HIỆU LỰC" across the page, so such a copy is never taken for a valid one.
void _stamp(Canvas canvas, Rect page, double scale, {required bool revoked}) {
  final (title, note) = revoked
      ? ('ĐÃ THU HỒI', 'Giấy chứng nhận này đã bị Liên đoàn thu hồi')
      : ('CHƯA CÓ HIỆU LỰC', 'Chờ Liên đoàn xác nhận lệ phí kỳ thi');
  TextPainter lay(String text, double pt) => TextPainter(
        text: TextSpan(text: text, style: PrintFaces.style(serif: false, size: pt * _pt * scale, color: UIColor.certStamp)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
  final t = lay(title, 34);
  final n = lay(note, 10);
  final pad = 6 * scale;
  final w = math.max(t.width, n.width) + 2 * pad;
  final h = t.height + n.height + 3 * pad;
  canvas.save();
  canvas.translate(page.center.dx, page.center.dy);
  canvas.rotate(-18 * math.pi / 180);
  final box = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), Radius.circular(3 * scale));
  canvas.drawRRect(box, Paint()..color = UIColor.certStampBg);
  canvas.drawRRect(
    box,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * scale
      ..color = UIColor.certStamp,
  );
  t.paint(canvas, Offset(-t.width / 2, -h / 2 + pad));
  n.paint(canvas, Offset(-n.width / 2, -h / 2 + 2 * pad + t.height));
  canvas.restore();
  t.dispose();
  n.dispose();
}

// ------------------------------------------------------------------ files

/// Pixel size of [kind]'s page at [dpi].
Size eCertificatePixels(CertificateFormKind kind, double dpi) {
  final (w, h) = kind.landscape ? (297.0, 210.0) : (210.0, 297.0);
  return Size((w / 25.4 * dpi).roundToDouble(), (h / 25.4 * dpi).roundToDouble());
}

Future<ui.Image> renderECertificate(ECertificate d, {double dpi = 200}) {
  final size = eCertificatePixels(d.kind, dpi);
  final recorder = ui.PictureRecorder();
  paintECertificate(Canvas(recorder), size, d);
  final picture = recorder.endRecording();
  return picture.toImage(size.width.toInt(), size.height.toInt()).whenComplete(picture.dispose);
}

/// The page as JPEG: the form is a picture, so this stays far smaller than a PNG.
Future<Uint8List> eCertificateJpeg(ECertificate d, {double dpi = 200}) async {
  final image = await renderECertificate(d, dpi: dpi);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return rgbaToJpeg(data!.buffer.asUint8List(), image.width, image.height, quality: 90);
  } finally {
    image.dispose();
  }
}

/// The page on an A4 PDF page.
Future<Uint8List> eCertificatePdf(ECertificate d, {double dpi = 200}) async {
  final jpeg = await eCertificateJpeg(d, dpi: dpi);
  final (w, h) = d.kind.landscape ? (297.0, 210.0) : (210.0, 297.0);
  return imagesPdf([jpeg], widthMm: w, heightMm: h, title: '${d.kind.label} – ${d.name}');
}

// ------------------------------------------------------------------ dialog

/// Preview of [certificate]'s electronic copy, with "Tải ảnh (JPG)" and "Tải PDF (A4)". A Thủ khoa
/// also gets the certificate of merit.
Future<void> showECertificate(BuildContext context, Certificate certificate) =>
    showDialog(context: context, builder: (_) => _ECertificateDialog(certificate: certificate));

class _ECertificateDialog extends StatefulWidget {
  final Certificate certificate;

  const _ECertificateDialog({required this.certificate});

  @override
  State<_ECertificateDialog> createState() => _ECertificateDialogState();
}

class _ECertificateDialogState extends State<_ECertificateDialog> {
  final _images = CardImages();

  /// The federation's forms (layouts and pictures) and the serif face, read once.
  late final Future<void> _setup = () async {
    final state = AppScope.read(context);
    // the face loads once per page: once it is there, nothing waits on it
    await Future.wait([state.loadCertificateForms(), if (!PrintFaces.serifReady) PrintFaces.loadSerif()]);
  }();

  /// Form pictures by their path, so a picture changed in "Căn chỉnh vị trí in" is loaded anew.
  final Map<String, Future<ui.Image?>> _forms = {};
  var _kind = CertificateFormKind.belt;
  String? _busy;

  @override
  void dispose() {
    _images.dispose();
    super.dispose();
  }

  Future<ui.Image?> _formImage(String path) => _forms.putIfAbsent(path, () async {
        final url = await AppScope.read(context).certificateFormUrl(path);
        return url == null ? null : _images.network(url);
      });

  Future<void> _save(ECertificate d, String format) async {
    setState(() => _busy = format);
    try {
      if (format == 'jpg') {
        downloadBytes(await eCertificateJpeg(d), '${d.fileName}.jpg', 'image/jpeg');
      } else {
        downloadBytes(await eCertificatePdf(d), '${d.fileName}.pdf', kPdfMime);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không tạo được giấy chứng nhận. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// "Căn chỉnh vị trí in" of the form shown, where the picture of the blank form is uploaded.
  Future<void> _setUpForm(CertificateFormKind kind, CertificatePrintRow row) async {
    await showFederationFormLayout(context, kind, row);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = widget.certificate;
    final top = certificateHonorOf(state, c) == ExamResult.top;
    final kind = top ? _kind : CertificateFormKind.belt;
    final row = eCertificateRow(state, c);
    return FutureBuilder<void>(
      future: _setup,
      builder: (context, setup) {
        final form = state.certificateFormOf(kind);
        final path = setup.connectionState == ConnectionState.done ? form.formPath : null;
        return FutureBuilder<ui.Image?>(
          key: ValueKey(path),
          future: path == null ? null : _formImage(path),
          builder: (context, picture) {
            final loading = setup.connectionState != ConnectionState.done ||
                (path != null && picture.connectionState != ConnectionState.done);
            final d = ECertificate(
              kind: kind,
              layout: form.layout,
              row: row,
              form: picture.data,
              code: c.code,
              name: c.fullName.trim(),
              revoked: c.revoked,
              feePending: c.feePending,
            );
            final ready = !loading && d.form != null;
            return AppDialog(
              key: const ValueKey('ecert-dialog'),
              title: 'Giấy chứng nhận (bản điện tử)',
              subtitle: '${c.fullName} · ${row.text(CertificateSlot.belt)}',
              maxWidth: 760,
              body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (top) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SegmentedButton<CertificateFormKind>(
                      segments: [
                        for (final k in [CertificateFormKind.belt, CertificateFormKind.beltHonor])
                          ButtonSegment(
                            value: k,
                            icon: Icon(k == CertificateFormKind.belt ? Icons.workspace_premium_outlined : Icons.emoji_events_outlined, size: 16),
                            label: Text(k.label, key: ValueKey('ecert-kind:${k.name}'), style: AppTextStyle.label),
                          ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (v) => setState(() => _kind = v.first),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (loading)
                  const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()))
                else if (d.form == null)
                  _NoForm(
                    kind: kind,
                    missing: path == null,
                    onSetUp: state.canManageExams ? () => _setUpForm(kind, row) : null,
                  )
                else
                  LayoutBuilder(builder: (context, box) {
                    final width = math.min(box.maxWidth, kind.landscape ? 700.0 : 430.0);
                    return Center(
                      child: SizedBox(
                        key: const ValueKey('ecert-preview'),
                        width: width,
                        height: width * (kind.landscape ? 210 / 297 : 297 / 210),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(boxShadow: [BoxShadow(color: UIColor.shadow, blurRadius: 10, offset: Offset(0, 3))]),
                          child: CustomPaint(painter: _ECertificatePainter(d)),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 14),
                Text(
                  'Phôi của liên đoàn đã bỏ chữ ký và con dấu, chữ và mã QR đặt đúng chỗ in trên phôi giấy. Người nhận quét mã QR '
                  'để kiểm tra; bản giấy có chữ ký, con dấu của Liên đoàn là bản chính thức.',
                  style: AppTextStyle.small,
                  textAlign: TextAlign.center,
                ),
              ]),
              actions: [
                AppOutlineButton(
                  key: const ValueKey('ecert-jpg'),
                  label: 'Tải ảnh (JPG)',
                  icon: Icons.image_outlined,
                  loading: _busy == 'jpg',
                  onPressed: ready && _busy == null ? () => _save(d, 'jpg') : null,
                ),
                AppButton(
                  key: const ValueKey('ecert-pdf'),
                  label: 'Tải PDF (A4)',
                  icon: Icons.picture_as_pdf_outlined,
                  loading: _busy == 'pdf',
                  onPressed: ready && _busy == null ? () => _save(d, 'pdf') : null,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// No picture of the blank form to draw on: who uploads it, and where.
class _NoForm extends StatelessWidget {
  final CertificateFormKind kind;

  /// No picture was uploaded (else it could not be loaded).
  final bool missing;
  final VoidCallback? onSetUp;

  const _NoForm({required this.kind, required this.missing, required this.onSetUp});

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('ecert-no-form'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: UIColor.page, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(missing ? 'Chưa có ảnh phôi trống' : 'Không tải được ảnh phôi', style: AppTextStyle.label),
          const SizedBox(height: 6),
          Text(
            missing
                ? 'Bản điện tử dùng ảnh phôi ${kind.label.toLowerCase()} của liên đoàn làm nền. Văn phòng Liên đoàn tải ảnh phôi trống (đã bỏ '
                    'chữ ký và con dấu) trong "Căn chỉnh vị trí in" rồi bấm "Lưu cho liên đoàn".'
                : 'Kiểm tra kết nối mạng rồi mở lại.',
            style: AppTextStyle.small,
          ),
          if (onSetUp != null && missing) ...[
            const SizedBox(height: 10),
            AppOutlineButton(
              key: const ValueKey('ecert-form-setup'),
              label: 'Tải ảnh phôi',
              icon: Icons.upload_file_rounded,
              compact: true,
              onPressed: onSetUp,
            ),
          ],
        ]),
      );
}

class _ECertificatePainter extends CustomPainter {
  final ECertificate data;

  _ECertificatePainter(this.data);

  @override
  void paint(Canvas canvas, Size size) => paintECertificate(canvas, size, data);

  @override
  bool shouldRepaint(_ECertificatePainter old) =>
      old.data.kind != data.kind || old.data.form != data.form || old.data.code != data.code || old.data.layout != data.layout;
}
