part of 'exam_decision.dart';

/// One piece of running text in an [OfficialLetter]: a justified paragraph (with its first line
/// indented and an optional bold [lead] such as "Điều 1."), or an indented [line] of a list.
class LetterPart {
  final String text;
  final String? lead;
  final bool italic;
  final bool line;
  final bool centered;

  /// A section's heading, in bold.
  final bool heading;

  const LetterPart(this.text, {this.lead, this.italic = false, this.line = false, this.centered = false, this.heading = false});
}

/// A table after the letter, on a page of its own; the second column takes the free width.
class LetterTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  const LetterTable({required this.title, required this.headers, required this.rows});
}

/// A picture after the letter with its caption; pictures other than JPEG and PNG are converted.
class LetterPhoto {
  final Uint8List bytes;
  final String caption;
  final bool png;
  final int width;
  final int height;

  const LetterPhoto._(this.bytes, this.caption, this.png, this.width, this.height);

  /// Null when [bytes] is not a picture this can read.
  static LetterPhoto? of(Uint8List bytes, String caption) {
    try {
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final jpg = bytes.length > 4 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      final picture = img.decodeImage(bytes);
      if (picture == null) return null;
      return LetterPhoto._(png || jpg ? bytes : img.encodeJpg(picture, quality: 88), caption.trim(), png, picture.width, picture.height);
    } catch (_) {
      return null;
    }
  }

  /// Its size on paper in mm, two to a page.
  (double, double) get mm {
    const maxW = 155.0, maxH = 100.0;
    final ratio = width / height;
    return ratio > maxW / maxH ? (maxW, maxW / ratio) : (maxH * ratio, maxH);
  }
}

/// A one-page administrative paper on A4 portrait (Word and PDF, Times-like faces), laid out like
/// the federation's decisions: the two headings, number and date, title and subject, then the
/// running text, "Nơi nhận" and the signer's place. No stamp or signature is ever drawn.
class OfficialLetter {
  /// The left heading's lines, the last one bold (the issuing body).
  final List<String> issuer;
  final String number;
  final String dateLine;

  /// "QUYẾT ĐỊNH", "TỜ TRÌNH".
  final String kind;
  final String subject;

  /// "Kính gửi: …"; empty = none.
  final String recipient;

  /// "CHỦ TỊCH LIÊN ĐOÀN …" above the grounds; empty = none.
  final String authority;
  final List<String> grounds;

  /// "QUYẾT ĐỊNH:" between the grounds and the articles; empty = none.
  final String decides;
  final List<LetterPart> body;
  final List<String> recipients;

  /// The headings over the signature ("TM. BAN CHẤP HÀNH", "CHỦ TỊCH").
  final List<String> signerHeadings;
  final String signerName;
  final String title;
  final DateTime createdAt;

  /// What follows the signature, from a new page.
  final LetterTable? table;
  final List<LetterPhoto> photos;

  OfficialLetter({
    required this.issuer,
    required this.number,
    required this.dateLine,
    required this.kind,
    required this.subject,
    this.recipient = '',
    this.authority = '',
    this.grounds = const [],
    this.decides = '',
    required this.body,
    required this.recipients,
    required this.signerHeadings,
    required this.signerName,
    required this.title,
    this.table,
    this.photos = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  static const nationHeading = 'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM';

  /// Every text the letter prints, for checks.
  List<String> get texts => [
        ...issuer, number, dateLine, kind, subject, recipient, authority, ...grounds, decides,
        for (final p in body) [?p.lead, p.text].join(' '), ...recipients, ...signerHeadings, signerName,
        if (table case final t?) ...[t.title, ...t.headers, for (final r in t.rows) ...r],
        for (final p in photos) p.caption,
      ];

  // ---------------------------------------------------------------- docx

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': photos.isEmpty
            ? _requestContentTypes
            : _requestContentTypes.replaceFirst('<Override',
                '<Default Extension="png" ContentType="image/png"/><Default Extension="jpg" ContentType="image/jpeg"/><Override'),
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
        'word/styles.xml': _styles,
        'word/_rels/document.xml.rels': _requestDocumentRels.replaceFirst('</Relationships>', [
          for (final (i, p) in photos.indexed)
            '<Relationship Id="rIdPhoto$i" Type="$_odRel/image" Target="media/photo$i.${p.png ? 'png' : 'jpg'}"/>',
          '</Relationships>',
        ].join()),
        for (final (i, p) in photos.indexed) 'word/media/photo$i.${p.png ? 'png' : 'jpg'}': p.bytes,
      }, createdAt);

  static const _pageBreak = '<w:p><w:pPr><w:spacing w:before="0" w:after="0"/></w:pPr><w:r><w:br w:type="page"/></w:r></w:p>';

  /// The table with single borders; the second column to the left, the others centred.
  static String _docxTable(LetterTable t, int pageWidth) {
    const narrow = 1050;
    final widths = [for (var i = 0; i < t.headers.length; i++) i == 1 ? pageWidth - narrow * (t.headers.length - 1) : narrow];
    final b = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="$pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="single" w:sz="4" w:space="0" w:color="auto"/>');
    }
    b.write('</w:tblBorders></w:tblPr><w:tblGrid>${[for (final w in widths) '<w:gridCol w:w="$w"/>'].join()}</w:tblGrid>');
    for (final (i, row) in [t.headers, ...t.rows].indexed) {
      b.write('<w:tr><w:trPr><w:cantSplit/>${i == 0 ? '<w:tblHeader/>' : ''}</w:trPr>');
      for (final (c, text) in row.indexed) {
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[c]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
            '${ExamDecision._p(text, bold: i == 0, center: i == 0 || c != 1, size: 26, before: 40)}</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');
    return b.toString();
  }

  static String _docxPhoto(int i, LetterPhoto p) {
    final (w, h) = p.mm;
    final cx = (w * 36000).round(), cy = (h * 36000).round();
    return '<w:p><w:pPr><w:keepNext/><w:spacing w:before="120" w:after="60"/><w:jc w:val="center"/></w:pPr>'
        '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0" xmlns:wp="$_sigWpNs">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="${i + 10}" name="Ảnh ${i + 1}"/>'
        '<a:graphic xmlns:a="$_sigANs"><a:graphicData uri="$_sigPicNs"><pic:pic xmlns:pic="$_sigPicNs">'
        '<pic:nvPicPr><pic:cNvPr id="${i + 10}" name="photo$i"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="rIdPhoto$i"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r></w:p>'
        '${ExamDecision._p(p.caption, italic: true, center: true, size: 26, after: 200)}';
  }

  String _document() {
    const pageWidth = 11906 - 1701 - 1134;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel"><w:body>');
    const left = 4000, right = pageWidth - left;
    // the issuer's last line stays on one line of the left cell, smaller if too long
    int fit(String text, {bool bold = false}) => (ExamRequest.fitSize(text, 183, 13, bold: bold) * 2).round();
    b.write(ExamDecision._grid([left, right], [
      [
        [
          for (final (i, l) in issuer.indexed)
            i == issuer.length - 1 ? ExamDecision._p(l, bold: true, center: true, size: fit(l, bold: true)) : ExamDecision._p(l, center: true, size: 26),
        ].join() +
            ExamDecision._rule(1300, left),
        ExamDecision._p(nationHeading, bold: true, center: true, size: (ExamRequest.fitSize(nationHeading, 236, 12.5, bold: true) * 2).round()) +
            ExamDecision._p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true),
      ],
      [
        ExamDecision._p(number, center: true, size: 26, before: 120),
        ExamDecision._p(dateLine, italic: true, center: true, size: 26, before: 120),
      ],
    ]));
    b.write(ExamDecision._p(kind, bold: true, center: true, before: 360));
    b.write(ExamDecision._p(subject, bold: true, center: true));
    b.write(ExamDecision._rule(2200, pageWidth));
    if (recipient.isNotEmpty) b.write(ExamDecision._p(recipient, center: true, before: 240, after: 240));
    if (authority.isNotEmpty) b.write(ExamDecision._p(authority, bold: true, center: true, before: 240, after: 240));
    for (final g in grounds) {
      b.write(ExamDecision._para(g, italic: true));
    }
    if (decides.isNotEmpty) b.write(ExamDecision._p(decides, bold: true, center: true, before: 120, after: 120));
    for (final p in body) {
      if (p.heading) {
        b.write('<w:p><w:pPr><w:keepNext/><w:spacing w:before="60" w:after="80"/><w:ind w:firstLine="567"/>'
            '${ExamDecision._rPr(bold: true)}</w:pPr>${ExamDecision._run(p.text, bold: true)}</w:p>');
      } else if (p.centered) {
        b.write(ExamDecision._p(p.text, italic: p.italic, center: true, after: 100));
      } else if (p.line) {
        b.write('<w:p><w:pPr><w:spacing w:before="0" w:after="80"/><w:ind w:left="567"/><w:jc w:val="both"/>'
            '${ExamDecision._rPr(italic: p.italic)}</w:pPr>${ExamDecision._run(p.text, italic: p.italic)}</w:p>');
      } else {
        b.write(ExamDecision._para(p.text, lead: p.lead, italic: p.italic));
      }
    }
    b.write(ExamDecision._grid([4300, pageWidth - 4300], [
      [
        ExamDecision._p('Nơi nhận:', bold: true, italic: true, size: 24, before: 240) +
            [for (final r in recipients) ExamDecision._p(r, size: 22)].join(),
        [for (final (i, h) in signerHeadings.indexed) ExamDecision._p(h, bold: true, center: true, before: i == 0 ? 240 : 0)].join() +
            ExamDecision._p('', after: 0) * 4 +
            ExamDecision._p(signerName.trim().isEmpty ? '…………………………' : signerName.trim(), bold: true, center: true),
      ],
    ]));
    if (table case final t?) {
      b
        ..write(_pageBreak)
        ..write(ExamDecision._p(t.title, bold: true, center: true, after: 160))
        ..write(_docxTable(t, pageWidth));
    }
    if (photos.isNotEmpty) {
      b
        ..write(_pageBreak)
        ..write(ExamDecision._p('MỘT SỐ HÌNH ẢNH', bold: true, center: true, after: 120));
      for (final (i, p) in photos.indexed) {
        b.write(_docxPhoto(i, p));
      }
    }
    b.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" '
        'w:left="1701" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  // ---------------------------------------------------------------- pdf

  Future<Uint8List> toPdf(DecisionFonts fonts) async {
    final doc = pw.Document(
      title: title,
      creator: kFederationName,
      theme: pw.ThemeData.withFont(
        base: pw.Font.ttf(fonts.regular),
        bold: pw.Font.ttf(fonts.bold),
        italic: pw.Font.ttf(fonts.italic),
        boldItalic: pw.Font.ttf(fonts.boldItalic),
      ),
    );
    const cm = PdfPageFormat.cm;
    pw.TextStyle style({bool bold = false, bool italic = false, bool underline = false, double size = 14}) => pw.TextStyle(
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
          decoration: underline ? pw.TextDecoration.underline : null,
          lineSpacing: 1.5,
        );
    pw.Widget centered(String text, {bool bold = false, bool italic = false, bool underline = false, double size = 14}) =>
        pw.SizedBox(
          width: double.infinity,
          child: pw.Text(composeVi(text), textAlign: pw.TextAlign.center, style: style(bold: bold, italic: italic, underline: underline, size: size)),
        );
    pw.Widget rule(double length) => pw.Center(child: pw.Container(width: length, height: 0.8, color: PdfColors.black));
    pw.Widget para(String text, {String? lead, bool italic = false}) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.RichText(
              textAlign: pw.TextAlign.justify,
              text: pw.TextSpan(style: style(italic: italic), children: [
                pw.WidgetSpan(child: pw.SizedBox(width: 1 * cm)),
                if (lead != null) pw.TextSpan(text: composeVi('$lead '), style: style(bold: true)),
                pw.TextSpan(text: composeVi(text)),
              ]),
            ),
          ),
        );
    pw.Widget line(String text, {bool italic = false}) => pw.Padding(
          padding: const pw.EdgeInsets.only(left: 1 * cm, bottom: 4),
          child: pw.SizedBox(width: double.infinity, child: pw.Text(composeVi(text), textAlign: pw.TextAlign.justify, style: style(italic: italic))),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(3 * cm, 2 * cm, 2 * cm, 2 * cm),
      build: (ctx) => [
        pw.Table(columnWidths: const {0: pw.FlexColumnWidth(42), 1: pw.FlexColumnWidth(58)}, children: [
          pw.TableRow(children: [
            pw.Column(children: [
              for (final (i, l) in issuer.indexed)
                i == issuer.length - 1
                    ? centered(l, bold: true, size: ExamRequest.fitSize(l, 186, 13, bold: true))
                    : centered(l, size: 13),
              pw.SizedBox(height: 2),
              rule(2.3 * cm),
            ]),
            pw.Column(children: [
              centered(nationHeading, bold: true, size: ExamRequest.fitSize(nationHeading, 260, 12.5, bold: true)),
              centered('Độc lập – Tự do – Hạnh phúc', bold: true, underline: true, size: 13),
            ]),
          ]),
          pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(number, size: 13)),
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(dateLine, italic: true, size: 13)),
          ]),
        ]),
        pw.SizedBox(height: 20),
        centered(kind, bold: true),
        centered(subject, bold: true),
        pw.SizedBox(height: 2),
        rule(3.9 * cm),
        if (recipient.isNotEmpty) ...[pw.SizedBox(height: 14), centered(recipient)],
        if (authority.isNotEmpty) ...[pw.SizedBox(height: 14), centered(authority, bold: true)],
        pw.SizedBox(height: 12),
        for (final g in grounds) para(g, italic: true),
        if (decides.isNotEmpty) ...[pw.SizedBox(height: 4), centered(decides, bold: true), pw.SizedBox(height: 8)],
        for (final p in body)
          if (p.heading)
            pw.Padding(padding: const pw.EdgeInsets.only(left: 1 * cm, top: 2, bottom: 5), child: pw.Text(composeVi(p.text), style: style(bold: true)))
          else if (p.centered)
            centered(p.text, italic: p.italic)
          else if (p.line)
            line(p.text, italic: p.italic)
          else
            para(p.text, lead: p.lead, italic: p.italic),
        pw.SizedBox(height: 14),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            flex: 45,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Nơi nhận:', style: style(bold: true, italic: true, size: 12)),
              for (final r in recipients) pw.Text(composeVi(r), style: style(size: 11)),
            ]),
          ),
          pw.Expanded(
            flex: 55,
            child: pw.Column(children: [
              for (final h in signerHeadings) centered(h, bold: true),
              pw.SizedBox(height: 80),
              centered(signerName.trim().isEmpty ? '…………………………' : signerName.trim(), bold: true),
            ]),
          ),
        ]),
        if (table case final t?) ...[
          pw.NewPage(),
          centered(t.title, bold: true),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(width: 0.6),
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: {
              for (var i = 0; i < t.headers.length; i++) i: i == 1 ? const pw.FlexColumnWidth() : const pw.FixedColumnWidth(1.85 * cm),
            },
            children: [
              for (final (i, row) in [t.headers, ...t.rows].indexed)
                pw.TableRow(repeat: i == 0, children: [
                  for (final (c, text) in row.indexed)
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                      child: pw.Text(composeVi(text),
                          textAlign: i == 0 || c != 1 ? pw.TextAlign.center : pw.TextAlign.left, style: style(bold: i == 0, size: 13)),
                    ),
                ]),
            ],
          ),
        ],
        if (photos.isNotEmpty) ...[
          pw.NewPage(),
          centered('MỘT SỐ HÌNH ẢNH', bold: true),
          for (final p in photos)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.only(top: 8, bottom: 6),
              child: pw.Column(children: [
                pw.Image(pw.MemoryImage(p.bytes),
                    width: p.mm.$1 * PdfPageFormat.mm, height: p.mm.$2 * PdfPageFormat.mm, fit: pw.BoxFit.contain),
                if (p.caption.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: centered(p.caption, italic: true, size: 13)),
              ]),
            ),
        ],
      ],
    ));
    return doc.save();
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
String _dmy(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
const _letterDots = '……………………';

/// "từ ngày 20/12/2026 đến ngày 21/12/2026", or "ngày 20/12/2026" for one day.
String tournamentDatesPhrase(DateTime start, int days) {
  if (days <= 1) return 'ngày ${_dmy(start)}';
  return 'từ ngày ${_dmy(start)} đến ngày ${_dmy(start.add(Duration(days: days - 1)))}';
}

/// "Nhà thi đấu …, xã …": the place and the commune, or dots.
String _placeWithCommune(String location, String commune) {
  final parts = [location.trim(), commune.trim()].where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? '$_letterDots$_letterDots' : parts.join(', ');
}

/// A club's request to the federation to hold a tournament ("Tờ trình xin tổ chức giải"), made by
/// the site from what the club typed; the head signs the printed copy by hand.
OfficialLetter tournamentRequestLetter({
  required String clubName,
  required String tournamentName,
  required DateTime startDate,
  int days = 1,
  String location = '',
  String commune = '',
  int? expectedAthletes,
  String categories = '',
  String note = '',
  String headName = '',
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime.now();
  final short = ExamDecision.shortClubName(clubName);
  final lines = [for (final l in categories.split('\n')) if (l.trim().isNotEmpty) l.trim()];
  return OfficialLetter(
    issuer: ['LIÊN ĐOÀN KARATE', 'TỈNH LÂM ĐỒNG', 'CLB KARATE ${short.toUpperCase()}'],
    number: 'Số:${ExamDecision._gap(8)}/TTr-CLB',
    dateLine: 'Lâm Đồng, ngày ${_two(at.day)} tháng ${_two(at.month)} năm ${at.year}',
    kind: 'TỜ TRÌNH',
    subject: 'Về việc xin tổ chức ${tournamentName.trim()}',
    recipient: 'Kính gửi: Ban chấp hành Liên đoàn Karate tỉnh Lâm Đồng',
    body: [
      LetterPart('Câu lạc bộ Karate $short kính trình Ban chấp hành Liên đoàn cho phép Câu lạc bộ tổ chức giải '
          'với các nội dung như sau:'),
      LetterPart('- Tên giải: ${tournamentName.trim()}.', line: true),
      LetterPart('- Thời gian: ${tournamentDatesPhrase(startDate, days)}.', line: true),
      LetterPart('- Địa điểm: ${_placeWithCommune(location, commune)}.', line: true),
      LetterPart('- Số vận động viên dự kiến: ${expectedAthletes == null ? _letterDots : '$expectedAthletes vận động viên'}.', line: true),
      if (lines.isNotEmpty) ...[
        const LetterPart('- Nội dung thi đấu dự kiến:', line: true),
        for (final l in lines) LetterPart('+ $l', line: true),
      ],
      if (note.trim().isNotEmpty) LetterPart('- Đề xuất khác: ${note.trim()}', line: true),
      LetterPart('Câu lạc bộ Karate $short xin cam kết tổ chức giải theo đúng Luật thi đấu Karate hiện hành và các quy định '
          'của Liên đoàn, bảo đảm an ninh, an toàn và y tế cho vận động viên; rất mong nhận được sự chấp thuận của '
          'Ban chấp hành Liên đoàn.'),
      const LetterPart('Trân trọng!'),
    ],
    recipients: const ['- Như trên;', '- Lưu: CLB.'],
    signerHeadings: const ['TM. CÂU LẠC BỘ', 'CHỦ NHIỆM'],
    signerName: headName,
    title: 'Tờ trình xin tổ chức giải',
    createdAt: at,
  );
}

/// The federation's decision allowing a club to hold a tournament ("Quyết định cho phép tổ chức
/// giải"), numbered from the federation's book of decisions; the day of signing is the decision's date.
OfficialLetter tournamentApprovalDecision({
  required String clubName,
  required String tournamentName,
  required DateTime startDate,
  int days = 1,
  String location = '',
  String commune = '',
  DateTime? requestDate,
  String number = '',
  DateTime? decisionDate,
  String signerTitle = 'Chủ tịch',
  String signerName = '',
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime.now();
  final short = ExamDecision.shortClubName(clubName);
  final office = ExamDecision.officeOf(signerTitle);
  final n = number.trim();
  final d = decisionDate;
  return OfficialLetter(
    issuer: ['UBND TỈNH LÂM ĐỒNG', 'LIÊN ĐOÀN KARATE'],
    number: n.isEmpty ? ExamDecision.number : (n.contains('/') ? 'Số: $n' : 'Số: $n/QĐ-LĐKRT'),
    dateLine: d == null
        ? 'Lâm Đồng, ngày${ExamDecision._gap(7)}tháng ${at.month} năm ${at.year}'
        : 'Lâm Đồng, ngày ${_two(d.day)} tháng ${_two(d.month)} năm ${d.year}',
    kind: 'QUYẾT ĐỊNH',
    subject: 'Về việc cho phép Câu lạc bộ Karate $short tổ chức ${tournamentName.trim()}',
    authority: '$office Liên đoàn Karate tỉnh Lâm Đồng'.toUpperCase(),
    grounds: [
      kFederationRulesGround,
      'Căn cứ Tờ trình ngày ${requestDate == null ? _letterDots : _dmy(requestDate)} của Câu lạc bộ Karate $short '
          'về việc xin tổ chức giải;',
      'Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,',
    ],
    decides: 'QUYẾT ĐỊNH:',
    body: [
      LetterPart('Cho phép Câu lạc bộ Karate $short tổ chức ${tournamentName.trim()}:', lead: 'Điều 1.'),
      LetterPart('1. Thời gian: ${tournamentDatesPhrase(startDate, days)}.', line: true),
      LetterPart('2. Địa điểm: ${_placeWithCommune(location, commune)}.', line: true),
      LetterPart('Câu lạc bộ Karate $short có trách nhiệm xây dựng Điều lệ giải gửi Liên đoàn; tổ chức giải theo đúng '
          'Luật thi đấu Karate hiện hành và các quy định của Liên đoàn; bảo đảm an ninh, an toàn, y tế cho vận động viên '
          'và báo cáo kết quả về Liên đoàn sau khi kết thúc giải.', lead: 'Điều 2.'),
      const LetterPart('Quyết định này có hiệu lực kể từ ngày ký.', lead: 'Điều 3.'),
      LetterPart('Ban Thường vụ Liên đoàn và Câu lạc bộ Karate $short chịu trách nhiệm thi hành Quyết định này./.'),
    ],
    recipients: ['- Như Điều 3;', '- CLB Karate $short;', '- Lưu: LĐ.'],
    signerHeadings: ['TM. BAN CHẤP HÀNH', office.toUpperCase()],
    signerName: signerName,
    title: 'Quyết định cho phép tổ chức giải',
    createdAt: at,
  );
}

String _numberLine(String number) {
  final n = number.trim();
  return n.isEmpty ? ExamDecision.number : (n.contains('/') ? 'Số: $n' : 'Số: $n/QĐ-LĐKRT');
}

String _decisionDateLine(DateTime? d, DateTime at) => d == null
    ? 'Lâm Đồng, ngày${ExamDecision._gap(7)}tháng ${at.month} năm ${at.year}'
    : 'Lâm Đồng, ngày ${_two(d.day)} tháng ${_two(d.month)} năm ${d.year}';

/// "các Ông", "các Bà" or "các Ông, Bà", as the members are.
String _people(List<ExamJudge> members) {
  final kinds = {for (final m in members) m.salutation};
  if (kinds.length == 1) return 'các ${kinds.single}';
  return kinds.isEmpty ? 'các Ông' : 'các Ông, Bà';
}

/// The federation's decision to hold a tournament itself ("Quyết định tổ chức giải").
OfficialLetter tournamentPlanDecision({
  required String tournamentName,
  required DateTime startDate,
  int days = 1,
  String location = '',
  String number = '',
  DateTime? decisionDate,
  String signerTitle = 'Chủ tịch',
  String signerName = '',
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime.now();
  final office = ExamDecision.officeOf(signerTitle);
  final name = tournamentName.trim();
  return OfficialLetter(
    issuer: ['UBND TỈNH LÂM ĐỒNG', 'LIÊN ĐOÀN KARATE'],
    number: _numberLine(number),
    dateLine: _decisionDateLine(decisionDate, at),
    kind: 'QUYẾT ĐỊNH',
    subject: 'Về việc tổ chức $name',
    authority: '$office Liên đoàn Karate tỉnh Lâm Đồng'.toUpperCase(),
    grounds: [kFederationRulesGround, 'Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,'],
    decides: 'QUYẾT ĐỊNH:',
    body: [
      LetterPart('Tổ chức $name:', lead: 'Điều 1.'),
      LetterPart('1. Thời gian: ${tournamentDatesPhrase(startDate, days)}.', line: true),
      LetterPart('2. Địa điểm: ${location.trim().isEmpty ? '$_letterDots$_letterDots' : location.trim()}.', line: true),
      const LetterPart('3. Đối tượng: vận động viên các câu lạc bộ, đơn vị theo Điều lệ giải.', line: true),
      const LetterPart('Giao Ban tổ chức giải xây dựng Điều lệ, kế hoạch và tổ chức giải theo đúng Luật thi đấu Karate hiện hành '
          'và các quy định của Liên đoàn; bảo đảm an ninh, an toàn, y tế cho vận động viên và báo cáo kết quả về Ban chấp hành '
          'Liên đoàn sau khi kết thúc giải.', lead: 'Điều 2.'),
      const LetterPart('Quyết định này có hiệu lực kể từ ngày ký.', lead: 'Điều 3.'),
      const LetterPart('Ban Thường vụ Liên đoàn, Ban tổ chức giải và các câu lạc bộ, đơn vị tham gia giải chịu trách nhiệm thi hành '
          'Quyết định này./.'),
    ],
    recipients: const ['- Như Điều 3;', '- Các CLB trực thuộc;', '- Lưu: LĐ.'],
    signerHeadings: ['TM. BAN CHẤP HÀNH', office.toUpperCase()],
    signerName: signerName,
    title: 'Quyết định tổ chức giải',
    createdAt: at,
  );
}

/// The federation's decision forming a tournament's organising committee ("Quyết định thành lập
/// Ban tổ chức giải"), one line per member.
OfficialLetter tournamentCommitteeDecision({
  required String tournamentName,
  required List<ExamJudge> members,
  String planNumber = '',
  DateTime? planDate,
  String number = '',
  DateTime? decisionDate,
  String signerTitle = 'Chủ tịch',
  String signerName = '',
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime.now();
  final office = ExamDecision.officeOf(signerTitle);
  final name = tournamentName.trim();
  final people = _people(members);
  final plan = planNumber.trim();
  return OfficialLetter(
    issuer: ['UBND TỈNH LÂM ĐỒNG', 'LIÊN ĐOÀN KARATE'],
    number: _numberLine(number),
    dateLine: _decisionDateLine(decisionDate, at),
    kind: 'QUYẾT ĐỊNH',
    subject: 'Về việc thành lập Ban tổ chức $name',
    authority: '$office Liên đoàn Karate tỉnh Lâm Đồng'.toUpperCase(),
    grounds: [
      kFederationRulesGround,
      if (plan.isNotEmpty)
        'Căn cứ Quyết định số ${plan.contains('/') ? plan : '$plan/QĐ-LĐKRT'}${planDate == null ? '' : ' ngày ${_dmy(planDate)}'} '
            'của Liên đoàn Karate tỉnh Lâm Đồng về việc tổ chức $name;',
      'Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,',
    ],
    decides: 'QUYẾT ĐỊNH:',
    body: [
      LetterPart('Thành lập Ban tổ chức $name gồm $people có tên sau:', lead: 'Điều 1.'),
      for (final (i, m) in members.indexed)
        LetterPart(
          '${i + 1}. ${m.salutation} ${m.name.trim()}${m.position.trim().isEmpty ? '' : ', ${m.position.trim()}'}'
          '${m.role.trim().isEmpty ? '' : ' – ${m.role.trim()}'};',
          line: true,
        ),
      const LetterPart('Ban tổ chức có nhiệm vụ xây dựng Điều lệ, kế hoạch và điều hành giải; phân công nhiệm vụ cho các thành viên, '
          'báo cáo kết quả về Ban chấp hành Liên đoàn và tự giải thể sau khi hoàn thành nhiệm vụ.', lead: 'Điều 2.'),
      const LetterPart('Quyết định này có hiệu lực kể từ ngày ký.', lead: 'Điều 3.'),
      LetterPart('Ban Thường vụ Liên đoàn và $people có tên tại Điều 1 chịu trách nhiệm thi hành Quyết định này./.'),
    ],
    recipients: const ['- Như Điều 3;', '- Lưu: LĐ.'],
    signerHeadings: ['TM. BAN CHẤP HÀNH', office.toUpperCase()],
    signerName: signerName,
    title: 'Quyết định thành lập Ban tổ chức giải',
    createdAt: at,
  );
}

/// The organisers' report on a tournament to the federation, laid out as the reports the federation
/// receives: under its own heading, five numbered sections, then the medal standings and pictures.
OfficialLetter tournamentReportLetter(ReportContent c, {List<LetterPhoto> photos = const [], DateTime? createdAt}) {
  final at = createdAt ?? DateTime.now();
  final d = c.date;
  final organizer = c.organizer.trim().isEmpty ? 'Ban tổ chức giải' : c.organizer.trim();
  final name = c.tournamentName.trim();
  List<LetterPart> lines(String text) => [for (final l in text.split('\n')) if (l.trim().isNotEmpty) LetterPart(l.trim())];
  final n = c.number.trim();
  final attached = [if (c.tally.isNotEmpty) 'bảng tổng sắp huy chương', if (photos.isNotEmpty) 'các hình ảnh'];
  return OfficialLetter(
    issuer: ['LIÊN ĐOÀN KARATE', 'TỈNH LÂM ĐỒNG', organizer.toUpperCase()],
    number: n.isEmpty ? 'Số:${ExamDecision._gap(8)}/BC' : (n.contains('/') ? 'Số: $n' : 'Số: $n/BC'),
    dateLine: '${c.place.trim().isEmpty ? 'Lâm Đồng' : c.place.trim()}, '
        '${d == null ? 'ngày${ExamDecision._gap(7)}tháng${ExamDecision._gap(7)}năm ${at.year}' : 'ngày ${_two(d.day)} tháng ${_two(d.month)} năm ${d.year}'}',
    kind: 'BÁO CÁO',
    subject: 'Kết quả $name',
    body: [
      ...lines(c.grounds),
      LetterPart('$organizer báo cáo kết quả $name như sau:'),
      const LetterPart('1. Thời gian và địa điểm', heading: true),
      LetterPart('- Thời gian tổ chức: ${c.time.trim()}.'),
      LetterPart('- Địa điểm: ${c.location.trim()}.'),
      const LetterPart('2. Thành phần Ban Tổ chức và Trọng tài', heading: true),
      const LetterPart('a. Thành phần Ban Tổ chức', heading: true),
      ...lines(c.committee),
      const LetterPart('b. Trọng tài điều hành', heading: true),
      ...lines(c.referees),
      const LetterPart('3. Số lượng đoàn và vận động viên tham gia', heading: true),
      ...lines(c.units),
      const LetterPart('4. Các lứa tuổi và nội dung thi đấu', heading: true),
      ...lines(c.categories),
      const LetterPart('5. Kết quả toàn đoàn', heading: true),
      ...lines(c.results),
      if (c.remarks.trim().isNotEmpty) ...[
        const LetterPart('6. Đánh giá, kiến nghị', heading: true),
        ...lines(c.remarks),
      ],
      LetterPart('Trên đây là kết quả tổ chức $name.'),
      if (attached.isNotEmpty) LetterPart('(Kèm theo ${attached.join(' và ')})', italic: true, centered: true),
    ],
    recipients: const ['- Liên đoàn Karate tỉnh Lâm Đồng;', '- Lưu.'],
    signerHeadings: [for (final h in c.signerTitle.split('\n')) if (h.trim().isNotEmpty) h.trim().toUpperCase()],
    signerName: c.signerName,
    title: 'Báo cáo kết quả giải',
    table: c.tally.isEmpty
        ? null
        : LetterTable(
            title: 'BẢNG TỔNG SẮP HUY CHƯƠNG',
            headers: const ['Hạng', 'Đơn vị', 'Vàng', 'Bạc', 'Đồng', 'Tổng'],
            rows: [
              for (final r in c.tally) ['${r.rank}', r.name, '${r.gold}', '${r.silver}', '${r.bronze}', '${r.total}'],
            ],
          ),
    photos: photos,
    createdAt: at,
  );
}
