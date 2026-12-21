part of 'exam_decision.dart';

/// Ground every request quotes: the federation's training and belt exam programme.
const String kExamProgramGround = 'Căn cứ Quyết định số 05/QĐ-LĐKRT ngày 16/01/2026 của Liên đoàn Karate tỉnh Lâm Đồng '
    'về việc ban hành Chương trình huấn luyện và thi lên đai.';

/// "7:30", "07:30", "7h30", "7h", "7.30" or "14g" → "07:30" / "14:00"; null when it is not a time of day.
String? parseExamTime(String text) {
  final m = RegExp(r'^(\d{1,2})\s*(?:[:hg.]\s*(\d{2})?)?$', caseSensitive: false).firstMatch(text.trim());
  if (m == null) return null;
  final h = int.parse(m[1]!);
  final min = int.parse(m[2] ?? '0');
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

/// One candidate on the list sent with the request.
class ExamRequestRow {
  final String name;
  final int birthYear;
  final String gender;
  final String club;
  final String currentBelt;

  /// The exam level as stored ([kExamTargetBelts]).
  final String level;

  const ExamRequestRow({
    required this.name,
    required this.birthYear,
    this.gender = '',
    required this.club,
    this.currentBelt = '',
    required this.level,
  });
}

/// The club's request to hold a belt exam ("Tờ trình tổ chức thi lên đai"), laid out like the
/// federation's form (sent by the user on 2026-12-21): the request on A4 portrait, then the list of
/// candidates on A4 landscape. The count and the list are those registered when it is made.
class ExamRequest {
  /// The club that holds the exam and sends the request.
  final String clubName;

  /// "Phường Xuân Hương - Đà Lạt", "Xã …", "Đặc khu …"; empty = left as dots.
  final String commune;
  final String location;
  final DateTime examDate;

  /// "HH:MM", 24 hours; empty = left as dots.
  final String examTime;
  final List<ExamRequestRow> rows;

  /// The club's running number of the request in the exam's year, from 1 (null = left blank).
  final int? serial;

  /// Printed under the signature; empty = left as dots.
  final String headName;

  /// The head's signature (a transparent PNG from [signatureFromPicture]), set only when the head
  /// sends the request from their own account; null leaves the place to sign by hand.
  final Uint8List? signature;
  final DateTime createdAt;

  ExamRequest({
    required this.clubName,
    required this.examDate,
    required this.rows,
    this.commune = '',
    this.location = '',
    this.examTime = '',
    this.headName = '',
    this.signature,
    this.serial,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  static const _dots = '……………………';

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// The name after "Câu lạc bộ Karate", without its own "CLB" / "Karate".
  String get clubShort => ExamDecision.shortClubName(clubName);
  String get clubHeading => 'CLB KARATE ${clubShort.toUpperCase()}';

  String get number => serial == null ? 'Số:${' ' * 8}/TTr-CLB' : 'Số: $serial/TTr-CLB';

  static const nationHeading = 'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM';

  // Advance widths of Times New Roman (and its clone Tinos) capitals, in thousandths of an em.
  // Accented capitals take the width of their base letter.
  static const _regular = 'A722B667C667D722E611F556G722H722I333J389K722L611M889N722O722P556Q722R667S556T611U722V722W944X722Y722Z611';
  static const _bold = 'A722B667C722D722E667F611G778H778I389J500K778L667M944N722O778P611Q778R722S556T667U722V722W1000X722Y722Z667';
  static final _widths = [
    for (final table in [_regular, _bold])
      {for (final m in RegExp(r'([A-Z])(\d+)').allMatches(table)) m[1]!: int.parse(m[2]!) / 1000},
  ];
  static const _base = {
    'À': 'A', 'Á': 'A', 'Ả': 'A', 'Ã': 'A', 'Ạ': 'A', 'Ă': 'A', 'Ằ': 'A', 'Ắ': 'A', 'Ẳ': 'A', 'Ẵ': 'A', 'Ặ': 'A',
    'Â': 'A', 'Ầ': 'A', 'Ấ': 'A', 'Ẩ': 'A', 'Ẫ': 'A', 'Ậ': 'A', 'Đ': 'D', 'È': 'E', 'É': 'E', 'Ẻ': 'E', 'Ẽ': 'E',
    'Ẹ': 'E', 'Ê': 'E', 'Ề': 'E', 'Ế': 'E', 'Ể': 'E', 'Ễ': 'E', 'Ệ': 'E', 'Ì': 'I', 'Í': 'I', 'Ỉ': 'I', 'Ĩ': 'I',
    'Ị': 'I', 'Ò': 'O', 'Ó': 'O', 'Ỏ': 'O', 'Õ': 'O', 'Ọ': 'O', 'Ô': 'O', 'Ồ': 'O', 'Ố': 'O', 'Ổ': 'O', 'Ỗ': 'O',
    'Ộ': 'O', 'Ơ': 'O', 'Ờ': 'O', 'Ớ': 'O', 'Ở': 'O', 'Ỡ': 'O', 'Ợ': 'O', 'Ù': 'U', 'Ú': 'U', 'Ủ': 'U', 'Ũ': 'U',
    'Ụ': 'U', 'Ư': 'U', 'Ừ': 'U', 'Ứ': 'U', 'Ử': 'U', 'Ữ': 'U', 'Ự': 'U', 'Ỳ': 'Y', 'Ý': 'Y', 'Ỷ': 'Y', 'Ỹ': 'Y',
    'Ỵ': 'Y',
  };

  /// Width of [text] in Times New Roman, in ems (lower case and other signs at a rough average).
  static double timesWidth(String text, {bool bold = false}) {
    var w = 0.0;
    for (final ch in composeVi(text).split('')) {
      final c = _base[ch] ?? ch;
      w += _widths[bold ? 1 : 0][c] ??
          switch (c) {
            ' ' => 0.25,
            '-' || '(' || ')' => 0.333,
            '.' || ',' => 0.25,
            _ => 0.5,
          };
    }
    return w;
  }

  /// Largest size in points, at most [maxPt] and in half-point steps, that keeps [text] on one line
  /// [widthPt] wide.
  static double fitSize(String text, double widthPt, double maxPt, {bool bold = false}) {
    final w = timesWidth(text, bold: bold);
    if (w <= 0) return maxPt;
    final fit = (widthPt / w * 2).floorToDouble() / 2;
    return fit < maxPt ? (fit < 8 ? 8 : fit) : maxPt;
  }
  String get dateLine => 'Lâm Đồng, ngày ${_two(createdAt.day)} tháng ${_two(createdAt.month)} năm ${createdAt.year}';

  /// "phường Xuân Hương - Đà Lạt": the kind of unit in lower case, as in running text.
  String get communePhrase {
    final c = commune.trim();
    if (c.isEmpty) return 'xã/phường/đặc khu$_dots';
    return '${c[0].toLowerCase()}${c.substring(1)}';
  }

  String get subject => 'Về việc tổ chức kỳ thi lên đai tại $communePhrase';
  String get recipient => 'Kính gửi: Ban chấp hành Liên đoàn Karate tỉnh Lâm Đồng';
  String get intro => 'Câu lạc bộ Karate $clubShort kính trình Ban chấp hành Liên đoàn về việc tổ chức kỳ thi lên đai '
      'với các nội dung như sau:';

  String get timeLine {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(examTime.trim());
    final time = m == null ? '$_dots giờ $_dots' : '${_two(int.parse(m[1]!))} giờ ${m[2]}';
    return '- Thời gian: $time, ngày ${_two(examDate.day)} tháng ${_two(examDate.month)} năm ${examDate.year}.';
  }

  String get placeLine => '- Địa điểm: ${location.trim().isEmpty ? '$_dots$_dots$_dots' : '${location.trim()}.'}';
  String get countLine => '- Số lượng: ${rows.length} võ sinh.';
  String get closing => 'Câu lạc bộ Karate $clubShort rất mong nhận được sự quan tâm của Ban chấp hành Liên đoàn và cử '
      'Ban giám khảo chấm thi kỳ thi lên đai do Câu lạc bộ tổ chức.';
  static const recipients = ['- Như trên;', '- Lưu: CLB.'];

  String get listSubtitle => 'Kèm theo Tờ trình của Câu lạc bộ Karate $clubShort về việc tổ chức kỳ thi lên đai '
      'ngày ${_two(examDate.day)}/${_two(examDate.month)}/${examDate.year}';

  /// Highest level first, then the club, then the order given.
  List<ExamRequestRow> get sortedRows {
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final level = examLevelIndex(b.$2.level).compareTo(examLevelIndex(a.$2.level));
        if (level != 0) return level;
        final club = a.$2.club.compareTo(b.$2.club);
        return club != 0 ? club : a.$1.compareTo(b.$1);
      });
    return [for (final (_, r) in indexed) r];
  }

  static const listColumns = [
    ('STT', 1.1),
    ('Họ và tên', 5.2),
    ('Năm sinh', 1.9),
    ('Giới tính', 1.9),
    ('Câu lạc bộ', 4.6),
    ('Đai hiện tại', 3.4),
    ('Cấp đai thi', 4.2),
  ];

  /// One row of the list.
  List<String> cells(int i, ExamRequestRow r) => [
        '${i + 1}',
        r.name,
        '${r.birthYear}',
        r.gender,
        r.club,
        r.currentBelt,
        ExamDecision.levelName(r.level),
      ];

  // ---------------------------------------------------------------- docx

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': signature == null ? _requestContentTypes : _signedContentTypes,
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
        'word/styles.xml': _styles,
        'word/_rels/document.xml.rels': signature == null ? _requestDocumentRels : _signedDocumentRels,
        'word/media/signature.png': ?signature,
      }, createdAt);

  /// The signature's box: at most 55 × 22 mm, in its own proportions.
  (double, double) get _signatureMm {
    final aspect = signatureAspect(signature!);
    var w = 55.0, h = w / aspect;
    if (h > 22) (h, w) = (22, 22 * aspect);
    return (w, h);
  }

  /// The signature as an inline picture, centred in its own paragraph.
  String _signatureParagraph() {
    final (w, h) = _signatureMm;
    final cx = (w * 36000).round(), cy = (h * 36000).round();
    return '<w:p><w:pPr><w:spacing w:before="60" w:after="60"/><w:jc w:val="center"/></w:pPr>'
        '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0" xmlns:wp="$_sigWpNs">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="1" name="Chữ ký"/>'
        '<a:graphic xmlns:a="$_sigANs"><a:graphicData uri="$_sigPicNs"><pic:pic xmlns:pic="$_sigPicNs">'
        '<pic:nvPicPr><pic:cNvPr id="1" name="signature.png"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="rIdSig"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r></w:p>';
  }

  String _document() {
    const pageWidth = 11906 - 1701 - 1134;
    const listWidth = 16838 - 1134 - 1134;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel"><w:body>');

    const left = 4000, right = pageWidth - left;
    // The club's name stays on one line of the left cell (4000 twips less the cell margins), smaller if too long.
    int fit(String text, {bool bold = false}) => (fitSize(text, 183, 13, bold: bold) * 2).round();
    b.write(ExamDecision._grid([left, right], [
      [
        ExamDecision._p('LIÊN ĐOÀN KARATE', center: true, size: 26) +
            ExamDecision._p('TỈNH LÂM ĐỒNG', center: true, size: 26) +
            ExamDecision._p(clubHeading, bold: true, center: true, size: fit(clubHeading, bold: true)),
        ExamDecision._p(nationHeading, bold: true, center: true, size: (fitSize(nationHeading, 236, 12.5, bold: true) * 2).round()) +
            ExamDecision._p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true),
      ],
      [
        ExamDecision._p(number, center: true, size: 26, before: 120),
        ExamDecision._p(dateLine, italic: true, center: true, size: 26, before: 120),
      ],
    ]));

    b.write(ExamDecision._p('TỜ TRÌNH', bold: true, center: true, before: 360));
    b.write(ExamDecision._p(subject, bold: true, center: true, after: 240));
    b.write(ExamDecision._p(recipient, center: true, after: 240));
    b.write(ExamDecision._para(kExamProgramGround));
    b.write(ExamDecision._para(intro));
    for (final line in [timeLine, placeLine, countLine]) {
      b.write('<w:p><w:pPr><w:spacing w:before="0" w:after="100"/><w:ind w:left="567"/><w:jc w:val="both"/></w:pPr>'
          '${ExamDecision._run(line)}</w:p>');
    }
    b.write(ExamDecision._p('(Kèm theo danh sách đăng ký thi đai)', italic: true, center: true, after: 100));
    b.write(ExamDecision._para(closing));
    b.write(ExamDecision._para('Trân trọng!'));

    b.write(ExamDecision._grid([4300, pageWidth - 4300], [
      [
        ExamDecision._p('Nơi nhận:', bold: true, italic: true, size: 24, before: 240) +
            [for (final r in recipients) ExamDecision._p(r, size: 22)].join(),
        ExamDecision._p('TM. CÂU LẠC BỘ', bold: true, center: true, before: 240, after: 0) +
            ExamDecision._p('CHỦ NHIỆM', bold: true, center: true, after: 0) +
            (signature != null
                ? _signatureParagraph()
                : (headName.trim().isEmpty ? ExamDecision._p('(Ký, ghi rõ họ tên)', italic: true, center: true) : ExamDecision._p('')) +
                    ExamDecision._p('', after: 0) * 4) +
            ExamDecision._p(headName.trim().isEmpty ? '…………………………' : headName.trim(), bold: true, center: true),
      ],
    ]));

    // End of the portrait section; the list on landscape pages.
    b.write('<w:p><w:pPr><w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" '
        'w:left="1701" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:pPr></w:p>');

    b.write(ExamDecision._p('DANH SÁCH ĐĂNG KÝ THI ĐAI', bold: true, center: true, size: 26));
    b.write(ExamDecision._p(listSubtitle, italic: true, center: true, size: 26, after: 240));
    final total = listColumns.fold<double>(0, (s, c) => s + c.$2);
    final widths = [for (final c in listColumns) (c.$2 / total * listWidth).round()];
    b.write('<w:tbl><w:tblPr><w:tblW w:w="$listWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="single" w:sz="4" w:space="0" w:color="auto"/>');
    }
    b.write('</w:tblBorders><w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar>'
        '</w:tblPr><w:tblGrid>');
    for (final w in widths) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid><w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>');
    for (final (i, c) in listColumns.indexed) {
      b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
          '${ExamDecision._p(c.$1, bold: true, center: true, size: 24, after: 0)}</w:tc>');
    }
    b.write('</w:tr>');
    for (final (r, row) in sortedRows.indexed) {
      final values = cells(r, row);
      b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var i = 0; i < values.length; i++) {
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
            '${ExamDecision._p(values[i], center: i != 1 && i != 4, size: 24, before: 30, after: 30)}</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');
    b.write(ExamDecision._p('Tổng cộng: ${rows.length} võ sinh.', bold: true, size: 26, before: 160));

    b.write('<w:sectPr><w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/><w:pgMar w:top="1134" w:right="1134" '
        'w:bottom="1134" w:left="1134" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  // ---------------------------------------------------------------- pdf

  Future<Uint8List> toPdf(DecisionFonts fonts) async {
    final doc = pw.Document(
      title: 'Tờ trình tổ chức thi lên đai – ${composeVi(clubName)}',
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
    pw.Widget para(String text, {double indent = 1 * cm, bool firstLine = true}) => pw.Padding(
          padding: pw.EdgeInsets.only(bottom: 5, left: firstLine ? 0 : indent),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.RichText(
              textAlign: pw.TextAlign.justify,
              text: pw.TextSpan(style: style(), children: [
                if (firstLine) pw.WidgetSpan(child: pw.SizedBox(width: indent)),
                pw.TextSpan(text: composeVi(text)),
              ]),
            ),
          ),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(3 * cm, 2 * cm, 2 * cm, 2 * cm),
      build: (ctx) => [
        pw.Table(columnWidths: const {0: pw.FlexColumnWidth(42), 1: pw.FlexColumnWidth(58)}, children: [
          pw.TableRow(children: [
            // The club's name stays on one line of the left column (42 % of 16 cm), smaller if too long.
            pw.Column(children: [
              centered('LIÊN ĐOÀN KARATE', size: 13),
              centered('TỈNH LÂM ĐỒNG', size: 13),
              centered(clubHeading, bold: true, size: fitSize(clubHeading, 186, 13, bold: true)),
            ]),
            pw.Column(children: [
              centered(nationHeading, bold: true, size: fitSize(nationHeading, 260, 12.5, bold: true)),
              centered('Độc lập – Tự do – Hạnh phúc', bold: true, underline: true, size: 13),
            ]),
          ]),
          pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(number, size: 13)),
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(dateLine, italic: true, size: 13)),
          ]),
        ]),
        pw.SizedBox(height: 22),
        centered('TỜ TRÌNH', bold: true),
        centered(subject, bold: true),
        pw.SizedBox(height: 14),
        centered(recipient),
        pw.SizedBox(height: 14),
        para(kExamProgramGround),
        para(intro),
        for (final line in [timeLine, placeLine, countLine]) para(line, firstLine: false),
        centered('(Kèm theo danh sách đăng ký thi đai)', italic: true),
        pw.SizedBox(height: 5),
        para(closing),
        para('Trân trọng!'),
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
              centered('TM. CÂU LẠC BỘ', bold: true),
              centered('CHỦ NHIỆM', bold: true),
              if (signature != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 6),
                  child: pw.SizedBox(
                    width: _signatureMm.$1 * PdfPageFormat.mm,
                    height: _signatureMm.$2 * PdfPageFormat.mm,
                    child: pw.Image(pw.MemoryImage(signature!), fit: pw.BoxFit.contain),
                  ),
                )
              else ...[
                if (headName.trim().isEmpty) centered('(Ký, ghi rõ họ tên)', italic: true) else pw.SizedBox(height: 18),
                pw.SizedBox(height: 70),
              ],
              centered(headName.trim().isEmpty ? '…………………………' : headName.trim(), bold: true),
            ]),
          ),
        ]),
      ],
    ));

    final total = listColumns.fold<double>(0, (s, c) => s + c.$2);
    final list = sortedRows;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(2 * cm),
      build: (ctx) => [
        centered('DANH SÁCH ĐĂNG KÝ THI ĐAI', bold: true, size: 13),
        centered(listSubtitle, italic: true, size: 13),
        pw.SizedBox(height: 14),
        pw.Table(
          border: pw.TableBorder.all(width: 0.6),
          defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
          columnWidths: {for (final (i, c) in listColumns.indexed) i: pw.FlexColumnWidth(c.$2 / total)},
          children: [
            pw.TableRow(repeat: true, children: [
              for (final c in listColumns)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                  child: pw.Text(composeVi(c.$1), textAlign: pw.TextAlign.center, style: style(bold: true, size: 12).copyWith(lineSpacing: 0)),
                ),
            ]),
            for (final (r, row) in list.indexed)
              pw.TableRow(children: [
                for (final (i, v) in cells(r, row).indexed)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    child: pw.Text(composeVi(v),
                        textAlign: i == 1 || i == 4 ? pw.TextAlign.left : pw.TextAlign.center,
                        style: style(size: 12).copyWith(lineSpacing: 0)),
                  ),
              ]),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Text('Tổng cộng: ${rows.length} võ sinh.', style: style(bold: true, size: 13)),
      ],
    ));
    return doc.save();
  }
}

const _requestContentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
    '</Types>';

const _requestDocumentRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs">'
    '<Relationship Id="rIdS" Type="$_odRel/styles" Target="styles.xml"/>'
    '</Relationships>';

const _signedContentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Default Extension="png" ContentType="image/png"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
    '</Types>';

const _signedDocumentRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs">'
    '<Relationship Id="rIdS" Type="$_odRel/styles" Target="styles.xml"/>'
    '<Relationship Id="rIdSig" Type="$_odRel/image" Target="media/signature.png"/>'
    '</Relationships>';

const _sigWpNs = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
const _sigANs = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const _sigPicNs = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
