import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:ui_kit/ui_kit.dart';

// ------------------------------------------------------------------ fonts for PDF

ExportFonts? _fonts;

/// Be Vietnam Pro from the UI kit, for PDF exports.
Future<ExportFonts> exportFonts() async => _fonts ??= ExportFonts(
      regular: await rootBundle.load('packages/ui_kit/assets/fonts/be_vietnam_pro_regular.ttf'),
      bold: await rootBundle.load('packages/ui_kit/assets/fonts/be_vietnam_pro_bold.ttf'),
    );

Future<Uint8List> exportPdf(ExportTable t) async => t.toPdf(await exportFonts());

DecisionFonts? _decisionFonts;

/// Tinos (a Times New Roman lookalike) for the federation's decisions, loaded on first use.
Future<DecisionFonts> decisionFonts() async {
  Future<ByteData> face(String name) => rootBundle.load('packages/ui_kit/assets/fonts/decision/tinos_$name.ttf');
  return _decisionFonts ??= DecisionFonts(
    regular: await face('regular'),
    bold: await face('bold'),
    italic: await face('italic'),
    boldItalic: await face('bold_italic'),
  );
}

Future<Uint8List> decisionPdf(ExamDecision d) async => d.toPdf(await decisionFonts());
Future<Uint8List> requestPdf(ExamRequest r) async => r.toPdf(await decisionFonts());
Future<Uint8List> boardPdf(ExamBoardDecision d) async => d.toPdf(await decisionFonts());
Future<Uint8List> letterPdf(OfficialLetter l) async => l.toPdf(await decisionFonts());

CertificatePrintFonts? _printFonts;

/// Bold Be Vietnam Pro and Tinos for the text printed onto certificate forms.
Future<CertificatePrintFonts> certificatePrintFonts() async => _printFonts ??= CertificatePrintFonts(
      sans: await rootBundle.load('packages/ui_kit/assets/fonts/be_vietnam_pro_bold.ttf'),
      serif: await rootBundle.load('packages/ui_kit/assets/fonts/decision/tinos_bold.ttf'),
    );

/// A PDF made on demand, shown with "In" and "Tải PDF"; [note] goes under the preview, and [onSent]
/// is called each time one of those two is pressed.
Future<void> showPdfPreview(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Future<Uint8List> Function() build,
  required String fileName,
  String? note,
  VoidCallback? onSent,
}) =>
    showDialog(
      context: context,
      builder: (_) => _PdfPreviewDialog(title: title, subtitle: subtitle, build: build, fileName: fileName, note: note, onSent: onSent),
    );

class _PdfPreviewDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Future<Uint8List> Function() build;
  final String fileName;
  final String? note;

  /// Called when the PDF is sent to the printer or downloaded ("In", "Tải PDF").
  final VoidCallback? onSent;

  const _PdfPreviewDialog({required this.title, this.subtitle, required this.build, required this.fileName, this.note, this.onSent});

  @override
  State<_PdfPreviewDialog> createState() => _PdfPreviewDialogState();
}

class _PdfPreviewDialogState extends State<_PdfPreviewDialog> {
  Uint8List? _pdf;
  String? _url;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    if (_url case final url?) revokeBlobUrl(url);
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final pdf = await widget.build();
      if (!mounted) return;
      setState(() {
        _pdf = pdf;
        _url = blobUrl(pdf, kPdfMime);
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Không tạo được tệp PDF: ${AppException.from(e).message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    return AppDialog(
      title: widget.title,
      subtitle: widget.subtitle,
      maxWidth: 1100,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_error != null)
          AppNotice(_error!, error: true)
        else if (url == null)
          SizedBox(height: _frameHeight(context), child: const Center(child: CircularProgressIndicator()))
        else
          _Frame(url),
        if (widget.note != null) ...[const SizedBox(height: 8), Text(widget.note!, style: AppTextStyle.small)],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppOutlineButton(
          key: const ValueKey('pdf-print'),
          label: 'In',
          icon: Icons.print_outlined,
          onPressed: url == null
              ? null
              : () {
                  widget.onSent?.call();
                  printUrl(url);
                },
        ),
        AppButton(
          key: const ValueKey('pdf-download'),
          label: 'Tải PDF',
          icon: Icons.download_rounded,
          onPressed: _pdf == null
              ? null
              : () {
                  widget.onSent?.call();
                  downloadBytes(_pdf!, '${widget.fileName}.pdf', kPdfMime);
                },
        ),
      ],
    );
  }
}

/// Preview of a decision as its PDF, with Word and PDF downloads and print.
Future<void> showDecisionPreview(BuildContext context, {required ExamDecision decision, required String fileName}) {
  if (decision.rows.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chưa có kết quả nào, chưa tạo được quyết định.')));
    return Future.value();
  }
  return showDialog(
    context: context,
    builder: (_) => _OfficialPreviewDialog(
      title: 'Xem trước: Quyết định công nhận kết quả',
      subtitle: '${decision.rows.length} võ sinh trong phụ lục · ${decision.certifiedCount} được cấp giấy chứng nhận',
      note: 'Trang 1 khổ A4 đứng là quyết định, phụ lục khổ A4 ngang. Số quyết định và ngày ký để trống cho văn phòng điền; '
          'tệp Word sửa được trước khi in.',
      keyPrefix: 'decision',
      fileName: fileName,
      pdf: (_) => decisionPdf(decision),
      docx: (_) => decision.toDocx(),
    ),
  );
}

/// The club's "Tờ trình tổ chức thi lên đai" with its list, as it stands now. [send] (the club
/// that may send it) adds "Gửi tờ trình & danh sách", which sends the PDF shown. [signed] is the
/// same request carrying the signed-in head's signature: it adds "Chèn chữ ký của tôi" (off at
/// first), and [send] is told whether it was on. [noSignature] (a head without one) says where to
/// add it.
Future<void> showExamRequestPreview(
  BuildContext context, {
  required ExamRequest request,
  required String fileName,
  ExamRequest? signed,
  bool noSignature = false,
  Future<void> Function(Uint8List pdf, bool signed)? send,
}) =>
    showDialog(
      context: context,
      builder: (_) => _OfficialPreviewDialog(
        title: 'Xem trước: Tờ trình tổ chức thi lên đai',
        subtitle: '${request.rows.length} võ sinh trong danh sách đăng ký thi đai',
        note: 'Trang 1 khổ A4 đứng là tờ trình, danh sách đăng ký thi đai khổ A4 ngang. Số liệu lấy theo danh sách dự thi lúc này; '
            'số tờ trình để trống cho câu lạc bộ điền, tệp Word sửa được trước khi in.',
        keyPrefix: 'exam-request',
        fileName: fileName,
        pdf: (on) => requestPdf(on && signed != null ? signed : request),
        docx: (on) => (on && signed != null ? signed : request).toDocx(),
        toggleLabel: signed == null ? null : 'Chèn chữ ký của tôi',
        toggleHint: signed == null && noSignature ? 'Bạn chưa có ảnh chữ ký. Thêm ở "Hồ sơ của tôi" → "Chữ ký" để chèn vào tờ trình.' : null,
        send: send,
        sendLabel: 'Gửi tờ trình & danh sách',
      ),
    );

/// A unit's "Danh sách đăng ký thi đấu" on the organisers' form, as it stands now. [signed] is the same
/// list carrying the signed-in head's signature: it adds "Chèn chữ ký của tôi" (off at first), and
/// [send] (the head who has one) sends the signed PDF shown as the unit's signed list. [noSignature]
/// (a head without one) says where to add it.
Future<void> showEntryListPreview(
  BuildContext context, {
  required TournamentEntryList list,
  required String fileName,
  TournamentEntryList? signed,
  bool noSignature = false,
  Future<void> Function(Uint8List pdf)? send,
}) =>
    showDialog(
      context: context,
      builder: (_) => _OfficialPreviewDialog(
        title: 'Xem trước: Danh sách đăng ký thi đấu',
        subtitle: '${list.entries} lượt đăng ký, ${list.athletes} vận động viên',
        note: 'Khổ A4 đứng, theo danh sách đã đăng ký lúc này. Gửi bằng chữ ký điện tử thì bật "Chèn chữ ký của tôi"; '
            'không thì tải về, in, ký tay rồi gửi bản chụp bằng "Gửi danh sách đã ký".',
        keyPrefix: 'entry-list',
        fileName: fileName,
        pdf: (on) async => (on && signed != null ? signed : list).toPdf(await decisionFonts()),
        docx: (on) => (on && signed != null ? signed : list).toDocx(),
        toggleLabel: signed == null ? null : 'Chèn chữ ký của tôi',
        toggleHint: signed == null && noSignature ? 'Bạn chưa có ảnh chữ ký. Thêm ở "Hồ sơ của tôi" → "Chữ ký" để chèn vào danh sách.' : null,
        send: send == null
            ? null
            : (pdf, on) {
                if (!on) {
                  throw const AppException('Bật "Chèn chữ ký của tôi" để gửi bản có chữ ký điện tử, '
                      'hoặc in ra ký tay rồi gửi bản chụp bằng "Gửi danh sách đã ký".');
                }
                return send(pdf);
              },
        sendLabel: 'Gửi danh sách có chữ ký',
      ),
    );

/// The decision forming an exam's judging board, with In, Tải Word, Tải PDF, and [send] for the
/// unsigned copy.
Future<void> showExamBoardPreview(
  BuildContext context, {
  required ExamBoardDecision decision,
  required String fileName,
  Future<void> Function(Uint8List pdf)? send,
}) =>
    showDialog(
      context: context,
      builder: (_) => _OfficialPreviewDialog(
        title: 'Xem trước: Quyết định thành lập Ban giám khảo',
        subtitle: '${decision.judges.length} thành viên Ban giám khảo',
        note: 'Khổ A4 đứng. Ngày ký để trống cho văn phòng điền; con dấu và chữ ký không in sẵn, ký và đóng dấu trên bản in. '
            'Tệp Word sửa được trước khi in.',
        keyPrefix: 'exam-board',
        fileName: fileName,
        pdf: (_) => boardPdf(decision),
        docx: (_) => decision.toDocx(),
        send: send == null ? null : (pdf, _) => send(pdf),
        sendLabel: 'Gửi bản tự tạo',
      ),
    );

/// A one-page paper made by the site (a club's request, a federation decision), with In, Tải Word,
/// Tải PDF, and [send] when it can be sent.
Future<void> showLetterPreview(
  BuildContext context, {
  required OfficialLetter letter,
  required String fileName,
  required String note,
  String keyPrefix = 'letter',
  Future<void> Function(Uint8List pdf)? send,
  String sendLabel = 'Gửi',
}) =>
    showDialog(
      context: context,
      builder: (_) => _OfficialPreviewDialog(
        title: 'Xem trước: ${letter.title}',
        subtitle: letter.subject,
        note: note,
        keyPrefix: keyPrefix,
        fileName: fileName,
        pdf: (_) => letterPdf(letter),
        docx: (_) => letter.toDocx(),
        send: send == null ? null : (pdf, _) => send(pdf),
        sendLabel: sendLabel,
      ),
    );

/// One of the site's papers with made-up data, worded as [wording] says.
Future<void> showFormSample(BuildContext context, {required OfficialForm form, required FormWording wording, required FederationInfo info}) {
  final sample = formSample(form, wording, signerTitle: info.signerTitle?.trim() ?? '', signerName: info.signerName?.trim() ?? '');
  return showDialog(
    context: context,
    builder: (_) => _OfficialPreviewDialog(
      title: 'Xem mẫu: ${form.label}',
      subtitle: 'Tên người, câu lạc bộ, ngày và số trong bản này là dữ liệu mẫu',
      note: 'Bản này chỉ để xem câu chữ. Giấy tờ thật được tạo ở: ${form.place}.',
      keyPrefix: 'form-sample',
      fileName: 'mau-${form.name}',
      pdf: (_) async => sample.toPdf(await decisionFonts()),
      docx: (_) => sample.toDocx(),
    ),
  );
}

/// PDF preview of a document laid out like the federation's paper forms, with In, Tải Word and Tải PDF.
class _OfficialPreviewDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String note;
  final String keyPrefix;
  final String fileName;
  /// Both get whether the toggle is on (false without one).
  final Future<Uint8List> Function(bool on) pdf;
  final Uint8List Function(bool on) docx;
  final Future<void> Function(Uint8List pdf, bool on)? send;
  final String sendLabel;

  /// A switch above the preview (the head's signature), off at first; null: none. [toggleHint]
  /// shows in its place when the switch cannot be offered.
  final String? toggleLabel;
  final String? toggleHint;

  const _OfficialPreviewDialog({
    required this.title,
    required this.subtitle,
    required this.note,
    required this.keyPrefix,
    required this.fileName,
    required this.pdf,
    required this.docx,
    this.send,
    this.sendLabel = 'Gửi',
    this.toggleLabel,
    this.toggleHint,
  });

  @override
  State<_OfficialPreviewDialog> createState() => _OfficialPreviewDialogState();
}

class _OfficialPreviewDialogState extends State<_OfficialPreviewDialog> {
  Uint8List? _pdf;
  String? _url;
  String? _error;
  bool _sending = false;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    if (_url case final url?) revokeBlobUrl(url);
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final on = _on;
      final pdf = await widget.pdf(on);
      if (!mounted || on != _on) return;
      setState(() {
        if (_url case final old?) revokeBlobUrl(old);
        _pdf = pdf;
        _url = blobUrl(pdf, kPdfMime);
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Không tạo được bản xem trước: ${AppException.from(e).message}');
    }
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await widget.send!(_pdf!, _on);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    final send = widget.send;
    return AppDialog(
      title: widget.title,
      subtitle: widget.subtitle,
      maxWidth: 1100,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 8)],
        if (widget.toggleLabel case final label?)
          CheckboxListTile(
            key: ValueKey('${widget.keyPrefix}-toggle'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _on,
            onChanged: (v) {
              setState(() {
                _on = v ?? false;
                _pdf = null;
              });
              _prepare();
            },
            title: Text(label, style: AppTextStyle.bodyStrong),
          )
        else if (widget.toggleHint case final hint?) ...[
          Text(hint, key: ValueKey('${widget.keyPrefix}-toggle-hint'), style: AppTextStyle.small),
          const SizedBox(height: 8),
        ],
        if (url == null && _error == null)
          SizedBox(height: _frameHeight(context), child: const Center(child: CircularProgressIndicator()))
        else if (url != null)
          _Frame(url),
        const SizedBox(height: 8),
        Text(widget.note, style: AppTextStyle.small),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppOutlineButton(label: 'In', icon: Icons.print_outlined, onPressed: url == null ? null : () => printUrl(url)),
        AppOutlineButton(
          key: ValueKey('${widget.keyPrefix}-download-word'),
          label: 'Tải Word',
          icon: Icons.description_outlined,
          onPressed: () => downloadBytes(widget.docx(_on), '${widget.fileName}.docx', kDocxMime),
        ),
        if (send == null)
          AppButton(
            key: ValueKey('${widget.keyPrefix}-download-pdf'),
            label: 'Tải PDF',
            icon: Icons.download_rounded,
            onPressed: _pdf == null ? null : () => downloadBytes(_pdf!, '${widget.fileName}.pdf', kPdfMime),
          )
        else ...[
          AppOutlineButton(
            key: ValueKey('${widget.keyPrefix}-download-pdf'),
            label: 'Tải PDF',
            icon: Icons.download_rounded,
            onPressed: _pdf == null ? null : () => downloadBytes(_pdf!, '${widget.fileName}.pdf', kPdfMime),
          ),
          AppButton(
            key: ValueKey('${widget.keyPrefix}-send'),
            label: widget.sendLabel,
            icon: Icons.send_rounded,
            loading: _sending,
            onPressed: _pdf == null ? null : _send,
          ),
        ],
      ],
    );
  }
}

/// Height of embedded previews inside a dialog.
double _frameHeight(BuildContext context) => (MediaQuery.sizeOf(context).height * 0.62).clamp(280.0, 760.0);

class _Frame extends StatelessWidget {
  final String url;

  const _Frame(this.url);

  @override
  Widget build(BuildContext context) => Container(
        height: _frameHeight(context),
        decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
        clipBehavior: Clip.antiAlias,
        child: webFrame(url),
      );
}

// ------------------------------------------------------------------ exported lists

enum ExportFormat {
  excel('Excel', Icons.table_chart_outlined, 'xlsx'),
  word('Word', Icons.description_outlined, 'docx'),
  pdf('PDF', Icons.picture_as_pdf_outlined, 'pdf');

  final String label;
  final IconData icon;
  final String ext;

  const ExportFormat(this.label, this.icon, this.ext);
}

/// Preview of one exported list in Excel, Word or PDF form, with download and print.
Future<void> showExportPreview(
  BuildContext context, {
  required ExportTable table,
  required String fileName,
  ExportFormat initial = ExportFormat.pdf,
}) {
  if (table.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Danh sách đang trống, chưa có gì để xuất.')));
    return Future.value();
  }
  return showDialog(context: context, builder: (_) => _ExportPreviewDialog(table: table, fileName: fileName, initial: initial));
}

class _ExportPreviewDialog extends StatefulWidget {
  final ExportTable table;
  final String fileName;
  final ExportFormat initial;

  const _ExportPreviewDialog({required this.table, required this.fileName, required this.initial});

  @override
  State<_ExportPreviewDialog> createState() => _ExportPreviewDialogState();
}

class _ExportPreviewDialogState extends State<_ExportPreviewDialog> {
  late ExportFormat _format = widget.initial;
  final Map<ExportFormat, String> _urls = {};
  Uint8List? _pdf;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prepare(_format);
  }

  @override
  void dispose() {
    _urls.values.forEach(revokeBlobUrl);
    super.dispose();
  }

  Future<Uint8List> _pdfBytes() async => _pdf ??= await exportPdf(widget.table);

  Future<void> _prepare(ExportFormat f) async {
    if (_urls.containsKey(f)) return;
    try {
      final url = switch (f) {
        ExportFormat.excel => blobUrl(utf8.encode(widget.table.toHtml(sheet: true)), 'text/html;charset=utf-8'),
        ExportFormat.word => blobUrl(utf8.encode(widget.table.toHtml()), 'text/html;charset=utf-8'),
        ExportFormat.pdf => blobUrl(await _pdfBytes(), kPdfMime),
      };
      if (mounted) setState(() => _urls[f] = url);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không tạo được bản xem trước: ${AppException.from(e).message}');
    }
  }

  Future<void> _download(ExportFormat f) async {
    setState(() => _busy = true);
    try {
      final name = '${widget.fileName}.${f.ext}';
      switch (f) {
        case ExportFormat.excel:
          downloadBytes(widget.table.toXlsx(), name, kXlsxMime);
        case ExportFormat.word:
          downloadBytes(widget.table.toDocx(), name, kDocxMime);
        case ExportFormat.pdf:
          downloadBytes(await _pdfBytes(), name, kPdfMime);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() async {
    final url = _urls[_format];
    if (url != null) await printUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    final url = _urls[_format];
    final phone = isPhone(context);
    return AppDialog(
      title: 'Xem trước: ${widget.table.title}',
      subtitle: '${widget.table.rows.length} dòng · chọn dạng tệp để xem trước, tải về hoặc in',
      maxWidth: 1100,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<ExportFormat>(
          segments: [
            for (final f in ExportFormat.values)
              ButtonSegment(value: f, icon: Icon(f.icon, size: 16), label: Text(f.label, style: AppTextStyle.label)),
          ],
          selected: {_format},
          onSelectionChanged: (v) {
            setState(() => _format = v.first);
            _prepare(v.first);
          },
        ),
        const SizedBox(height: 12),
        if (_error != null)
          AppNotice(_error!, error: true)
        else if (url == null)
          SizedBox(height: _frameHeight(context), child: const Center(child: CircularProgressIndicator()))
        else
          _Frame(url),
        const SizedBox(height: 8),
        Text(
          switch (_format) {
            ExportFormat.excel => 'Bản xem trước dạng bảng tính; tệp Excel tải về có cùng nội dung (kèm mã QR nếu có).',
            ExportFormat.word => 'Bản xem trước khổ A4 ngang giống tệp Word tải về.',
            ExportFormat.pdf => 'Tệp PDF thật, có thể in ngay.',
          },
          style: AppTextStyle.small,
        ),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppOutlineButton(
          label: phone ? 'In' : 'In ${_format.label}',
          icon: Icons.print_outlined,
          onPressed: url == null ? null : _print,
        ),
        AppButton(
          label: 'Tải ${_format.label}',
          icon: Icons.download_rounded,
          loading: _busy,
          onPressed: () => _download(_format),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ stored documents

enum _DocType { pdf, image, office, other }

_DocType _docType(String? mime, String fileName) {
  final m = mime ?? '';
  final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
  if (m == kPdfMime || ext == 'pdf') return _DocType.pdf;
  if (m.startsWith('image/') || const ['jpg', 'jpeg', 'png', 'webp'].contains(ext)) return _DocType.image;
  if (const ['doc', 'docx', 'xls', 'xlsx'].contains(ext) || m.contains('word') || m.contains('sheet') || m.contains('excel')) {
    return _DocType.office;
  }
  return _DocType.other;
}

/// Office Online viewer for a public (signed) URL of a Word or Excel file.
String officeViewerUrl(String fileUrl, {bool embed = true}) =>
    'https://view.officeapps.live.com/op/${embed ? 'embed' : 'view'}.aspx?src=${Uri.encodeComponent(fileUrl)}';

/// Preview of a stored file (PDF and images in the app, Word/Excel through Office Online),
/// with download and print.
Future<void> showFilePreview(
  BuildContext context, {
  required String title,
  required String fileName,
  String? mimeType,
  required Future<String?> Function() signedUrl,
}) =>
    showDialog(
      context: context,
      builder: (_) => _FilePreviewDialog(title: title, fileName: fileName, mimeType: mimeType, signedUrl: signedUrl),
    );

Future<void> showDocumentPreview(BuildContext context, ClubDocument doc) => showFilePreview(
      context,
      title: doc.title,
      fileName: doc.fileName,
      mimeType: doc.mimeType,
      signedUrl: () => AppScope.read(context).documentUrl(doc),
    );

class _FilePreviewDialog extends StatefulWidget {
  final String title;
  final String fileName;
  final String? mimeType;
  final Future<String?> Function() signedUrl;

  const _FilePreviewDialog({required this.title, required this.fileName, required this.mimeType, required this.signedUrl});

  @override
  State<_FilePreviewDialog> createState() => _FilePreviewDialogState();
}

class _FilePreviewDialogState extends State<_FilePreviewDialog> {
  late final _type = _docType(widget.mimeType, widget.fileName);
  String? _url;
  String? _frameUrl;
  Uint8List? _bytes;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (_frameUrl != null) revokeBlobUrl(_frameUrl!);
    super.dispose();
  }

  String get _mime => widget.mimeType ?? (_type == _DocType.pdf ? kPdfMime : 'application/octet-stream');

  Future<void> _load() async {
    try {
      final url = await widget.signedUrl();
      if (url == null) throw const AppException('Không mở được tệp. Vui lòng thử lại.');
      String? frame;
      if (_type == _DocType.pdf || _type == _DocType.image) {
        // A same-origin copy can be printed from the page.
        _bytes = await fetchBytes(url);
        final bytes = _bytes;
        if (bytes != null) {
          frame = _type == _DocType.pdf
              ? blobUrl(bytes, kPdfMime)
              : blobUrl(
                  utf8.encode('<!DOCTYPE html><html><head><meta charset="utf-8"><style>'
                      'body{margin:0;display:flex;align-items:center;justify-content:center;min-height:100vh;background:#fff}'
                      'img{max-width:100%;max-height:100vh}@page{margin:8mm}</style></head><body>'
                      '<img src="data:$_mime;base64,${base64Encode(bytes)}"></body></html>'),
                  'text/html;charset=utf-8');
        }
      }
      if (_type == _DocType.office) frame = officeViewerUrl(url);
      if (mounted) {
        setState(() {
          _url = url;
          _frameUrl = frame ?? (_type == _DocType.pdf ? url : null);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _download() async {
    final url = _url;
    if (url == null) return;
    setState(() => _busy = true);
    final bytes = _bytes ?? await fetchBytes(url);
    if (mounted) setState(() => _busy = false);
    bytes == null ? openUrl(url) : downloadBytes(bytes, widget.fileName, _mime);
  }

  Future<void> _print() async {
    final url = _url;
    if (url == null) return;
    if (_type == _DocType.office) {
      // Office Online has its own print button.
      openUrl(officeViewerUrl(url, embed: false));
    } else if (_frameUrl != null && _frameUrl!.startsWith('blob:')) {
      await printUrl(_frameUrl!);
    } else {
      openUrl(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget preview;
    if (_error != null) {
      preview = AppNotice(_error!, error: true);
    } else if (_url == null) {
      preview = SizedBox(height: _frameHeight(context), child: const Center(child: CircularProgressIndicator()));
    } else if (_frameUrl != null) {
      preview = _Frame(_frameUrl!);
    } else if (_type == _DocType.image) {
      preview = SizedBox(
        height: _frameHeight(context),
        child: InteractiveViewer(maxScale: 5, child: Image.network(_url!, fit: BoxFit.contain)),
      );
    } else {
      preview = const AppEmptyState(
        icon: Icons.insert_drive_file_outlined,
        title: 'Không xem trước được loại tệp này',
        message: 'Bấm "Tải về" để mở bằng ứng dụng trên máy.',
      );
    }
    return AppDialog(
      title: widget.title,
      subtitle: widget.fileName,
      maxWidth: 1100,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        preview,
        if (_type == _DocType.office) ...[
          const SizedBox(height: 8),
          Text('Bản xem trước Word/Excel do Microsoft Office Online hiển thị. Nút "In" mở trình xem Office ở thẻ mới.',
              style: AppTextStyle.small),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (_type != _DocType.other)
          AppOutlineButton(label: 'In', icon: Icons.print_outlined, onPressed: _url == null ? null : _print),
        AppButton(label: 'Tải về', icon: Icons.download_rounded, loading: _busy, onPressed: _url == null ? null : _download),
      ],
    );
  }
}
