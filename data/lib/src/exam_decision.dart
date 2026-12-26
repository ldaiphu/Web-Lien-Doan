/// The federation's decision recognising the results of a belt exam, laid out like its own paper
/// (the form the user sent on 2026-12-13): the decision on A4 portrait, then an appendix on A4
/// landscape listing every candidate. Word (.docx) and PDF.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'belts.dart';
import 'export.dart';
import 'federation_models.dart';
import 'signature_image.dart';
import 'tournament_report.dart';
import 'vi_text.dart';

part 'exam_board.dart';
part 'entry_list.dart';
part 'exam_request.dart';
part 'tournament_decision.dart';

/// Ground every recognition decision quotes first: the federation's own rules.
const String kFederationRulesGround = 'Căn cứ Quyết định số 03/QĐ-LĐKRT ngày 16/01/2026 của Liên đoàn Karate tỉnh Lâm Đồng '
    'về việc Ban hành Quy chế tổ chức và hoạt động;';

/// One candidate in the appendix.
class ExamDecisionRow {
  final String name;

  /// Birth year: the site keeps no full date.
  final int birthYear;
  final String club;

  /// The exam level as stored ([kExamTargetBelts]); printed by [ExamDecision.levelName].
  final String level;
  final bool passed;

  /// "Thủ khoa", "Á khoa" or empty.
  final String honor;

  const ExamDecisionRow({
    required this.name,
    required this.birthYear,
    required this.club,
    required this.level,
    required this.passed,
    this.honor = '',
  });

  /// A pass of a belt (not of a check level) gives the belt certificate ("GCN").
  bool get certified => passed && !isExamCheckLevel(level);
}

/// TrueType faces for the PDF: a Times-like serif in its four styles (Vietnamese included).
class DecisionFonts {
  final ByteData regular;
  final ByteData bold;
  final ByteData italic;
  final ByteData boldItalic;

  const DecisionFonts({required this.regular, required this.bold, required this.italic, required this.boldItalic});
}

class ExamDecision {
  final DateTime examDate;

  /// Where the exam took place, e.g. "phường Đông Gia Nghĩa, tỉnh Lâm Đồng"; empty = not said.
  final String place;

  /// Every candidate with a result, in the order the appendix prints them.
  final List<ExamDecisionRow> rows;

  /// Clubs named in the article on execution, in that order.
  final List<String> clubs;

  /// "Chủ tịch" unless the federation set another title; the name may be empty (left blank).
  final String signerTitle;
  final String signerName;
  final DateTime createdAt;

  ExamDecision({
    required this.examDate,
    required this.place,
    required this.rows,
    required this.clubs,
    this.signerTitle = 'Chủ tịch',
    this.signerName = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Candidates are ordered by level (highest first), then [clubOrder], then [entryOrder].
  static List<ExamDecisionRow> sortRows(List<ExamDecisionRow> rows, {int Function(ExamDecisionRow)? clubOrder}) {
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final level = examLevelIndex(b.$2.level).compareTo(examLevelIndex(a.$2.level));
        if (level != 0) return level;
        final club = clubOrder == null ? 0 : clubOrder(a.$2).compareTo(clubOrder(b.$2));
        return club != 0 ? club : a.$1.compareTo(b.$1);
      });
    return [for (final (_, r) in indexed) r];
  }

  /// The club's name in "các Câu lạc bộ Karate: …", without a leading "CLB", "Câu lạc bộ" or "Karate".
  static String shortClubName(String name) {
    final short = name.trim().replaceFirst(RegExp(r'^((clb|câu lạc bộ|karate)\s+)+', caseSensitive: false), '').trim();
    // a name made only of those words keeps them all
    return short.isEmpty || RegExp(r'^(clb|câu lạc bộ|karate)$', caseSensitive: false).hasMatch(short) ? name.trim() : short;
  }

  /// A level as the federation prints it: black belt is "Đai đen".
  static String levelName(String level) => examLevelName(level);

  static String _lowerFirst(String s) => s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  /// "kỳ thi lên đai ngày 20/9/2026 tại phường …".
  String get examPhrase => 'kỳ thi lên đai ngày ${_date(examDate)}${place.trim().isEmpty ? '' : ' tại ${place.trim()}'}';

  int get certifiedCount => rows.where((r) => r.certified).length;

  /// Honoured candidates for the article on certificates of merit, highest level first.
  /// Within a level Thủ khoa comes before Á khoa, then the appendix order.
  List<ExamDecisionRow> get honors {
    int rank(ExamDecisionRow r) => r.honor == 'Thủ khoa' ? 0 : 1;
    final list = [for (final (i, r) in rows.indexed) if (r.honor.isNotEmpty) (i, r)]
      ..sort((a, b) {
        final level = examLevelIndex(b.$2.level).compareTo(examLevelIndex(a.$2.level));
        if (level != 0) return level;
        final honor = rank(a.$2).compareTo(rank(b.$2));
        return honor != 0 ? honor : a.$1.compareTo(b.$1);
      });
    return [for (final (_, r) in list) r];
  }

  /// The signer's office without the federation's name ("Chủ tịch Liên đoàn" → "Chủ tịch"), as the
  /// contact page's "Chức vụ" may hold either.
  String get _office => officeOf(signerTitle);

  static String officeOf(String title) {
    final office = title.trim().replaceFirst(RegExp(r'\s*liên đoàn.*$', caseSensitive: false), '').trim();
    return office.isEmpty ? 'Chủ tịch' : office;
  }

  /// "CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG", the line above the grounds.
  String get authority => '$_office Liên đoàn Karate tỉnh Lâm Đồng'.toUpperCase();

  /// "CHỦ TỊCH", above the signature.
  String get signerHeading => _office.toUpperCase();

  /// The day stays blank for the signer; month and year are those of the draft. The gaps are
  /// non-breaking spaces, which neither Word nor the PDF collapse.
  String get dateLine => 'Lâm Đồng, ngày${_gap(7)}tháng ${createdAt.month} năm ${createdAt.year}';

  /// The number stays blank for the office.
  static final number = 'Số:${_gap(8)}/QĐ-LĐKRT';

  static String _gap(int n) => ' ' * n;

  List<String> get grounds => [
        kFederationRulesGround,
        'Căn cứ Biên bản chấm thi lên đai ngày ${_date(examDate)}${place.trim().isEmpty ? '' : ' tại ${place.trim()}'}.',
        'Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,',
      ];

  String get article1 {
    final certified = certifiedCount;
    return 'Công nhận kết quả $examPhrase cho ${rows.length} võ sinh'
        '${certified == 0 ? '' : ' và cấp giấy chứng nhận lên đai cho $certified võ sinh'}.';
  }

  String get honorsIntro {
    final runnerUp = rows.any((r) => r.honor == 'Á khoa');
    return 'Tặng giấy khen cho các võ sinh đạt thủ khoa${runnerUp ? ', á khoa' : ''} các cấp đai trong kỳ thi như sau:';
  }

  /// "Thủ khoa đai nâu cấp 1" for one honoured candidate.
  static String honorText(ExamDecisionRow r) => '${r.honor} ${_lowerFirst(levelName(r.level))}';

  /// Number of the last article (effect and execution): 3 with honours, else 2.
  int get lastArticle => honors.isEmpty ? 2 : 3;

  String get execution {
    final names = clubs.map(shortClubName).toList();
    final list = names.length <= 1 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} và ${names.last}';
    return 'Ban chấp hành Liên đoàn${list.isEmpty ? '' : ' và các Câu lạc bộ Karate: $list'} chịu trách nhiệm thi hành Quyết định này.';
  }

  List<String> get recipients => ['- Như Điều $lastArticle;', '- Lưu: LĐ.'];

  String get appendixTitle => 'KẾT QUẢ ${examPhrase.toUpperCase()}';

  static const appendixColumns = [
    ('STT', 1.15),
    ('Họ và tên', 5.25),
    ('Ngày, tháng, năm sinh', 2.4),
    ('Nơi sinh', 2.4),
    ('Câu lạc bộ', 4.7),
    ('Cấp đai thi', 4.3),
    ('Kết quả', 2.1),
    ('Cấp GCN', 1.7),
    ('Tặng Giấy khen', 2.0),
  ];

  /// Cells of one appendix row; the birthplace stays empty (the site keeps none).
  List<String> cells(int i, ExamDecisionRow r) => [
        '${i + 1}',
        r.name,
        '${r.birthYear}',
        '',
        r.club,
        levelName(r.level),
        r.passed ? 'Đạt' : 'Không đạt',
        r.certified ? 'GCN' : '',
        r.honor,
      ];

  // ---------------------------------------------------------------- docx

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': _contentTypes,
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
        'word/styles.xml': _styles,
        'word/header1.xml': _pageNumberHeader,
        'word/header2.xml': _emptyHeader,
        'word/_rels/document.xml.rels': _documentRels,
      }, createdAt);

  String _document() {
    // A4 portrait: 3 cm left, 2 cm right, as for official papers; the appendix landscape, 2 cm all round.
    const pageWidth = 11906 - 1701 - 1134;
    const appendixWidth = 16838 - 1134 - 1134;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel"><w:body>');

    // Header: issuer and number on the left, national motto and date on the right, each pair on one row.
    const left = 3600, right = pageWidth - left;
    b.write(_grid([left, right], [
      [
        _p('UBND TỈNH LÂM ĐỒNG', center: true, size: 26) +
            _p('LIÊN ĐOÀN KARATE', bold: true, center: true, size: 26) +
            _rule(1300, left),
        _p('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', bold: true, center: true, size: 25) +
            _p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true),
      ],
      [
        _p(number, center: true, size: 26, before: 120),
        _p(dateLine, italic: true, center: true, size: 26, before: 120),
      ],
    ]));

    b.write(_p('QUYẾT ĐỊNH', bold: true, center: true, before: 360));
    b.write(_p('Về việc công nhận kết quả $examPhrase', bold: true, center: true));
    b.write(_rule(2200, pageWidth));
    b.write(_p(authority, bold: true, center: true, before: 240, after: 240));
    for (final g in grounds) {
      b.write(_para(g, italic: true));
    }
    b.write(_p('QUYẾT ĐỊNH:', bold: true, center: true, before: 120, after: 120));
    b.write(_para(article1, lead: 'Điều 1.'));
    b.write(_p('(Chi tiết tại phụ lục kèm theo).', italic: true, center: true, after: 80));
    final honors = this.honors;
    if (honors.isNotEmpty) {
      b.write(_para(honorsIntro, lead: 'Điều 2.'));
      for (final (i, h) in honors.indexed) {
        final end = i == honors.length - 1 ? '.' : ';';
        b.write('<w:p><w:pPr><w:tabs><w:tab w:val="left" w:pos="5670"/></w:tabs><w:spacing w:before="0" w:after="60"/>'
            '<w:ind w:left="709"/></w:pPr>${_run('${i + 1}. Võ sinh: ${h.name}')}<w:r><w:tab/></w:r>'
            '${_run('${honorText(h)}$end')}</w:p>');
      }
    }
    b.write(_para('Quyết định này có hiệu lực kể từ ngày ký.', lead: 'Điều $lastArticle.'));
    b.write(_para(execution));

    // Recipients on the left, the signer on the right.
    b.write(_grid([4300, pageWidth - 4300], [
      [
        _p('Nơi nhận:', bold: true, italic: true, size: 24, before: 240) + [for (final r in recipients) _p(r, size: 22)].join(),
        _p(signerHeading, bold: true, center: true, before: 240) +
            _p('', after: 0) * 4 +
            _p(signerName.trim(), bold: true, center: true),
      ],
    ]));

    // End of the portrait section: no number on its first page, numbers at the top centre after.
    b.write('<w:p><w:pPr><w:sectPr><w:headerReference w:type="default" r:id="rIdH1"/>'
        '<w:headerReference w:type="first" r:id="rIdH2"/>'
        '<w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1701" '
        'w:header="567" w:footer="567" w:gutter="0"/><w:titlePg/></w:sectPr></w:pPr></w:p>');

    // Appendix.
    b.write(_p('PHỤ LỤC', bold: true, center: true, size: 26));
    b.write(_p(appendixTitle, bold: true, center: true, size: 26, after: 240));
    final total = appendixColumns.fold<double>(0, (s, c) => s + c.$2);
    final widths = [for (final c in appendixColumns) (c.$2 / total * appendixWidth).round()];
    b.write('<w:tbl><w:tblPr><w:tblW w:w="$appendixWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="single" w:sz="4" w:space="0" w:color="auto"/>');
    }
    b.write('</w:tblBorders><w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar>'
        '</w:tblPr><w:tblGrid>');
    for (final w in widths) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    // The column headings repeat at the top of every page of the appendix.
    b.write('</w:tblGrid><w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>');
    for (final (i, c) in appendixColumns.indexed) {
      b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
          '${_p(c.$1, bold: true, center: true, size: 24, after: 0)}</w:tc>');
    }
    b.write('</w:tr>');
    for (final (r, row) in rows.indexed) {
      final values = cells(r, row);
      b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var i = 0; i < values.length; i++) {
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
            '${_p(values[i], center: i != 1, size: 24, before: 30, after: 30)}</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');

    b.write('<w:sectPr><w:headerReference w:type="default" r:id="rIdH1"/>'
        '<w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" '
        'w:left="1134" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Borderless layout table: one width per column, each row a list of cell contents.
  static String _grid(List<int> widths, List<List<String>> rows) {
    final total = widths.fold<int>(0, (s, w) => s + w);
    final b = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="$total" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="nil"/>');
    }
    b.write('</w:tblBorders><w:tblCellMar><w:left w:w="0" w:type="dxa"/><w:right w:w="0" w:type="dxa"/></w:tblCellMar>'
        '</w:tblPr><w:tblGrid>');
    for (final w in widths) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid>');
    for (final row in rows) {
      b.write('<w:tr>');
      for (final (i, c) in row.indexed) {
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/></w:tcPr>${c.isEmpty ? _p('') : c}</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');
    return b.toString();
  }

  /// A short centred line [length] twips long, in a block [width] twips wide (under a heading).
  static String _rule(int length, int width) {
    final side = ((width - length) / 2).round();
    return '<w:p><w:pPr><w:pBdr><w:top w:val="single" w:sz="6" w:space="1" w:color="auto"/></w:pBdr>'
        '<w:spacing w:before="20" w:after="0" w:line="60" w:lineRule="exact"/><w:ind w:left="$side" w:right="$side"/>'
        '<w:rPr><w:sz w:val="4"/></w:rPr></w:pPr></w:p>';
  }

  static String _rPr({bool bold = false, bool italic = false, bool underline = false, int size = 28}) => '<w:rPr>'
      '${bold ? '<w:b/>' : ''}${italic ? '<w:i/>' : ''}${underline ? '<w:u w:val="single"/>' : ''}'
      '<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr>';

  static String _run(String text, {bool bold = false, bool italic = false, bool underline = false, int size = 28}) =>
      '<w:r>${_rPr(bold: bold, italic: italic, underline: underline, size: size)}'
      '<w:t xml:space="preserve">${_x(text)}</w:t></w:r>';

  /// One paragraph; [size] in half-points (28 = 14 pt), spacing in twentieths of a point.
  static String _p(String text,
          {bool bold = false,
          bool italic = false,
          bool center = false,
          bool underline = false,
          int size = 28,
          int before = 0,
          int after = 40}) =>
      '<w:p><w:pPr><w:spacing w:before="$before" w:after="$after"/>${center ? '<w:jc w:val="center"/>' : ''}'
      '${_rPr(bold: bold, italic: italic, size: size)}</w:pPr>'
      '${text.isEmpty ? '' : _run(text, bold: bold, italic: italic, underline: underline, size: size)}</w:p>';

  /// Running text: justified, the first line indented 1 cm, [lead] ("Điều 1.") in bold.
  static String _para(String text, {String? lead, bool italic = false}) =>
      '<w:p><w:pPr><w:spacing w:before="0" w:after="100"/><w:ind w:firstLine="567"/><w:jc w:val="both"/>'
      '${_rPr(italic: italic)}</w:pPr>${lead == null ? '' : _run('$lead ', bold: true)}${_run(text, italic: italic)}</w:p>';

  // ---------------------------------------------------------------- pdf

  Future<Uint8List> toPdf(DecisionFonts fonts) async {
    final doc = pw.Document(
      title: 'Quyết định công nhận kết quả $examPhrase',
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
    pw.Widget pageNumber(pw.Context ctx, {bool skipFirst = false}) => skipFirst && ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: centered('${ctx.pageNumber}', size: 13));

    final honors = this.honors;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(3 * cm, 2 * cm, 2 * cm, 2 * cm),
      header: (ctx) => pageNumber(ctx, skipFirst: true),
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
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(number, size: 13)),
            pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: centered(dateLine, italic: true, size: 13)),
          ]),
        ]),
        pw.SizedBox(height: 20),
        centered('QUYẾT ĐỊNH', bold: true),
        centered('Về việc công nhận kết quả $examPhrase', bold: true),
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
        centered('(Chi tiết tại phụ lục kèm theo).', italic: true),
        pw.SizedBox(height: 4),
        if (honors.isNotEmpty) ...[
          para(honorsIntro, lead: 'Điều 2.'),
          for (final (i, h) in honors.indexed)
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 1.25 * cm, bottom: 3),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.SizedBox(width: 8.75 * cm, child: pw.Text(composeVi('${i + 1}. Võ sinh: ${h.name}'), style: style())),
                pw.Expanded(child: pw.Text(composeVi('${honorText(h)}${i == honors.length - 1 ? '.' : ';'}'), style: style())),
              ]),
            ),
        ],
        para('Quyết định này có hiệu lực kể từ ngày ký.', lead: 'Điều $lastArticle.'),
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
              centered(signerHeading, bold: true),
              pw.SizedBox(height: 80),
              centered(signerName.trim(), bold: true),
            ]),
          ),
        ]),
      ],
    ));

    final total = appendixColumns.fold<double>(0, (s, c) => s + c.$2);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(2 * cm),
      header: (ctx) => pageNumber(ctx),
      build: (ctx) => [
        centered('PHỤ LỤC', bold: true, size: 13),
        centered(appendixTitle, bold: true, size: 13),
        pw.SizedBox(height: 16),
        pw.Table(
          border: pw.TableBorder.all(width: 0.6),
          defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
          columnWidths: {for (final (i, c) in appendixColumns.indexed) i: pw.FlexColumnWidth(c.$2 / total)},
          children: [
            pw.TableRow(repeat: true, children: [
              for (final c in appendixColumns)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                  child: pw.Text(composeVi(c.$1), textAlign: pw.TextAlign.center, style: style(bold: true, size: 12).copyWith(lineSpacing: 0)),
                ),
            ]),
            for (final (r, row) in rows.indexed)
              pw.TableRow(children: [
                for (final (i, v) in cells(r, row).indexed)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    child: pw.Text(composeVi(v), textAlign: i == 1 ? pw.TextAlign.left : pw.TextAlign.center, style: style(size: 12).copyWith(lineSpacing: 0)),
                  ),
              ]),
          ],
        ),
      ],
    ));
    return doc.save();
  }
}

// ------------------------------------------------------------------ docx parts

const _wNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _relNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _odRel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

const _contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
    '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
    '<Override PartName="/word/header2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
    '</Types>';

const _rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs"><Relationship Id="rId1" Type="$_odRel/officeDocument" Target="word/document.xml"/></Relationships>';

const _documentRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs">'
    '<Relationship Id="rIdS" Type="$_odRel/styles" Target="styles.xml"/>'
    '<Relationship Id="rIdH1" Type="$_odRel/header" Target="header1.xml"/>'
    '<Relationship Id="rIdH2" Type="$_odRel/header" Target="header2.xml"/>'
    '</Relationships>';

/// Times New Roman 14 pt throughout, Vietnamese.
const _styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:styles xmlns:w="$_wNs"><w:docDefaults><w:rPrDefault><w:rPr>'
    '<w:rFonts w:ascii="Times New Roman" w:eastAsia="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/>'
    '<w:sz w:val="28"/><w:szCs w:val="28"/><w:lang w:val="vi-VN"/></w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>';

/// The page number at the top centre.
const _pageNumberHeader = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:hdr xmlns:w="$_wNs"><w:p><w:pPr><w:jc w:val="center"/></w:pPr>'
    '<w:r><w:rPr><w:sz w:val="26"/></w:rPr><w:fldChar w:fldCharType="begin"/></w:r>'
    '<w:r><w:rPr><w:sz w:val="26"/></w:rPr><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>'
    '<w:r><w:rPr><w:sz w:val="26"/></w:rPr><w:fldChar w:fldCharType="separate"/></w:r>'
    '<w:r><w:rPr><w:sz w:val="26"/></w:rPr><w:t>2</w:t></w:r>'
    '<w:r><w:rPr><w:sz w:val="26"/></w:rPr><w:fldChar w:fldCharType="end"/></w:r></w:p></w:hdr>';

/// No page number on the first page.
const _emptyHeader = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:hdr xmlns:w="$_wNs"><w:p/></w:hdr>';

final _invalidXml = RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]');

String _x(String s) =>
    composeVi(s).replaceAll(_invalidXml, '').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
