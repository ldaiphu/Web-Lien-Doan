/// Office exports: a stored (uncompressed) ZIP writer plus minimal SpreadsheetML (.xlsx)
/// and WordprocessingML (.docx) parts, with optional QR codes (PNG) per row.
/// The PDF version of the same table lives in export_pdf.dart.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import 'vi_text.dart';

const String kXlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const String kDocxMime = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const String kPdfMime = 'application/pdf';

/// Upper-left line of every printed list.
const String kFederationName = 'LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG';

/// QR code of [data] as a black-on-white PNG ([scale] pixels per module, 2-module quiet zone).
Uint8List qrPng(String data, {int scale = 5}) {
  final qr = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
  const quiet = 2;
  final n = qr.moduleCount;
  final size = (n + 2 * quiet) * scale;
  final image = img.Image(width: size, height: size, numChannels: 1);
  img.fill(image, color: img.ColorUint8.rgb(255, 255, 255));
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (!qr.isDark(r, c)) continue;
      final x = (c + quiet) * scale, y = (r + quiet) * scale;
      img.fillRect(image, x1: x, y1: y, x2: x + scale - 1, y2: y + scale - 1, color: img.ColorUint8.rgb(0, 0, 0));
    }
  }
  return img.encodePng(image);
}

class ExportColumn {
  final String title;

  /// Approximate width in characters (Excel) — also the relative width in Word.
  final double width;
  final bool center;

  /// Amount of money: a number with a thousands separator ("1.250.000").
  final bool money;

  const ExportColumn(this.title, {this.width = 16, this.center = false, this.money = false});

  /// Text of a cell in Word, PDF and the preview.
  String text(Object? v) => money && v is num ? groupThousands(v.round()) : '${v ?? ''}';
}

/// 1250000 → "1.250.000".
String groupThousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// A paragraph of running text in a printed document, such as the grounds and articles of a decision.
class ExportParagraph {
  final String text;

  /// Bold words before [text], e.g. "Điều 1.".
  final String? lead;
  final bool bold;
  final bool center;

  const ExportParagraph(this.text, {this.lead, this.bold = false, this.center = false});
}

/// One printable list: header lines, a table and optional signature boxes.
class ExportTable {
  /// Upper-left line(s) of the Vietnamese administrative header, e.g. the federation and club.
  final List<String> issuer;
  final String title;
  final String? subtitle;
  final List<ExportColumn> columns;

  /// Cells are `String`, `num` or null.
  final List<List<Object?>> rows;

  /// Signature boxes under the table (Word and PDF), e.g. "Huấn luyện viên".
  final List<String> signers;

  /// Optional link per row, printed as a QR code in an extra last column
  /// (e.g. the certificate verification page). Null entries leave the cell empty.
  final List<String?>? qrLinks;
  final String qrTitle;

  /// Word for the counted rows in "Tổng cộng: n người."
  final String unit;

  /// Bold last row of the table (e.g. the fee total), not counted in [totalLine].
  final List<Object?>? totalRow;

  /// Replaces "Tổng cộng: n người." under the table.
  final String? summary;
  final DateTime createdAt;

  /// Columns whose runs of equal, non-empty values in consecutive rows print as one merged cell,
  /// e.g. a club over the rows of its officials.
  final Set<int> mergeColumns;

  /// One key per row: when given, a merged run of [mergeColumns] stays within rows of the same
  /// non-null key (a team's members), and rows without a key never merge.
  final List<String?>? rowGroups;

  /// Rows printed as one heading across the whole table, bold italic and centred (e.g. "1. Kata cá nhân nam"):
  /// only their first cell is printed, and they never merge with the rows around them.
  final Set<int> headingRows;

  /// Plain line under the issuer, e.g. the decision number "Số: ……/QĐ".
  final String? issuerNote;

  /// The place and date go under the national motto instead of above the signatures.
  final bool headerDate;

  /// Running text between the title and the table, and between the table and the signatures
  /// (Word, PDF and the page preview; the Excel sheet keeps only the table).
  final List<ExportParagraph> preamble;
  final List<ExportParagraph> closing;

  /// Names printed under the signature space, one per entry of [signers] (empty = none).
  final List<String> signerNames;

  /// Signatures (PNG) drawn in the signature space, one per entry of [signers] (null: signed by
  /// hand). Word, PDF and the page print them; the Excel sheet does not.
  final List<Uint8List?> signerImages;

  /// Line under each signer's title.
  final String signNote;

  /// "Nơi nhận:" lines printed at the left of the signatures, as on an official decision.
  final List<String> recipients;

  /// A4 portrait instead of landscape (Word, PDF and the page preview).
  final bool portrait;

  /// Also print [signers] in the Excel sheet, one row under the table, spread across it (Word and
  /// PDF always print them), e.g. the judges under a grading sheet.
  final bool signersInSheet;

  /// A book of lists printed one after the other, each from a new page (Word, PDF, the page preview)
  /// or on its own sheet (Excel), e.g. one copy per unit to hand out and sign. When given, this table's
  /// own rows are not printed: it only names the file ([title]).
  final List<ExportTable> parts;

  /// Name of this list's Excel sheet inside a book (at most 31 characters are kept).
  final String? sheetName;

  /// Height of every row of the Excel table, in points (null: Excel's own), to hold a picture; Excel then
  /// also keeps the pictures sharper.
  final double? sheetRowHeight;

  /// The place and date above the signatures carry the day the file is made, instead of dots.
  final bool dated;

  ExportTable({
    this.issuer = const [kFederationName],
    required this.title,
    this.subtitle,
    required this.columns,
    required this.rows,
    this.signers = const [],
    this.qrLinks,
    this.qrTitle = 'Mã QR xác nhận',
    this.unit = 'người',
    this.totalRow,
    this.summary,
    DateTime? createdAt,
    this.mergeColumns = const {},
    this.rowGroups,
    this.headingRows = const {},
    this.issuerNote,
    this.headerDate = false,
    this.preamble = const [],
    this.closing = const [],
    this.signerNames = const [],
    this.signerImages = const [],
    this.signNote = '(Ký, ghi rõ họ tên)',
    this.recipients = const [],
    this.portrait = false,
    this.signersInSheet = false,
    this.parts = const [],
    this.sheetName,
    this.sheetRowHeight,
    this.dated = false,
  }) : createdAt = createdAt ?? DateTime.now();

  /// "Lâm Đồng, ngày ..... tháng ..... năm 2026", left for the signer to fill in, or the day the file is
  /// made when [dated].
  String get placeDate => dated
      ? 'Lâm Đồng, ngày ${createdAt.day.toString().padLeft(2, '0')} tháng ${createdAt.month.toString().padLeft(2, '0')} năm ${createdAt.year}'
      : 'Lâm Đồng, ngày ..... tháng ..... năm ${createdAt.year}';

  String signerName(int i) => i < signerNames.length ? signerNames[i].trim() : '';

  /// The signature drawn for signer [i], if any.
  Uint8List? signerImage(int i) {
    final png = i < signerImages.length ? signerImages[i] : null;
    return png == null || png.isEmpty ? null : png;
  }

  /// The printed size of a signature in mm: its own proportions, at most 50 × 20 mm.
  static (double, double) signatureSize(Uint8List png) {
    final image = img.decodePng(png);
    if (image == null || image.width == 0 || image.height == 0) return (40, 16);
    final scale = [50 / image.width, 20 / image.height].reduce((a, b) => a < b ? a : b);
    return (image.width * scale, image.height * scale);
  }

  /// Rows the cell at [row] / [col] spans: above 1 it starts a merged run, 0 means the run above
  /// covers it, 1 is a plain cell.
  int spanAt(int row, int col) => _spans[col]?[row] ?? 1;

  late final Map<int, List<int>> _spans = {
    for (final c in mergeColumns)
      if (c < columns.length) c: _runs(c),
  };

  List<int> _runs(int col) {
    String? group(int r) => rowGroups == null ? '' : (r < rowGroups!.length ? rowGroups![r] : null);
    String key(int r) {
      if (headingRows.contains(r)) return '';
      final value = '${col < rows[r].length ? rows[r][col] ?? '' : ''}';
      final g = group(r);
      return value.isEmpty || g == null ? '' : '$g\u0000$value';
    }
    final out = List.filled(rows.length, 1);
    var r = 0;
    while (r < rows.length) {
      var end = r + 1;
      if (key(r).isNotEmpty) {
        while (end < rows.length && key(end) == key(r)) {
          out[end] = 0;
          end++;
        }
      }
      out[r] = end - r;
      r = end;
    }
    return out;
  }

  bool get hasQr => qrLinks != null && qrLinks!.any((l) => l != null && l.isNotEmpty);

  /// The text of heading row [row], or null for an ordinary row.
  String? headingAt(int row) => headingRows.contains(row) ? '${rows[row].firstOrNull ?? ''}' : null;

  String? qrAt(int row) {
    final links = qrLinks;
    if (links == null || row >= links.length) return null;
    final l = links[row];
    return l == null || l.isEmpty ? null : l;
  }

  /// Columns as printed, including the QR column when there are links.
  List<ExportColumn> get printedColumns => [...columns, if (hasQr) ExportColumn(qrTitle, width: 12, center: true)];

  /// Nothing to print: no rows, or a book whose parts have none.
  bool get isEmpty => parts.isEmpty ? rows.isEmpty : parts.every((p) => p.rows.isEmpty);

  String get totalLine => summary ?? 'Tổng cộng: ${rows.length} $unit.';

  Uint8List toXlsx() {
    if (parts.isNotEmpty) return _bookXlsx();
    final images = <String, List<int>>{};
    final anchors = StringBuffer();
    if (hasQr) {
      for (var r = 0; r < rows.length; r++) {
        final link = qrAt(r);
        if (link == null) continue;
        final id = images.length + 1;
        images['xl/media/qr$id.png'] = qrPng(link, scale: 4);
        anchors.write(_xlsxAnchor(id, columns.length, _headerRow + r));
      }
    }
    final drawing = images.isNotEmpty;
    return buildZip({
      '[Content_Types].xml': drawing ? _xlsxContentTypesWithDrawing : _xlsxContentTypes,
      '_rels/.rels': _rootRels,
      'xl/workbook.xml': sheetRowHeight == null ? _workbook : _workbook.replaceFirst('</workbook>', '$_pictureDpi</workbook>'),
      'xl/_rels/workbook.xml.rels': _workbookRels,
      'xl/styles.xml': _xlsxStyles,
      'xl/worksheets/sheet1.xml': _sheet(drawing: drawing),
      if (drawing) ...{
        'xl/worksheets/_rels/sheet1.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="$_relNs"><Relationship Id="rId1" Type="$_odRel/drawing" Target="../drawings/drawing1.xml"/></Relationships>',
        'xl/drawings/drawing1.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<xdr:wsDr xmlns:xdr="$_xdrNs" xmlns:a="$_aNs" xmlns:r="$_odRel">$anchors</xdr:wsDr>',
        'xl/drawings/_rels/drawing1.xml.rels': _imageRels(images.length, '../media/qr'),
        ...images,
      },
    }, createdAt);
  }

  Uint8List toDocx() {
    if (parts.isNotEmpty) return _bookDocx();
    final images = <String, List<int>>{};
    final qrRuns = <int, String>{};
    if (hasQr) {
      for (var r = 0; r < rows.length; r++) {
        final link = qrAt(r);
        if (link == null) continue;
        final id = images.length + 1;
        images['word/media/qr$id.png'] = qrPng(link, scale: 4);
        qrRuns[r] = _docxImage(id);
      }
    }
    final signatures = _signatureMedia('');
    return buildZip({
      '[Content_Types].xml': _docxContentTypes,
      '_rels/.rels': _rootRels,
      'word/document.xml': _document(qrRuns),
      if (images.isNotEmpty || signatures.isNotEmpty) ...{
        'word/_rels/document.xml.rels': _imageRels(images.length, 'media/qr', extra: signatures.keys),
        ...images,
        for (final e in signatures.entries) 'word/media/sig${e.key}.png': e.value,
      },
    }, createdAt);
  }

  // ---------------------------------------------------------------- html preview

  /// Printable HTML of the list for the in-app preview: [sheet] imitates the Excel grid
  /// (column letters, row numbers), otherwise an A4 landscape page like the Word file.
  String toHtml({bool sheet = false}) {
    if (parts.isNotEmpty) {
      // the first part's page, then each further part's body after a page break
      final pages = [for (final x in parts) x.toHtml(sheet: sheet)];
      String body(String html) => html.substring(html.indexOf('<body>') + 6, html.lastIndexOf('</body>'));
      return '${pages.first.substring(0, pages.first.indexOf('<body>') + 6)}'
          '${[for (final h in pages) body(h)].join('<div style="page-break-before:always;height:24px"></div>')}</body></html>';
    }
    final columns = printedColumns;
    String esc(Object? v) => _esc('${v ?? ''}').replaceAll('\n', '<br>');
    String qrImg(String link, int px) =>
        '<img src="data:image/png;base64,${base64Encode(qrPng(link, scale: 3))}" width="$px" height="$px" alt="QR">';
    final b = StringBuffer('<!DOCTYPE html><html lang="vi"><head><meta charset="utf-8"><title>${esc(title)}</title><style>');
    if (sheet) {
      b.write('body{margin:0;font:13px Calibri,Arial,sans-serif;color:#111;background:#fff}'
          'table{border-collapse:collapse}td,th{border:1px solid #d4d4d4;padding:3px 6px;white-space:pre-wrap;vertical-align:middle}'
          'th.c{background:#f3f3f3;color:#555;font-weight:normal;text-align:center;position:sticky;top:0}'
          'td.n{background:#f3f3f3;color:#555;text-align:center;min-width:28px}'
          '.h{background:#e8eeeb;font-weight:bold;text-align:center}.t{font-weight:bold;font-size:17px;text-align:center}'
          '.b{font-weight:bold}.i{font-style:italic;text-align:center}.ce{text-align:center}.r{text-align:right}'
          '.hr{font-weight:bold;font-style:italic;text-align:center}'
          '@page{size:A4 landscape;margin:12mm}@media print{th.c,td.n{display:none}}');
    } else {
      b.write('body{margin:0;background:#eef0f2;font:12pt "Times New Roman",serif;color:#000}'
          '.page{background:#fff;width:277mm;min-height:180mm;margin:16px auto;padding:14mm 16mm;box-shadow:0 2px 10px rgba(0,0,0,.15)}'
          '.hd{display:flex;justify-content:space-between;text-align:center}.hd div{width:48%}.u{text-decoration:underline}'
          'h1{font-size:15pt;text-align:center;margin:14px 0 2px}.sub{text-align:center;font-style:italic;margin-bottom:10px}'
          'table.l{width:100%;border-collapse:collapse;table-layout:fixed}table.l td,table.l th{border:1px solid #000;padding:3px 5px;font-size:11pt;vertical-align:middle;word-wrap:break-word}'
          'table.l th{background:#e8eeeb}.ce{text-align:center}.sg{display:flex;justify-content:space-around;text-align:center;margin-top:16px}'
          '.sg div{min-height:110px;flex:1}.i{font-style:italic}.b{font-weight:bold}.r{text-align:right}'
          'table.l td.hr{font-weight:bold;font-style:italic;text-align:center}'
          '.pa{text-align:justify;text-indent:10mm;margin:0 0 5px;font-size:13pt}.pa.ce{text-indent:0;text-align:center}'
          '.rc{text-align:left!important;font-size:11pt}.nm{margin-top:70px;font-weight:bold}.note{margin-top:8px}'
          '@page{size:A4 ${portrait ? 'portrait' : 'landscape'};margin:0}@media print{body{background:#fff}.page{box-shadow:none;margin:0;width:auto}}');
      if (portrait) {
        b.write('.page{width:160mm;min-height:257mm;padding:20mm 20mm 20mm 30mm}'
            '.hd div:first-child{width:40%}.hd div:last-child{width:60%;white-space:nowrap}');
      }
    }
    b.write('</style></head><body>');
    if (sheet) {
      b.write('<table><tr><th class="c"></th>');
      for (var i = 0; i < columns.length; i++) {
        b.write('<th class="c" style="min-width:${(columns[i].width * 7).round()}px">${_colName(i)}</th>');
      }
      b.write('</tr>');
      void line(int r, String cls, String text) =>
          b.write('<tr><td class="n">$r</td><td class="$cls" colspan="${columns.length}">$text</td></tr>');
      line(1, 'b', esc(issuer.join(' · ')));
      line(2, 't', esc(title.toUpperCase()));
      line(3, 'i', esc(subtitle ?? ''));
      line(4, '', '');
      b.write('<tr><td class="n">5</td>');
      for (final c in columns) {
        b.write('<td class="h">${esc(c.title)}</td>');
      }
      b.write('</tr>');
      for (final (r, row) in rows.indexed) {
        if (headingAt(r) case final h?) {
          b.write('<tr><td class="n">${_headerRow + 1 + r}</td><td class="hr" colspan="${columns.length}">${esc(h)}</td></tr>');
          continue;
        }
        b.write('<tr><td class="n">${_headerRow + 1 + r}</td>');
        for (var i = 0; i < columns.length; i++) {
          final span = spanAt(r, i);
          if (span == 0) continue; // covered by the merged cell above
          final qr = i == this.columns.length ? qrAt(r) : null;
          final v = i < row.length ? row[i] : null;
          final rowspan = span > 1 ? ' rowspan="$span"' : '';
          b.write('<td$rowspan class="${_cellClass(columns[i])}">${qr != null ? qrImg(qr, 66) : esc(columns[i].text(v))}</td>');
        }
        b.write('</tr>');
      }
      final total = totalRow;
      if (total != null) {
        b.write('<tr><td class="n">${_headerRow + 1 + rows.length}</td>');
        for (var i = 0; i < columns.length; i++) {
          final v = i < total.length ? total[i] : null;
          b.write('<td class="b ${_cellClass(columns[i])}">${esc(columns[i].text(v))}</td>');
        }
        b.write('</tr>');
      }
      b.write('</table>');
    } else {
      b.write('<div class="page"><div class="hd"><div>');
      for (var i = 0; i < issuer.length; i++) {
        b.write(i == issuer.length - 1 ? '<b>${esc(issuer[i])}</b><br>' : '${esc(issuer[i])}<br>');
      }
      if (issuerNote case final note? when note.isNotEmpty) b.write('<div class="note">${esc(note)}</div>');
      b.write('</div><div><b>CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM</b><br><b class="u">Độc lập – Tự do – Hạnh phúc</b>');
      if (headerDate) b.write('<div class="note i">${esc(placeDate)}</div>');
      b.write('</div></div>');
      String para(ExportParagraph p) => '<p class="pa${p.center ? ' ce' : ''}${p.bold ? ' b' : ''}">'
          '${p.lead == null || p.lead!.isEmpty ? '' : '<b>${esc(p.lead)}</b> '}${esc(p.text)}</p>';
      b.write('<h1>${esc(title.toUpperCase())}</h1>');
      if (subtitle != null && subtitle!.isNotEmpty) b.write('<div class="sub${headerDate ? ' b' : ''}">${esc(subtitle)}</div>');
      for (final p in preamble) {
        b.write(para(p));
      }
      final total = columns.fold<double>(0, (s, c) => s + c.width);
      b.write('<table class="l"><colgroup>');
      for (final c in columns) {
        b.write('<col style="width:${(c.width / total * 100).toStringAsFixed(2)}%">');
      }
      b.write('</colgroup><thead><tr>');
      for (final c in columns) {
        b.write('<th>${esc(c.title)}</th>');
      }
      b.write('</tr></thead><tbody>');
      for (final (r, row) in rows.indexed) {
        if (headingAt(r) case final h?) {
          b.write('<tr><td class="hr" colspan="${columns.length}">${esc(h)}</td></tr>');
          continue;
        }
        b.write('<tr>');
        for (var i = 0; i < columns.length; i++) {
          final span = spanAt(r, i);
          if (span == 0) continue; // covered by the merged cell above
          final qr = i == this.columns.length ? qrAt(r) : null;
          final v = i < row.length ? row[i] : null;
          final rowspan = span > 1 ? ' rowspan="$span"' : '';
          b.write('<td$rowspan class="${_cellClass(columns[i])}">${qr != null ? qrImg(qr, 64) : esc(columns[i].text(v))}</td>');
        }
        b.write('</tr>');
      }
      final sum = totalRow;
      if (sum != null) {
        b.write('<tr>');
        for (var i = 0; i < columns.length; i++) {
          final v = i < sum.length ? sum[i] : null;
          b.write('<td class="b ${_cellClass(columns[i])}">${esc(columns[i].text(v))}</td>');
        }
        b.write('</tr>');
      }
      b.write('</tbody></table>');
      if (totalLine.isNotEmpty) b.write('<div class="i">${esc(totalLine)}</div>');
      if (closing.isNotEmpty) b.write('<div style="height:6px"></div>');
      for (final p in closing) {
        b.write(para(p));
      }
      if (signers.isNotEmpty) {
        b.write('<div class="sg">');
        if (recipients.isNotEmpty) {
          b.write('<div class="rc"><b class="i">Nơi nhận:</b>${[for (final r in recipients) '<br>${esc(r)}'].join()}</div>');
        }
        for (var i = 0; i < signers.length; i++) {
          final date = headerDate ? '' : (i == signers.length - 1 ? '<span class="i">${esc(placeDate)}</span><br>' : '&nbsp;<br>');
          final sig = signerImage(i);
          final drawn = sig == null
              ? ''
              : '<div style="margin-top:6px"><img alt="Chữ ký" style="max-width:50mm;max-height:20mm" '
                  'src="data:image/png;base64,${base64Encode(sig)}"></div>';
          final name = signerName(i).isEmpty ? '' : '<div class="nm"${sig == null ? '' : ' style="margin-top:4px"'}>${esc(signerName(i))}</div>';
          b.write('<div>$date<b>${esc(signers[i].toUpperCase())}</b><br><span class="i">${esc(signNote)}</span>$drawn$name</div>');
        }
        b.write('</div>');
      }
      b.write('</div>');
    }
    b.write('</body></html>');
    return b.toString();
  }

  // ---------------------------------------------------------------- books

  /// One sheet per part; the parts have no QR codes.
  Uint8List _bookXlsx() {
    final names = <String>{};
    String nameOf(int i) {
      var n = (parts[i].sheetName ?? '${i + 1}').replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
      if (n.length > 31) n = n.substring(0, 31).trim();
      if (n.isEmpty) n = '${i + 1}';
      var unique = n;
      for (var k = 2; names.contains(unique.toLowerCase()); k++) {
        final tail = ' ($k)';
        unique = '${n.length + tail.length > 31 ? n.substring(0, 31 - tail.length) : n}$tail';
      }
      names.add(unique.toLowerCase());
      return unique;
    }

    final count = parts.length;
    final sheets = StringBuffer(), rels = StringBuffer(), types = StringBuffer();
    for (var i = 0; i < count; i++) {
      sheets.write('<sheet name="${_esc(nameOf(i))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
      rels.write('<Relationship Id="rId${i + 1}" Type="$_odRel/worksheet" Target="worksheets/sheet${i + 1}.xml"/>');
      types.write('<Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
    }
    return buildZip({
      '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '$types'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '</Types>',
      '_rels/.rels': _rootRels,
      'xl/workbook.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="$_ssNs" xmlns:r="$_odRel"><sheets>$sheets</sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="$_relNs">$rels'
          '<Relationship Id="rId${count + 1}" Type="$_odRel/styles" Target="styles.xml"/></Relationships>',
      'xl/styles.xml': _xlsxStyles,
      for (var i = 0; i < count; i++) 'xl/worksheets/sheet${i + 1}.xml': parts[i]._sheet(),
    }, createdAt);
  }

  /// The parts' bodies one after the other, each from a new page, in the first part's page setup.
  Uint8List _bookDocx() {
    final docs = [for (final (i, x) in parts.indexed) x._document(const {}, 'p${i}s')];
    final signatures = {for (final (i, x) in parts.indexed) ...x._signatureMedia('p${i}s')};
    String body(String d) => d.substring(d.indexOf('<w:body>') + 8, d.lastIndexOf('<w:sectPr'));
    final first = docs.first;
    final joined = '${first.substring(0, first.indexOf('<w:body>') + 8)}'
        '${[for (final d in docs) body(d)].join('<w:p><w:r><w:br w:type="page"/></w:r></w:p>')}'
        '${first.substring(first.lastIndexOf('<w:sectPr'))}';
    return buildZip({
      '[Content_Types].xml': _docxContentTypes,
      '_rels/.rels': _rootRels,
      'word/document.xml': joined,
      if (signatures.isNotEmpty) ...{
        'word/_rels/document.xml.rels': _imageRels(0, 'media/qr', extra: signatures.keys),
        for (final e in signatures.entries) 'word/media/sig${e.key}.png': e.value,
      },
    }, createdAt);
  }

  /// The signature pictures of this table for Word, keyed as their relationship ids end.
  Map<String, Uint8List> _signatureMedia(String sigKey) => {
        for (var i = 0; i < signers.length; i++) '$sigKey$i': ?signerImage(i),
      };

  /// A signature drawn inline, in its own proportions (at most 50 × 20 mm).
  static String _docxSignature(Uint8List png, String key) {
    final (w, h) = signatureSize(png);
    final cx = (w * 36000).round(), cy = (h * 36000).round();
    final id = 5000 + key.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) % 90000);
    return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" name="Chữ ký $key"/>'
        '<a:graphic xmlns:a="$_aNs"><a:graphicData uri="$_picNs"><pic:pic xmlns:pic="$_picNs">'
        '<pic:nvPicPr><pic:cNvPr id="$id" name="sig$key.png"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="rIdSig$key"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r>';
  }

  // ---------------------------------------------------------------- xlsx

  static const _headerRow = 5;

  /// Size of a QR picture in Excel and Word, in EMU (1 pt = 12700 EMU).
  static const _qrEmu = 50 * 12700;

  String _sheet({bool drawing = false}) {
    final columns = printedColumns;
    final last = _colName(columns.length - 1);
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<worksheet xmlns="$_ssNs" xmlns:r="$_odRel">');
    const headerRow = _headerRow;
    b.write('<sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="$headerRow" topLeftCell="A${headerRow + 1}" activePane="bottomLeft" state="frozen"/>'
        '</sheetView></sheetViews><cols>');
    for (var i = 0; i < columns.length; i++) {
      b.write('<col min="${i + 1}" max="${i + 1}" width="${columns[i].width}" customWidth="1"/>');
    }
    b.write('</cols><sheetData>');
    void textRow(int r, String text, int style) =>
        b.write('<row r="$r"><c r="A$r" s="$style" t="inlineStr"><is><t xml:space="preserve">${_esc(text)}</t></is></c></row>');
    textRow(1, issuer.join(' · '), _sBold);
    textRow(2, title.toUpperCase(), _sTitle);
    textRow(3, subtitle ?? '', _sItalic);
    b.write('<row r="$headerRow" ht="30" customHeight="1">');
    for (var i = 0; i < columns.length; i++) {
      b.write('<c r="${_colName(i)}$headerRow" s="$_sHeader" t="inlineStr"><is><t xml:space="preserve">${_esc(columns[i].title)}</t></is></c>');
    }
    b.write('</row>');
    final merges = ['A1:${last}1', 'A2:${last}2', 'A3:${last}3'];
    for (var r = 0; r < rows.length; r++) {
      final n = headerRow + 1 + r;
      if (headingAt(r) case final h?) {
        // one bordered cell across the table; the covered cells stay, empty, for the borders
        b.write('<row r="$n" ht="22" customHeight="1">');
        for (var i = 0; i < columns.length; i++) {
          _xlsxCell(b, '${_colName(i)}$n', i == 0 ? h : null, _sHeading);
        }
        b.write('</row>');
        if (columns.length > 1) merges.add('A$n:$last$n');
        continue;
      }
      final height = qrAt(r) != null ? 58 : sheetRowHeight;
      b.write(height != null ? '<row r="$n" ht="$height" customHeight="1">' : '<row r="$n">');
      for (var i = 0; i < columns.length; i++) {
        final span = spanAt(r, i);
        // a covered cell stays, empty, so the merged area keeps its borders
        final v = span == 0 || i >= rows[r].length ? null : rows[r][i];
        _xlsxCell(b, '${_colName(i)}$n', v, columns[i].money ? _sMoney : (columns[i].center ? _sCenter : _sCell));
        if (span > 1) merges.add('${_colName(i)}$n:${_colName(i)}${n + span - 1}');
      }
      b.write('</row>');
    }
    final total = totalRow;
    if (total != null) {
      final n = headerRow + 1 + rows.length;
      b.write('<row r="$n">');
      for (var i = 0; i < columns.length; i++) {
        final v = i < total.length ? total[i] : null;
        _xlsxCell(b, '${_colName(i)}$n', v, columns[i].money ? _sTotalMoney : _sTotal);
      }
      b.write('</row>');
    }
    if (signersInSheet && signers.isNotEmpty) {
      // one empty row, then the signers spread from the second column to the third from last
      final n = headerRow + rows.length + (total == null ? 2 : 3);
      final from = columns.length > 1 ? 1 : 0, to = columns.length > 3 ? columns.length - 3 : columns.length - 1;
      b.write('<row r="$n">');
      for (var i = 0; i < signers.length; i++) {
        final col = signers.length == 1 ? from : from + ((to - from) * i / (signers.length - 1)).round();
        _xlsxCell(b, '${_colName(col)}$n', signers[i].toUpperCase(), _sBold);
      }
      b.write('</row>');
    }
    b.write('</sheetData><mergeCells count="${merges.length}">${[for (final m in merges) '<mergeCell ref="$m"/>'].join()}</mergeCells>'
        '<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/>'
        '<pageSetup paperSize="9" orientation="landscape" fitToHeight="0"/>'
        '${drawing ? '<drawing r:id="rId1"/>' : ''}</worksheet>');
    return b.toString();
  }

  /// A QR picture inside the cell at 0-based [col] / [row], 4 pt from its top-left corner
  /// (two-cell anchor: every spreadsheet app places it in the right cell).
  static String _xlsxAnchor(int id, int col, int row) => '<xdr:twoCellAnchor editAs="oneCell">'
      '<xdr:from><xdr:col>$col</xdr:col><xdr:colOff>50800</xdr:colOff><xdr:row>$row</xdr:row><xdr:rowOff>50800</xdr:rowOff></xdr:from>'
      '<xdr:to><xdr:col>$col</xdr:col><xdr:colOff>${50800 + _qrEmu}</xdr:colOff><xdr:row>$row</xdr:row><xdr:rowOff>${50800 + _qrEmu}</xdr:rowOff></xdr:to>'
      '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${id + 1}" name="QR $id"/>'
      '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
      '<xdr:blipFill><a:blip r:embed="rId$id"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
      '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_qrEmu" cy="$_qrEmu"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:twoCellAnchor>';

  /// Inline picture run for `word/media/qr<id>.png` (relationship `rId<id>`).
  static String _docxImage(int id) => '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$_qrEmu" cy="$_qrEmu"/><wp:docPr id="$id" name="QR $id"/>'
      '<a:graphic xmlns:a="$_aNs"><a:graphicData uri="$_picNs"><pic:pic xmlns:pic="$_picNs">'
      '<pic:nvPicPr><pic:cNvPr id="$id" name="qr$id.png"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="rId$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_qrEmu" cy="$_qrEmu"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>'
      '</wp:inline></w:drawing></w:r>';

  static String _imageRels(int count, String prefix, {Iterable<String> extra = const []}) {
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="$_relNs">');
    for (var i = 1; i <= count; i++) {
      b.write('<Relationship Id="rId$i" Type="$_odRel/image" Target="$prefix$i.png"/>');
    }
    // signatures (Word only): rIdSig<key> → media/sig<key>.png
    for (final k in extra) {
      b.write('<Relationship Id="rIdSig$k" Type="$_odRel/image" Target="media/sig$k.png"/>');
    }
    b.write('</Relationships>');
    return b.toString();
  }

  static const _sTitle = 1, _sHeader = 2, _sCell = 3, _sCenter = 4, _sItalic = 5, _sBold = 6;
  static const _sMoney = 7, _sTotal = 8, _sTotalMoney = 9, _sHeading = 10;

  static void _xlsxCell(StringBuffer b, String ref, Object? v, int style) {
    if (v is num) {
      b.write('<c r="$ref" s="$style"><v>$v</v></c>');
    } else {
      b.write('<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${_esc('${v ?? ''}')}</t></is></c>');
    }
  }

  static String _cellClass(ExportColumn c) => c.money ? 'r' : (c.center ? 'ce' : '');

  // ---------------------------------------------------------------- docx

  /// Page margins in twips: 1.6 cm at the sides of a landscape page; 3 cm left and 2 cm right
  /// on a portrait one, as for official papers.
  int get _marginLeft => portrait ? 1701 : 900;
  int get _marginRight => portrait ? 1134 : 900;

  /// Usable width of the A4 page, in twips.
  int get _pageWidth => (portrait ? 11906 : 16838) - _marginLeft - _marginRight;

  String _document([Map<int, String> qrRuns = const {}, String sigKey = '']) {
    final columns = printedColumns;
    final pageWidth = _pageWidth;
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs" xmlns:r="$_odRel" xmlns:wp="$_wpNs"><w:body>');

    // Administrative header: issuer on the left, national motto on the right.
    b.write(_layoutTable(pageWidth, [
      [
        for (var i = 0; i < issuer.length; i++) _p(issuer[i], bold: i == issuer.length - 1, center: true, size: 24),
        if (issuerNote case final note? when note.isNotEmpty) ...[_p('', size: 12), _p(note, center: true, size: 24)],
      ].join(),
      _p('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', bold: true, center: true, size: 24) +
          _p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true) +
          (headerDate ? _p('', size: 12) + _p(placeDate, italic: true, center: true, size: 24) : ''),
    ], weights: portrait ? const [2, 3] : null));
    b.write(_p('', size: 12));
    b.write(_p(title.toUpperCase(), bold: true, center: true, size: 30));
    if (subtitle != null && subtitle!.isNotEmpty) b.write(_p(subtitle!, italic: !headerDate, bold: headerDate, center: true, size: 26));
    b.write(_p('', size: 12));
    for (final p in preamble) {
      b.write(_para(p));
    }
    if (preamble.isNotEmpty) b.write(_p('', size: 8));

    final total = columns.fold<double>(0, (s, c) => s + c.width);
    final widths = [for (final c in columns) (c.width / total * pageWidth).round()];
    b.write('<w:tbl><w:tblPr><w:tblW w:w="$pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="single" w:sz="4" w:space="0" w:color="auto"/>');
    }
    b.write('</w:tblBorders><w:tblCellMar><w:top w:w="40" w:type="dxa"/><w:left w:w="80" w:type="dxa"/>'
        '<w:bottom w:w="40" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr><w:tblGrid>');
    for (final w in widths) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid><w:tr><w:trPr><w:tblHeader/></w:trPr>');
    for (var i = 0; i < columns.length; i++) {
      b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:shd w:val="clear" w:color="auto" w:fill="E8EEEB"/>'
          '<w:vAlign w:val="center"/></w:tcPr>${_p(columns[i].title, bold: true, center: true, size: 22)}</w:tc>');
    }
    b.write('</w:tr>');
    for (final (r, row) in rows.indexed) {
      if (headingAt(r) case final h?) {
        // keep the heading on the page of the rows under it
        b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr><w:tc><w:tcPr><w:tcW w:w="$pageWidth" w:type="dxa"/>'
            '<w:gridSpan w:val="${columns.length}"/><w:vAlign w:val="center"/></w:tcPr>'
            '${_p(h, bold: true, italic: true, center: true, size: 24).replaceFirst('<w:pPr>', '<w:pPr><w:keepNext/>')}</w:tc></w:tr>');
        continue;
      }
      b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var i = 0; i < columns.length; i++) {
        final span = spanAt(r, i);
        final v = span == 0 || i >= row.length ? null : row[i];
        final qr = i == this.columns.length ? qrRuns[r] : null;
        final cell = qr != null
            ? '<w:p><w:pPr><w:spacing w:before="40" w:after="40"/><w:jc w:val="center"/></w:pPr>$qr</w:p>'
            : _p(columns[i].text(v), center: columns[i].center, right: columns[i].money, size: 22);
        final merge = switch (span) { 0 => '<w:vMerge/>', 1 => '', _ => '<w:vMerge w:val="restart"/>' };
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/>$merge<w:vAlign w:val="center"/></w:tcPr>$cell</w:tc>');
      }
      b.write('</w:tr>');
    }
    final sum = totalRow;
    if (sum != null) {
      b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var i = 0; i < columns.length; i++) {
        final v = i < sum.length ? sum[i] : null;
        final cell = _p(columns[i].text(v), bold: true, center: columns[i].center, right: columns[i].money, size: 22);
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>$cell</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');
    if (totalLine.isNotEmpty) b.write(_p(totalLine, italic: true, size: 22));
    if (closing.isNotEmpty) b.write(_p('', size: 8));
    for (final p in closing) {
      b.write(_para(p));
    }

    if (signers.isNotEmpty) {
      b.write(_p('', size: 12));
      b.write(_layoutTable(pageWidth, [
        if (recipients.isNotEmpty)
          _p('Nơi nhận:', bold: true, italic: true, size: 22) + [for (final r in recipients) _p(r, size: 20)].join(),
        for (var i = 0; i < signers.length; i++)
          (headerDate ? '' : (i == signers.length - 1 ? _p(placeDate, italic: true, center: true, size: 24) : _p('', size: 24))) +
              _p(signers[i].toUpperCase(), bold: true, center: true, size: 24) +
              _p(signNote, italic: true, center: true, size: 22) +
              (signerImage(i) == null
                  ? (signerName(i).isEmpty ? '' : _p('', size: 24) * 4)
                  : '${_p('', size: 12)}<w:p><w:pPr><w:jc w:val="center"/></w:pPr>${_docxSignature(signerImage(i)!, '$sigKey$i')}</w:p>') +
              (signerName(i).isEmpty ? '' : _p(signerName(i), bold: true, center: true, size: 26)),
      ]));
    }

    final (pw, ph) = portrait ? (11906, 16838) : (16838, 11906);
    b.write('<w:sectPr><w:pgSz w:w="$pw" w:h="$ph"${portrait ? '' : ' w:orient="landscape"'}/>'
        '<w:pgMar w:top="1000" w:right="$_marginRight" w:bottom="1000" w:left="$_marginLeft" w:header="500" w:footer="500" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Running text: justified, first line indented, [ExportParagraph.lead] in bold.
  static String _para(ExportParagraph p) {
    String rPr(bool bold) => '<w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/>'
        '${bold ? '<w:b/>' : ''}<w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr>';
    String run(String t, bool bold) => '<w:r>${rPr(bold)}<w:t xml:space="preserve">${_esc(t)}</w:t></w:r>';
    final layout = p.center ? '<w:jc w:val="center"/>' : '<w:ind w:firstLine="567"/><w:jc w:val="both"/>';
    final lead = p.lead;
    return '<w:p><w:pPr><w:spacing w:before="0" w:after="80"/>$layout${rPr(p.bold)}</w:pPr>'
        '${lead == null || lead.isEmpty ? '' : run('$lead ', true)}${run(p.text, p.bold)}</w:p>';
  }

  /// Borderless table, used for header and signature blocks: equal columns, or sized by [weights].
  static String _layoutTable(int pageWidth, List<String> cells, {List<int>? weights}) {
    final total = weights?.fold<int>(0, (s, x) => s + x) ?? cells.length;
    final widths = [for (var i = 0; i < cells.length; i++) (pageWidth * (weights?[i] ?? 1) / total).round()];
    final b = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="$pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/>'
        '<w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="nil"/>');
    }
    b.write('</w:tblBorders></w:tblPr><w:tblGrid>');
    for (final w in widths) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid><w:tr>');
    for (final (i, c) in cells.indexed) {
      b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/></w:tcPr>${c.isEmpty ? _p('') : c}</w:tc>');
    }
    b.write('</w:tr></w:tbl>');
    return b.toString();
  }

  /// One paragraph in Times New Roman; [size] in half-points.
  static String _p(String text,
      {bool bold = false,
      bool italic = false,
      bool center = false,
      bool right = false,
      bool underline = false,
      int size = 24}) {
    final rPr = '<w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/>'
        '${bold ? '<w:b/>' : ''}${italic ? '<w:i/>' : ''}${underline ? '<w:u w:val="single"/>' : ''}'
        '<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr>';
    final jc = center ? '<w:jc w:val="center"/>' : (right ? '<w:jc w:val="right"/>' : '');
    final pPr = '<w:pPr><w:spacing w:before="0" w:after="40"/>$jc$rPr</w:pPr>';
    final lines = text.split('\n');
    final runs = [
      for (var i = 0; i < lines.length; i++)
        '<w:r>$rPr${i > 0 ? '<w:br/>' : ''}<w:t xml:space="preserve">${_esc(lines[i])}</w:t></w:r>',
    ].join();
    return '<w:p>$pPr${text.isEmpty ? '' : runs}</w:p>';
  }
}

// ------------------------------------------------------------------ helpers

const _ssNs = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _wNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _relNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _odRel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _xdrNs = 'http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing';
const _aNs = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const _picNs = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const _wpNs = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';

const _rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs"><Relationship Id="rId1" Type="$_odRel/officeDocument" Target="%TARGET%"/></Relationships>';

const _xlsxContentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
    '</Types>';

const _xlsxContentTypesWithDrawing = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Default Extension="png" ContentType="image/png"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
    '<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>'
    '</Types>';

const _docxContentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Default Extension="png" ContentType="image/png"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '</Types>';

const _workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<workbook xmlns="$_ssNs" xmlns:r="$_odRel"><sheets><sheet name="Danh sach" sheetId="1" r:id="rId1"/></sheets></workbook>';

/// Keeps pictures people put in the sheet at 330 dpi when Excel saves it (220 by default, too coarse for
/// a portrait printed on a card).
const _pictureDpi = '<extLst><ext uri="{79F54976-1DA5-4618-B147-4CDE4B953A38}" '
    'xmlns:x14="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main"><x14:workbookPr defaultImageDpi="330"/></ext></extLst>';

const _workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs">'
    '<Relationship Id="rId1" Type="$_odRel/worksheet" Target="worksheets/sheet1.xml"/>'
    '<Relationship Id="rId2" Type="$_odRel/styles" Target="styles.xml"/>'
    '</Relationships>';

const _font = '<name val="Times New Roman"/><family val="1"/>';
const _thin = '<color auto="1"/>';
const _xlsxStyles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="$_ssNs">'
    '<fonts count="5">'
    '<font><sz val="12"/>$_font</font>'
    '<font><b/><sz val="12"/>$_font</font>'
    '<font><b/><sz val="15"/>$_font</font>'
    '<font><i/><sz val="12"/>$_font</font>'
    '<font><b/><i/><sz val="12"/>$_font</font>'
    '</fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFE8EEEB"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left style="thin">$_thin</left><right style="thin">$_thin</right><top style="thin">$_thin</top>'
    '<bottom style="thin">$_thin</bottom><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="11">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
    '<alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
    '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '<xf numFmtId="3" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
    '<xf numFmtId="3" fontId="1" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>'
    '<xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1">'
    '<alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
    '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';

/// Excel column letters: 0 → A, 25 → Z, 26 → AA.
String _colName(int i) {
  var n = i + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

final _invalidXml = RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]');

// Combining marks are composed, so Word and Excel print the letters as typed in precomposed form.
String _esc(String s) => composeVi(s)
    .replaceAll(_invalidXml, '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

// ------------------------------------------------------------------ zip

final List<int> _crcTable = List.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// ZIP archive with every entry stored (no compression). Values are text
/// (`String`, written as UTF-8) or bytes (`List<int>`). `%TARGET%` in a
/// `_rels/.rels` entry is replaced by the main part of the package.
Uint8List buildZip(Map<String, Object> files, [DateTime? at]) {
  final t = at ?? DateTime.now();
  final dosTime = (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2);
  final dosDate = ((t.year - 1980).clamp(0, 127) << 9) | (t.month << 5) | t.day;
  final main = files.keys.firstWhere((k) => k == 'word/document.xml' || k == 'xl/workbook.xml', orElse: () => '');

  final out = BytesBuilder();
  final central = BytesBuilder();
  var count = 0;
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  files.forEach((name, content) {
    final List<int> data = switch (content) {
      final String text => utf8.encode(name == '_rels/.rels' ? text.replaceAll('%TARGET%', main) : text),
      final List<int> bytes => bytes,
      _ => throw ArgumentError.value(content, name, 'String or List<int>'),
    };
    final nameBytes = utf8.encode(name);
    final crc = crc32(data);
    final offset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, 0x0800); // UTF-8 names
    u16(out, 0); // stored
    u16(out, dosTime);
    u16(out, dosDate);
    u32(out, crc);
    u32(out, data.length);
    u32(out, data.length);
    u16(out, nameBytes.length);
    u16(out, 0);
    out.add(nameBytes);
    out.add(data);

    u32(central, 0x02014b50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0x0800);
    u16(central, 0);
    u16(central, dosTime);
    u16(central, dosDate);
    u32(central, crc);
    u32(central, data.length);
    u32(central, data.length);
    u16(central, nameBytes.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, offset);
    central.add(nameBytes);
    count++;
  });

  final cdOffset = out.length;
  final cd = central.takeBytes();
  out.add(cd);
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, count);
  u16(out, count);
  u32(out, cd.length);
  u32(out, cdOffset);
  u16(out, 0);
  return out.takeBytes();
}
