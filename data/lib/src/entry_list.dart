part of 'exam_decision.dart';

/// One person on a unit's entry list.
typedef EntryPerson = ({String name, int year, String gender});

/// One line of a unit's entry list: an individual entry (one person) or a team (its members).
class EntryListRow {
  /// The category as the tournament names it; a team of a category with several teams adds its number.
  final String category;

  /// Name, birth year and gender ("Nam" / "Nữ", or empty) of each person, in order.
  final List<EntryPerson> people;

  const EntryListRow(this.category, this.people);
}

/// The rows of one age group, under its heading ("Nhóm 2: từ 11 đến 15 tuổi"); an empty heading prints none.
class EntryListGroup {
  final String heading;
  final List<EntryListRow> rows;

  const EntryListGroup(this.heading, this.rows);
}

/// One list of the unit's entries (the men's, the women's), with its own table and numbering.
class EntryListSection {
  /// "DANH SÁCH NAM"; empty prints none.
  final String title;
  final List<EntryListGroup> groups;

  const EntryListSection(this.title, this.groups);

  int get entries => groups.fold(0, (s, g) => s + g.rows.length);
}

/// A unit's list of entries for a tournament ("Danh sách đăng ký thi đấu"), laid out like the form the
/// organisers use (sent by the user on 2026-12-23): the tournament, the unit, its team leader and phone,
/// then the men's and the women's lists apart, each by age group, a team on one numbered line over its
/// members, and the total by gender. Signed at the bottom
/// by the Trưởng CLB, with the picture of their signature when they send it from their own account.
class TournamentEntryList {
  final String tournamentName;
  final String unitName;

  /// Trưởng đoàn and their phone; empty = left as dots.
  final String leaderName;
  final String leaderPhone;
  final List<EntryListSection> sections;

  /// "TRƯỞNG CÂU LẠC BỘ", or "ĐẠI DIỆN ĐƠN VỊ" for a unit outside the federation.
  final String signerTitle;

  /// Printed under the signature; empty = left as dots.
  final String signerName;

  /// The head's signature (a transparent PNG from [signatureFromPicture]); null leaves room to sign by hand.
  final Uint8List? signature;
  final DateTime createdAt;
  final FormWording wording;

  TournamentEntryList({
    required this.tournamentName,
    required this.unitName,
    required this.sections,
    this.leaderName = '',
    this.leaderPhone = '',
    this.signerTitle = 'TRƯỞNG CÂU LẠC BỘ',
    this.signerName = '',
    this.signature,
    this.wording = const FormWording(),
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  static const _dots = '…………………………………';

  /// Every age group of every list, in order.
  List<EntryListGroup> get groups => [for (final s in sections) ...s.groups];

  /// The people entered, each once however many categories they entered (by name and birth year).
  List<EntryPerson> get _people {
    final seen = <String, EntryPerson>{};
    for (final g in groups) {
      for (final r in g.rows) {
        for (final p in r.people) {
          seen.putIfAbsent('${composeVi(p.name).trim().toLowerCase()}|${p.year}', () => p);
        }
      }
    }
    return seen.values.toList();
  }

  int get athletes => _people.length;
  int get men => _people.where((p) => composeVi(p.gender).trim().toLowerCase() == 'nam').length;
  int get women => _people.where((p) => composeVi(p.gender).trim().toLowerCase() == 'nữ').length;

  /// "Tổng cộng: 16 vận động viên (10 nam, 6 nữ)."; people without a gender are counted apart.
  String get totalLine {
    final unknown = athletes - men - women;
    return 'Tổng cộng: $athletes vận động viên ($men nam, $women nữ${unknown > 0 ? ', $unknown chưa ghi giới tính' : ''}).';
  }

  /// Lines of the table (individual entries and teams).
  int get entries => groups.fold(0, (s, g) => s + g.rows.length);

  String get title => wording.fill(FormPassage.entryListTitle);
  String get tournamentLine => tournamentName.trim().toUpperCase();
  String get unitLine => 'ĐƠN VỊ: ${unitName.trim().isEmpty ? _dots : unitName.trim()}';
  String get leaderLine => 'TRƯỞNG ĐOÀN: ${leaderName.trim().isEmpty ? _dots : leaderName.trim()}';
  String get phoneLine => 'SĐT: ${leaderPhone.trim().isEmpty ? _dots : leaderPhone.trim()}';

  static const columns = [('STT', 1.0), ('Nội dung thi đấu', 6.2), ('Họ và tên', 5.6), ('Năm sinh', 1.9)];

  /// The signature's box: at most 55 × 22 mm, in its own proportions.
  (double, double) get _signatureMm {
    final aspect = signatureAspect(signature!);
    var w = 55.0, h = w / aspect;
    if (h > 22) (h, w) = (22, 22 * aspect);
    return (w, h);
  }

  // ---------------------------------------------------------------- docx

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': signature == null ? _requestContentTypes : _signedContentTypes,
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
        'word/styles.xml': _styles,
        'word/_rels/document.xml.rels': signature == null ? _requestDocumentRels : _signedDocumentRels,
        'word/media/signature.png': ?signature,
      }, createdAt);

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
    const pageWidth = 11906 - 1418 - 1134;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel"><w:body>');
    b.write(ExamDecision._p(title, bold: true, center: true, size: 26));
    b.write(ExamDecision._p(tournamentLine, bold: true, center: true, size: 26, after: 200));
    for (final line in [unitLine, leaderLine, phoneLine]) {
      b.write(ExamDecision._p(line, size: 26, after: 80));
    }

    final total = columns.fold<double>(0, (s, c) => s + c.$2);
    final widths = [for (final c in columns) (c.$2 / total * pageWidth).round()];
    String cell(int i, String text, {String? merge, bool bold = false, bool center = false, int span = 1}) =>
        '<w:tc><w:tcPr><w:tcW w:w="${span == 1 ? widths[i] : widths.sublist(i, i + span).reduce((a, b) => a + b)}" w:type="dxa"/>'
        '${span > 1 ? '<w:gridSpan w:val="$span"/>' : ''}${merge == null ? '' : '<w:vMerge${merge == 'restart' ? ' w:val="restart"' : ''}/>'}'
        '<w:vAlign w:val="center"/></w:tcPr>${ExamDecision._p(text, bold: bold, center: center, size: 24, before: 20, after: 20)}</w:tc>';
    for (final section in sections) {
      if (section.title.isNotEmpty) b.write(ExamDecision._p(section.title, bold: true, center: true, size: 26, before: 200, after: 80));
      b.write('<w:tbl><w:tblPr><w:tblW w:w="$pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
      for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
        b.write('<w:$side w:val="single" w:sz="4" w:space="0" w:color="auto"/>');
      }
      b.write('</w:tblBorders><w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar>'
          '</w:tblPr><w:tblGrid>');
      for (final w in widths) {
        b.write('<w:gridCol w:w="$w"/>');
      }
      b.write('</w:tblGrid><w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>');
      for (final (i, c) in columns.indexed) {
        b.write(cell(i, c.$1, bold: true, center: true));
      }
      b.write('</w:tr>');
      var n = 0;
      for (final g in section.groups) {
        if (g.heading.isNotEmpty) b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>${cell(0, g.heading, center: true, span: 4)}</w:tr>');
        for (final r in g.rows) {
          n++;
          for (final (k, p) in r.people.indexed) {
            final merge = r.people.length == 1 ? null : (k == 0 ? 'restart' : 'continue');
            b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>'
                '${cell(0, k == 0 ? '$n' : '', merge: merge, center: true)}${cell(1, k == 0 ? r.category : '', merge: merge)}'
                '${cell(2, p.name)}${cell(3, '${p.year}', center: true)}</w:tr>');
          }
        }
      }
      b.write('</w:tbl>');
    }
    b.write(ExamDecision._p(totalLine, bold: true, size: 26, before: 160));

    b.write(ExamDecision._grid([pageWidth ~/ 2, pageWidth - pageWidth ~/ 2], [
      [
        ExamDecision._p(''),
        ExamDecision._p(signerTitle, bold: true, center: true, size: 26, before: 240, after: 0) +
            (signature != null
                ? _signatureParagraph()
                : (signerName.trim().isEmpty ? ExamDecision._p('(Ký, ghi rõ họ tên)', italic: true, center: true, size: 24) : ExamDecision._p('')) +
                    ExamDecision._p('', after: 0) * 4) +
            ExamDecision._p(signerName.trim().isEmpty ? '…………………………' : signerName.trim(), bold: true, center: true, size: 26),
      ],
    ]));
    b.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" '
        'w:left="1418" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  // ---------------------------------------------------------------- pdf

  Future<Uint8List> toPdf(DecisionFonts fonts) async {
    final doc = pw.Document(
      title: 'Danh sách đăng ký thi đấu – ${composeVi(unitName)}',
      creator: kFederationName,
      theme: pw.ThemeData.withFont(
        base: pw.Font.ttf(fonts.regular),
        bold: pw.Font.ttf(fonts.bold),
        italic: pw.Font.ttf(fonts.italic),
        boldItalic: pw.Font.ttf(fonts.boldItalic),
      ),
    );
    const cm = PdfPageFormat.cm;
    pw.TextStyle style({bool bold = false, bool italic = false, double size = 13}) => pw.TextStyle(
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
        );
    pw.Widget centered(String text, {bool bold = false, bool italic = false, double size = 13}) => pw.SizedBox(
          width: double.infinity,
          child: pw.Text(composeVi(text), textAlign: pw.TextAlign.center, style: style(bold: bold, italic: italic, size: size)),
        );
    final total = columns.fold<double>(0, (s, c) => s + c.$2);
    const pad = pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2.5);
    pw.Widget text(String v, {bool center = false, bool bold = false}) => pw.Padding(
          padding: pad,
          child: pw.Text(composeVi(v), textAlign: center ? pw.TextAlign.center : pw.TextAlign.left, style: style(bold: bold, size: 12)),
        );
    const line = pw.BorderSide(width: 0.6);

    // Per list its title and column titles, then per age group its heading across the page and a table: a team's number and
    // category sit once beside its members, whose names and years are stacked in their own cells.
    final widths = {for (final (i, c) in columns.indexed) i: pw.FlexColumnWidth(c.$2 / total)};
    pw.Widget stacked(List<String> values, {bool center = false}) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            for (final (k, v) in values.indexed)
              pw.Container(
                decoration: pw.BoxDecoration(border: pw.Border(top: k == 0 ? pw.BorderSide.none : line)),
                child: text(v, center: center),
              ),
          ],
        );
    const sides = pw.TableBorder(left: line, right: line, bottom: line, horizontalInside: line, verticalInside: line);
    final body = <pw.Widget>[
      for (final section in sections) ...() {
        var n = 0;
        return [
          if (section.title.isNotEmpty)
            pw.Padding(padding: const pw.EdgeInsets.only(top: 10, bottom: 5), child: centered(section.title, bold: true)),
          pw.Table(
            border: pw.TableBorder.all(width: 0.6),
            columnWidths: widths,
            children: [pw.TableRow(repeat: true, children: [for (final c in columns) text(c.$1, center: true, bold: true)])],
          ),
          for (final g in section.groups) ...[
            if (g.heading.isNotEmpty)
              pw.Container(
                width: double.infinity,
                decoration: const pw.BoxDecoration(border: pw.Border(left: line, right: line, bottom: line)),
                child: text(g.heading, center: true),
              ),
            pw.Table(
              border: sides,
              columnWidths: widths,
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              children: [
                for (final r in g.rows)
                  pw.TableRow(children: [
                    text('${++n}', center: true),
                    text(r.category),
                    stacked([for (final p in r.people) p.name]),
                    stacked([for (final p in r.people) '${p.year}'], center: true),
                  ]),
              ],
            ),
          ],
        ];
      }(),
    ];

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(2.5 * cm, 2 * cm, 2 * cm, 2 * cm),
      build: (ctx) => [
        centered(title, bold: true),
        centered(tournamentLine, bold: true),
        pw.SizedBox(height: 10),
        for (final l in [unitLine, leaderLine, phoneLine])
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: pw.Text(composeVi(l), style: style())),
        pw.SizedBox(height: 6),
        ...body,
        pw.SizedBox(height: 8),
        pw.Text(composeVi(totalLine), style: style(bold: true)),
        pw.SizedBox(height: 14),
        pw.Row(children: [
          pw.Expanded(child: pw.SizedBox()),
          pw.Expanded(
            child: pw.Column(children: [
              centered(signerTitle, bold: true),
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
                if (signerName.trim().isEmpty) centered('(Ký, ghi rõ họ tên)', italic: true, size: 12) else pw.SizedBox(height: 16),
                pw.SizedBox(height: 60),
              ],
              centered(signerName.trim().isEmpty ? '…………………………' : signerName.trim(), bold: true),
            ]),
          ),
        ]),
      ],
    ));
    return doc.save();
  }
}
