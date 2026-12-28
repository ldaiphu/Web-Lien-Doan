part of 'exam_decision.dart';

/// The federation's decision forming the judging board of a belt exam ("Quyết định thành lập Ban
/// giám khảo kỳ thi lên đai"), laid out like its own paper (sent by the user on 2026-12-21):
/// one page of A4 portrait, Word (.docx) and PDF. The judges are those the kế toán entered; the
/// day of signing stays blank, and no stamp or signature is ever drawn.
class ExamBoardDecision {
  final DateTime examDate;

  /// "HH:MM", 24 hours; empty = left as dots.
  final String examTime;

  /// "Xã Cư Jút", from [kLamDongCommunes]; empty = the place stands in.
  final String commune;

  /// "Nhà văn hóa xã Cư Jút – Lâm Đồng"; empty = left as dots.
  final String location;

  /// The organizing club first, then the clubs it invited; empty for a federation exam.
  final List<String> clubs;

  /// The club's request ("Tờ trình số n/TTr-CLB ngày …"); null = left as dots.
  final int? requestSerial;
  final DateTime? requestDate;

  final List<ExamJudge> judges;

  /// The decision's number as the office wrote it ("105" or "105/QĐ-LĐKRT"); empty = left blank.
  final String number;

  final String signerTitle;
  final String signerName;

  /// The day the decision is issued, printed in full; null = the day left blank for the signer.
  final DateTime? decisionDate;
  final DateTime createdAt;
  final FormWording wording;

  ExamBoardDecision({
    required this.examDate,
    this.examTime = '',
    this.commune = '',
    this.location = '',
    this.clubs = const [],
    this.requestSerial,
    this.requestDate,
    required this.judges,
    this.number = '',
    this.signerTitle = 'Chủ tịch',
    this.signerName = '',
    this.decisionDate,
    this.wording = const FormWording(),
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// The same decision with the day it is issued and the date of the club's request, as the kế toán set them.
  ExamBoardDecision withDates({DateTime? decisionDate, DateTime? requestDate}) => ExamBoardDecision(
        examDate: examDate,
        examTime: examTime,
        commune: commune,
        location: location,
        clubs: clubs,
        requestSerial: requestSerial,
        requestDate: requestDate,
        judges: judges,
        number: number,
        signerTitle: signerTitle,
        signerName: signerName,
        decisionDate: decisionDate,
        wording: wording,
        createdAt: createdAt,
      );

  static const _dots = '……………';
  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
  static const _weekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'];

  String get numberLine {
    final n = number.trim();
    if (n.isEmpty) return ExamDecision.number;
    return n.contains('/') ? 'Số: $n' : 'Số: $n/QĐ-LĐKRT';
  }

  /// "Lâm Đồng, ngày 16 tháng 11 năm 2026"; without [decisionDate] the day stays blank for the signer.
  String get dateLine {
    final d = decisionDate;
    return d == null
        ? 'Lâm Đồng, ngày${ExamDecision._gap(7)}tháng ${createdAt.month} năm ${createdAt.year}'
        : 'Lâm Đồng, ngày ${_two(d.day)} tháng ${_two(d.month)} năm ${d.year}';
  }

  /// "xã Cư Jút": the commune in running text, else the place, else dots.
  String get placePhrase {
    final c = commune.trim();
    if (c.isNotEmpty) return '${c[0].toLowerCase()}${c.substring(1)}';
    final l = location.trim();
    return l.isNotEmpty ? l : '$_dots$_dots';
  }

  String get subject => wording.fill(FormPassage.examBoardSubject, {'nơi thi': placePhrase});
  String get authority => '${ExamDecision.officeOf(signerTitle)} Liên đoàn Karate tỉnh Lâm Đồng'.toUpperCase();
  String get signerHeading => ExamDecision.officeOf(signerTitle).toUpperCase();

  /// "các Ông", "các Bà" or "các Ông, Bà", as the judges are.
  String get people {
    final kinds = {for (final j in judges) j.salutation};
    if (kinds.length == 1) return 'các ${kinds.single}';
    return kinds.isEmpty ? 'các Ông' : 'các Ông, Bà';
  }

  List<String> get shortClubs => [for (final c in clubs) ExamDecision.shortClubName(c)];

  List<String> get grounds => [
        wording.fill(FormPassage.rulesGround),
        if (clubs.isNotEmpty)
          wording.fill(FormPassage.examBoardGround, {
            'số tờ trình': '${requestSerial ?? _dots}',
            'ngày tờ trình': requestDate == null ? _dots : _date(requestDate!),
            'câu lạc bộ': shortClubs.first,
          }),
        wording.fill(FormPassage.proposer),
      ];

  String get article1 => wording.fill(FormPassage.examBoardArticle1, {'nơi thi': placePhrase, 'các Ông, Bà': people});

  /// The three cells of one judge's line.
  static List<String> judgeCells(int i, ExamJudge j) => [
        '${i + 1}. ${j.salutation}: ${j.name.trim()}',
        j.position.trim().isEmpty ? '' : 'Chức vụ: ${j.position.trim()}',
        j.role.trim(),
      ];

  /// Width of the text block on the A4 page (3 cm left, 2 cm right), and the indent of the judges' lines.
  static const _contentPt = 453.5;
  static const _indentPt = 21.25;

  // Advance widths of Times New Roman (and Tinos) lower case, in thousandths of an em.
  static const _lower = 'a444b500c444d500e444f333g500h500i278j278k500l278m778n500o500p500q500r333s389t278u500v500w722x500y500z444';
  static final _lowerWidths = {for (final m in RegExp(r'([a-z])(\d+)').allMatches(_lower)) m[1]!: int.parse(m[2]!) / 1000};
  static const _accented = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  static const _unaccented = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

  /// Width of [text] in Times regular, in ems: lower case (accents on their base letter) from its own
  /// widths, capitals and signs as [ExamRequest.timesWidth] reads them.
  static double textWidth(String text) {
    var w = 0.0;
    for (final ch in composeVi(text).split('')) {
      final i = _accented.indexOf(ch);
      final base = i >= 0 ? _unaccented[i] : ch;
      w += _lowerWidths[base] ?? ExamRequest.timesWidth(ch);
    }
    return w;
  }

  /// Widest line of each column (name, position, role) in ems.
  List<double> get _widest => [
        for (var c = 0; c < 3; c++)
          [for (final (i, j) in judges.indexed) textWidth(judgeCells(i, j)[c])].fold(0.0, (a, b) => a > b ? a : b),
      ];

  /// Point size of the judges' lines: 14 like the text, smaller in half points (down to 12) while a
  /// name, its position and its role do not fit on one line together.
  double get judgeSize {
    final w = _widest;
    for (var s = 14.0; s > 12; s -= 0.5) {
      if (_indentPt + (w[0] + w[1] + w[2]) * s + 16 <= _contentPt) return s;
    }
    return 12;
  }

  /// Widths in points of the name, position and role columns of the judges at [judgeSize]: each name
  /// and each role stays on one line, the position takes what is left.
  List<double> get judgeColumns {
    final w = _widest, s = judgeSize;
    final role = w[2] * s + 4;
    final name = _indentPt + w[0] * s + 8;
    return [name, _contentPt - name - role, role];
  }

  String get timeLine {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(examTime.trim());
    final time = m == null ? '……h……' : '${_two(int.parse(m[1]!))}h${m[2]}';
    return '1. Thời gian: $time ngày ${_date(examDate)} (${_weekdays[examDate.weekday - 1]})';
  }

  String get placeLine => '2. Địa điểm: ${location.trim().isEmpty ? '$_dots$_dots$_dots' : location.trim()}';

  String get article3 => wording.fill(FormPassage.examBoardArticle3);
  String get article4 => wording.fill(FormPassage.effect);

  String get execution {
    final names = shortClubs;
    final clubsPart = switch (names.length) {
      0 => '',
      1 => ' và Câu lạc bộ Karate ${names.single}',
      _ => ' và các Câu lạc bộ Karate: ${names.sublist(0, names.length - 1).join(', ')} và ${names.last}',
    };
    return wording.fill(FormPassage.examBoardExecution, {'các Ông, Bà': people, 'và các câu lạc bộ': clubsPart});
  }

  List<String> get recipients => wording.linesOf(FormPassage.examBoardRecipients, each: {'từng câu lạc bộ': shortClubs});

  // ---------------------------------------------------------------- docx

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': _requestContentTypes,
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
        'word/styles.xml': _styles,
        'word/_rels/document.xml.rels': _requestDocumentRels,
      }, createdAt);

  String _document() {
    const pageWidth = 11906 - 1701 - 1134;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel"><w:body>');
    const left = 3600, right = pageWidth - left;
    b.write(ExamDecision._grid([left, right], [
      [
        ExamDecision._p('UBND TỈNH LÂM ĐỒNG', center: true, size: 26) +
            ExamDecision._p('LIÊN ĐOÀN KARATE', bold: true, center: true, size: 26) +
            ExamDecision._rule(1300, left),
        ExamDecision._p('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', bold: true, center: true, size: 25) +
            ExamDecision._p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true),
      ],
      [
        ExamDecision._p(numberLine, center: true, size: 26, before: 120),
        ExamDecision._p(dateLine, italic: true, center: true, size: 26, before: 120),
      ],
    ]));
    b.write(ExamDecision._p('QUYẾT ĐỊNH', bold: true, center: true, before: 360));
    b.write(ExamDecision._p(subject, bold: true, center: true));
    b.write(ExamDecision._rule(2200, pageWidth));
    b.write(ExamDecision._p(authority, bold: true, center: true, before: 240, after: 240));
    for (final g in grounds) {
      b.write(ExamDecision._para(g, italic: true));
    }
    b.write(ExamDecision._p('QUYẾT ĐỊNH:', bold: true, center: true, before: 120, after: 120));
    b.write(ExamDecision._para(article1, lead: 'Điều 1.'));
    // name, position and role in three columns, the numbers indented like a list
    final cols = judgeColumns;
    final widths = [(cols[0] * 20).round(), (cols[1] * 20).round()];
    widths.add(pageWidth - widths[0] - widths[1]);
    final size = (judgeSize * 2).round();
    b.write(ExamDecision._grid(widths, [
      for (final (i, j) in judges.indexed)
        [
          for (final (c, text) in judgeCells(i, j).indexed)
            '<w:p><w:pPr><w:spacing w:before="0" w:after="80"/>${c == 0 ? '<w:ind w:left="425"/>' : ''}'
                '${ExamDecision._rPr(size: size)}</w:pPr>${text.isEmpty ? '' : ExamDecision._run(text, size: size)}</w:p>',
        ],
    ]));
    b.write(ExamDecision._para('Thời gian, địa điểm:', lead: 'Điều 2.'));
    for (final line in [timeLine, placeLine]) {
      b.write('<w:p><w:pPr><w:spacing w:before="0" w:after="80"/><w:ind w:left="425"/>${ExamDecision._rPr()}</w:pPr>'
          '${ExamDecision._run(line)}</w:p>');
    }
    b.write(ExamDecision._para(article3, lead: 'Điều 3.'));
    b.write(ExamDecision._para(article4, lead: 'Điều 4.'));
    b.write(ExamDecision._para(execution));
    b.write(ExamDecision._grid([4300, pageWidth - 4300], [
      [
        ExamDecision._p('Nơi nhận:', bold: true, italic: true, size: 24, before: 240) +
            [for (final r in recipients) ExamDecision._p(r, size: 22)].join(),
        ExamDecision._p('TM. BAN CHẤP HÀNH', bold: true, center: true, before: 240) +
            ExamDecision._p(signerHeading, bold: true, center: true) +
            ExamDecision._p('', after: 0) * 4 +
            ExamDecision._p(signerName.trim(), bold: true, center: true),
      ],
    ]));
    b.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" '
        'w:left="1701" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  // ---------------------------------------------------------------- pdf

  Future<Uint8List> toPdf(DecisionFonts fonts) async {
    final doc = pw.Document(
      title: 'Quyết định thành lập Ban giám khảo kỳ thi lên đai',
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
    pw.Widget line(String text) => pw.Padding(
          padding: const pw.EdgeInsets.only(left: 0.75 * cm, bottom: 4),
          child: pw.Text(composeVi(text), style: style()),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(3 * cm, 2 * cm, 2 * cm, 2 * cm),
      build: (ctx) => [
        pw.Table(columnWidths: const {0: pw.FlexColumnWidth(40), 1: pw.FlexColumnWidth(60)}, children: [
          pw.TableRow(children: [
            pw.Column(children: [
              centered('UBND TỈNH LÂM ĐỒNG', size: 13),
              centered('LIÊN ĐOÀN KARATE', bold: true, size: 13),
              pw.SizedBox(height: 2),
              rule(2.3 * cm),
            ]),
            pw.Column(children: [
              centered('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', bold: true, size: 12.5),
              centered('Độc lập – Tự do – Hạnh phúc', bold: true, underline: true, size: 13),
            ]),
          ]),
          pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(numberLine, size: 13)),
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(dateLine, italic: true, size: 13)),
          ]),
        ]),
        pw.SizedBox(height: 20),
        centered('QUYẾT ĐỊNH', bold: true),
        centered(subject, bold: true),
        pw.SizedBox(height: 2),
        rule(3.9 * cm),
        pw.SizedBox(height: 14),
        centered(authority, bold: true),
        pw.SizedBox(height: 12),
        for (final g in grounds) para(g, italic: true),
        pw.SizedBox(height: 4),
        centered('QUYẾT ĐỊNH:', bold: true),
        pw.SizedBox(height: 8),
        para(article1, lead: 'Điều 1.'),
        for (final (i, j) in judges.indexed)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              for (final (c, text) in judgeCells(i, j).indexed)
                pw.SizedBox(
                  width: judgeColumns[c],
                  child: pw.Padding(
                    padding: pw.EdgeInsets.only(left: c == 0 ? _indentPt : 0, right: c == 2 ? 0 : 4),
                    child: pw.Text(composeVi(text), style: style(size: judgeSize)),
                  ),
                ),
            ]),
          ),
        pw.SizedBox(height: 4),
        para('Thời gian, địa điểm:', lead: 'Điều 2.'),
        line(timeLine),
        line(placeLine),
        para(article3, lead: 'Điều 3.'),
        para(article4, lead: 'Điều 4.'),
        para(execution),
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
              centered('TM. BAN CHẤP HÀNH', bold: true),
              centered(signerHeading, bold: true),
              pw.SizedBox(height: 80),
              centered(signerName.trim(), bold: true),
            ]),
          ),
        ]),
      ],
    ));
    return doc.save();
  }
}
