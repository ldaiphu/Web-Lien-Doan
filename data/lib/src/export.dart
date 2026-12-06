/// Office exports without third-party packages: a stored (uncompressed) ZIP
/// writer plus minimal SpreadsheetML (.xlsx) and WordprocessingML (.docx) parts.
library;

import 'dart:convert';
import 'dart:typed_data';

const String kXlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const String kDocxMime = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

class ExportColumn {
  final String title;

  /// Approximate width in characters (Excel) — also the relative width in Word.
  final double width;
  final bool center;

  const ExportColumn(this.title, {this.width = 16, this.center = false});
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

  /// Signature boxes under the table (Word only), e.g. "Huấn luyện viên".
  final List<String> signers;
  final DateTime createdAt;

  ExportTable({
    this.issuer = const ['LIÊN ĐOÀN KARATE LÂM ĐỒNG'],
    required this.title,
    this.subtitle,
    required this.columns,
    required this.rows,
    this.signers = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Uint8List toXlsx() => buildZip({
        '[Content_Types].xml': _xlsxContentTypes,
        '_rels/.rels': _rootRels,
        'xl/workbook.xml': _workbook,
        'xl/_rels/workbook.xml.rels': _workbookRels,
        'xl/styles.xml': _xlsxStyles,
        'xl/worksheets/sheet1.xml': _sheet(),
      }, createdAt);

  Uint8List toDocx() => buildZip({
        '[Content_Types].xml': _docxContentTypes,
        '_rels/.rels': _rootRels,
        'word/document.xml': _document(),
      }, createdAt);

  // ---------------------------------------------------------------- xlsx

  String _sheet() {
    final last = _colName(columns.length - 1);
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<worksheet xmlns="$_ssNs">');
    const headerRow = 5;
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
    for (var r = 0; r < rows.length; r++) {
      final n = headerRow + 1 + r;
      b.write('<row r="$n">');
      for (var i = 0; i < columns.length; i++) {
        final v = i < rows[r].length ? rows[r][i] : null;
        final ref = '${_colName(i)}$n';
        final style = columns[i].center ? _sCenter : _sCell;
        if (v is num) {
          b.write('<c r="$ref" s="$style"><v>$v</v></c>');
        } else {
          b.write('<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${_esc('${v ?? ''}')}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData><mergeCells count="3">'
        '<mergeCell ref="A1:${last}1"/><mergeCell ref="A2:${last}2"/><mergeCell ref="A3:${last}3"/></mergeCells>'
        '<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/>'
        '<pageSetup paperSize="9" orientation="landscape" fitToHeight="0"/>'
        '</worksheet>');
    return b.toString();
  }

  static const _sTitle = 1, _sHeader = 2, _sCell = 3, _sCenter = 4, _sItalic = 5, _sBold = 6;

  // ---------------------------------------------------------------- docx

  /// Usable width of a landscape A4 page with 1.6 cm side margins, in twips.
  static const _pageWidth = 16838 - 2 * 900;

  String _document() {
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document xmlns:w="$_wNs"><w:body>');

    // Administrative header: issuer on the left, national motto on the right.
    b.write(_layoutTable([
      [
        for (var i = 0; i < issuer.length; i++) _p(issuer[i], bold: i == issuer.length - 1, center: true, size: 24),
      ].join(),
      _p('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', bold: true, center: true, size: 24) +
          _p('Độc lập – Tự do – Hạnh phúc', bold: true, center: true, size: 26, underline: true),
    ]));
    b.write(_p('', size: 12));
    b.write(_p(title.toUpperCase(), bold: true, center: true, size: 30));
    if (subtitle != null && subtitle!.isNotEmpty) b.write(_p(subtitle!, italic: true, center: true, size: 24));
    b.write(_p('', size: 12));

    final total = columns.fold<double>(0, (s, c) => s + c.width);
    final widths = [for (final c in columns) (c.width / total * _pageWidth).round()];
    b.write('<w:tbl><w:tblPr><w:tblW w:w="$_pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblBorders>');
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
    for (final row in rows) {
      b.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var i = 0; i < columns.length; i++) {
        final v = i < row.length ? row[i] : null;
        b.write('<w:tc><w:tcPr><w:tcW w:w="${widths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
            '${_p('${v ?? ''}', center: columns[i].center, size: 22)}</w:tc>');
      }
      b.write('</w:tr>');
    }
    b.write('</w:tbl>');
    b.write(_p('Tổng cộng: ${rows.length} người.', italic: true, size: 22));

    if (signers.isNotEmpty) {
      b.write(_p('', size: 12));
      final date = 'Lâm Đồng, ngày ..... tháng ..... năm ${createdAt.year}';
      b.write(_layoutTable([
        for (var i = 0; i < signers.length; i++)
          (i == signers.length - 1 ? _p(date, italic: true, center: true, size: 24) : _p('', size: 24)) +
              _p(signers[i].toUpperCase(), bold: true, center: true, size: 24) +
              _p('(Ký, ghi rõ họ tên)', italic: true, center: true, size: 22),
      ]));
    }

    b.write('<w:sectPr><w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/>'
        '<w:pgMar w:top="1000" w:right="900" w:bottom="1000" w:left="900" w:header="500" w:footer="500" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Borderless table with equal columns, used for header and signature blocks.
  static String _layoutTable(List<String> cells) {
    final w = (_pageWidth / cells.length).round();
    final b = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="$_pageWidth" w:type="dxa"/><w:tblLayout w:type="fixed"/>'
        '<w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      b.write('<w:$side w:val="nil"/>');
    }
    b.write('</w:tblBorders></w:tblPr><w:tblGrid>');
    for (var i = 0; i < cells.length; i++) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid><w:tr>');
    for (final c in cells) {
      b.write('<w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/></w:tcPr>${c.isEmpty ? _p('') : c}</w:tc>');
    }
    b.write('</w:tr></w:tbl>');
    return b.toString();
  }

  /// One paragraph in Times New Roman; [size] in half-points.
  static String _p(String text,
      {bool bold = false, bool italic = false, bool center = false, bool underline = false, int size = 24}) {
    final rPr = '<w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/>'
        '${bold ? '<w:b/>' : ''}${italic ? '<w:i/>' : ''}${underline ? '<w:u w:val="single"/>' : ''}'
        '<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr>';
    final pPr = '<w:pPr><w:spacing w:before="0" w:after="40"/>${center ? '<w:jc w:val="center"/>' : ''}$rPr</w:pPr>';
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

const _docxContentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '</Types>';

const _workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<workbook xmlns="$_ssNs" xmlns:r="$_odRel"><sheets><sheet name="Danh sach" sheetId="1" r:id="rId1"/></sheets></workbook>';

const _workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="$_relNs">'
    '<Relationship Id="rId1" Type="$_odRel/worksheet" Target="worksheets/sheet1.xml"/>'
    '<Relationship Id="rId2" Type="$_odRel/styles" Target="styles.xml"/>'
    '</Relationships>';

const _font = '<name val="Times New Roman"/><family val="1"/>';
const _thin = '<color auto="1"/>';
const _xlsxStyles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="$_ssNs">'
    '<fonts count="4">'
    '<font><sz val="12"/>$_font</font>'
    '<font><b/><sz val="12"/>$_font</font>'
    '<font><b/><sz val="15"/>$_font</font>'
    '<font><i/><sz val="12"/>$_font</font>'
    '</fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFE8EEEB"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left style="thin">$_thin</left><right style="thin">$_thin</right><top style="thin">$_thin</top>'
    '<bottom style="thin">$_thin</bottom><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="7">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
    '<alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
    '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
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

String _esc(String s) => s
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

/// ZIP archive with every entry stored (no compression). `%TARGET%` in a
/// `_rels/.rels` entry is replaced by the main part of the package.
Uint8List buildZip(Map<String, String> files, [DateTime? at]) {
  final t = at ?? DateTime.now();
  final dosTime = (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2);
  final dosDate = ((t.year - 1980).clamp(0, 127) << 9) | (t.month << 5) | t.day;
  final main = files.keys.firstWhere((k) => k == 'word/document.xml' || k == 'xl/workbook.xml', orElse: () => '');

  final out = BytesBuilder();
  final central = BytesBuilder();
  var count = 0;
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  files.forEach((name, text) {
    final data = utf8.encode(name == '_rels/.rels' ? text.replaceAll('%TARGET%', main) : text);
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
