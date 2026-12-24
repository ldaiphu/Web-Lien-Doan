import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads the stored entries back out of a ZIP built by [buildZip] (PNG entries as latin1).
Map<String, String> unzip(List<int> bytes) {
  int u16(int o) => bytes[o] | (bytes[o + 1] << 8);
  int u32(int o) => u16(o) | (u16(o + 2) << 16);
  final files = <String, String>{};
  var o = 0;
  while (u32(o) == 0x04034b50) {
    final size = u32(o + 18);
    final nameLen = u16(o + 26);
    final name = utf8.decode(bytes.sublist(o + 30, o + 30 + nameLen));
    final start = o + 30 + nameLen + u16(o + 28);
    final data = bytes.sublist(start, start + size);
    expect(crc32(data), u32(o + 14), reason: 'crc of $name');
    files[name] = name.endsWith('.png') ? latin1.decode(data) : utf8.decode(data);
    o = start + size;
  }
  expect(u32(o), 0x02014b50, reason: 'central directory follows the entries');
  return files;
}

ExportTable sample({bool qr = false}) => ExportTable(
      issuer: const ['LIÊN ĐOÀN KARATE LÂM ĐỒNG', 'CLB Đà Lạt'],
      title: 'Danh sách võ sinh',
      subtitle: 'Xuất ngày 06/12/2026',
      columns: const [
        ExportColumn('STT', width: 6, center: true),
        ExportColumn('Họ và tên', width: 28),
        ExportColumn('Năm sinh', width: 10, center: true),
      ],
      rows: const [
        [1, 'Nguyễn Văn A & <B>', 2008],
        [2, 'Trần Thị "C"', null],
      ],
      signers: const ['Người lập biểu', 'Huấn luyện viên'],
      qrLinks: qr ? const ['https://karatelamdong.pages.dev/xac-nhan/AB12CD34EF56', null] : null,
      createdAt: DateTime(2026, 12, 6, 10, 30),
    );

ExportFonts fonts() {
  ByteData load(String name) => ByteData.sublistView(File('../ui_kit/assets/fonts/$name').readAsBytesSync());
  return ExportFonts(regular: load('be_vietnam_pro_regular.ttf'), bold: load('be_vietnam_pro_bold.ttf'));
}

void main() {
  test('a book prints each part from a new page, or on its own sheet', () async {
    ExportTable part(String unit, String sheet) => ExportTable(
          title: 'Danh sách cân ký',
          subtitle: unit,
          columns: const [ExportColumn('STT', width: 6), ExportColumn('Họ và tên', width: 28)],
          rows: [
            [1, 'Võ Sinh của $unit'],
          ],
          signers: const ['Đại diện đơn vị', 'Tổ kiểm tra'],
          sheetName: sheet,
          createdAt: DateTime(2026, 12, 23),
        );
    final book = ExportTable(
      title: 'Danh sách cân ký (từng đơn vị)',
      columns: const [ExportColumn('')],
      rows: const [],
      parts: [part('CLB Mẫu A', '1. CLB Mẫu A'), part('CLB Mẫu B', '2. CLB Mẫu B: [x]')],
      createdAt: DateTime(2026, 12, 23),
    );
    expect(book.isEmpty, isFalse);
    expect(ExportTable(title: 'x', columns: const [ExportColumn('')], rows: const [], parts: [ExportTable(title: 'y', columns: const [ExportColumn('')], rows: const [])]).isEmpty, isTrue);

    final xlsx = unzip(book.toXlsx());
    expect(xlsx.keys, containsAll(['xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml']));
    // sheet names lose the characters Excel refuses
    expect(xlsx['xl/workbook.xml'], allOf(contains('name="1. CLB Mẫu A"'), contains('name="2. CLB Mẫu B   x"')));
    expect(xlsx['xl/_rels/workbook.xml.rels'], contains('Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"'));
    expect(xlsx['xl/worksheets/sheet2.xml'], contains('Võ Sinh của CLB Mẫu B'));

    final doc = unzip(book.toDocx())['word/document.xml']!;
    expect(doc.indexOf('Võ Sinh của CLB Mẫu A'), lessThan(doc.indexOf('<w:br w:type="page"/>')));
    expect(doc.indexOf('<w:br w:type="page"/>'), lessThan(doc.indexOf('Võ Sinh của CLB Mẫu B')));
    expect('ĐẠI DIỆN ĐƠN VỊ'.allMatches(doc).length, 2, reason: 'each copy has its signatures');
    expect('<w:sectPr'.allMatches(doc).length, 1);

    final html = book.toHtml();
    expect('<body>'.allMatches(html).length, 1);
    expect(html, allOf(contains('Võ Sinh của CLB Mẫu A'), contains('page-break-before:always'), contains('Võ Sinh của CLB Mẫu B')));

    final pdf = await book.toPdf(fonts());
    final one = await part('CLB Mẫu A', 'a').toPdf(fonts());
    expect(pdf.length, greaterThan(one.length));
  });

  test('crc32 matches the reference value', () {
    expect(crc32(utf8.encode('123456789')), 0xCBF43926);
  });

  test('xlsx contains the workbook parts with escaped Vietnamese text', () {
    final files = unzip(sample().toXlsx());
    expect(files.keys, containsAll(['[Content_Types].xml', '_rels/.rels', 'xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet1.xml']));
    expect(files['_rels/.rels'], contains('Target="xl/workbook.xml"'));
    final sheet = files['xl/worksheets/sheet1.xml']!;
    expect(sheet, contains('DANH SÁCH VÕ SINH'));
    expect(sheet, contains('Nguyễn Văn A &amp; &lt;B&gt;'));
    expect(sheet, contains('<c r="C6" s="4"><v>2008</v></c>'));
    expect(sheet, contains('<mergeCell ref="A1:C1"/>'));
  });

  test('signers print under the table in the sheet only when asked', () {
    ExportTable table({required bool inSheet}) => ExportTable(
          title: 'Danh sách thi đai',
          columns: [for (final c in const ['STT', 'Họ và tên', 'Năm sinh', 'Kata', 'Kumite', 'Ghi chú']) ExportColumn(c)],
          rows: const [
            [1, 'Võ Sinh Một', 2015, '', '', ''],
            [2, 'Võ Sinh Hai', 2016, '', '', ''],
          ],
          signers: const ['Giám khảo 1', 'Giám khảo 2'],
          signersInSheet: inSheet,
        );
    final sheet = unzip(table(inSheet: true).toXlsx())['xl/worksheets/sheet1.xml']!;
    // header on row 5, two rows, one empty row, then the judges under the 2nd and the 3rd-from-last column
    expect(sheet, contains('<c r="B9" s="6" t="inlineStr"><is><t xml:space="preserve">GIÁM KHẢO 1</t></is></c>'));
    expect(sheet, contains('<c r="D9" s="6" t="inlineStr"><is><t xml:space="preserve">GIÁM KHẢO 2</t></is></c>'));
    expect(unzip(table(inSheet: false).toXlsx())['xl/worksheets/sheet1.xml'], isNot(contains('GIÁM KHẢO')));
  });

  test('Word and Excel get letters typed with combining marks as single letters', () {
    final t = ExportTable(
      title: 'Kata ca\u0301 nhân nư\u0303',
      columns: const [ExportColumn('Họ và tên')],
      rows: const [
        ['Phu\u031Bo\u031Bng Thi\u0323 Nguye\u0302\u0303n'],
      ],
    );
    final sheet = unzip(t.toXlsx())['xl/worksheets/sheet1.xml']!;
    final doc = unzip(t.toDocx())['word/document.xml']!;
    for (final xml in [sheet, doc]) {
      expect(xml, contains('Phương Thị Nguyễn'));
      expect(xml, contains('KATA CÁ NHÂN NỮ'));
      expect(xml.runes.any((r) => r >= 0x300 && r <= 0x36F), isFalse);
    }
  });

  test('docx has a bordered table and signature boxes', () {
    final files = unzip(sample().toDocx());
    expect(files['_rels/.rels'], contains('Target="word/document.xml"'));
    final doc = files['word/document.xml']!;
    expect(doc, contains('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM'));
    expect(doc, contains('Trần Thị &quot;C&quot;'));
    expect(doc, contains('HUẤN LUYỆN VIÊN'));
    expect(doc, contains('w:orient="landscape"'));
  });

  test('qr png is a valid PNG', () {
    final png = qrPng('https://example.com/xac-nhan/ABC');
    expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  test('xlsx and docx embed one QR picture per linked row', () {
    final x = unzip(sample(qr: true).toXlsx());
    expect(x.keys, containsAll(['xl/drawings/drawing1.xml', 'xl/media/qr1.png', 'xl/worksheets/_rels/sheet1.xml.rels']));
    expect(x.keys.where((k) => k.endsWith('.png')), hasLength(1));
    expect(x['xl/worksheets/sheet1.xml'], contains('<drawing r:id="rId1"/>'));
    expect(x['xl/worksheets/sheet1.xml'], contains('Mã QR xác nhận'));
    expect(x['xl/drawings/drawing1.xml'], contains('<xdr:col>3</xdr:col>'));
    expect(x['[Content_Types].xml'], contains('drawing+xml'));

    final d = unzip(sample(qr: true).toDocx());
    expect(d.keys, containsAll(['word/media/qr1.png', 'word/_rels/document.xml.rels']));
    expect(d['word/document.xml'], contains('r:embed="rId1"'));
    expect(unzip(sample().toDocx()).keys, isNot(contains('word/_rels/document.xml.rels')));
  });

  test('html previews escape text and embed QR images', () {
    final page = sample(qr: true).toHtml();
    expect(page, contains('Nguyễn Văn A &amp; &lt;B&gt;'));
    expect(page, contains('data:image/png;base64,'));
    expect(page, contains('HUẤN LUYỆN VIÊN'));
    final grid = sample().toHtml(sheet: true);
    expect(grid, contains('<td class="n">6</td>'));
    expect(grid, isNot(contains('data:image/png')));
  });

  test('pdf renders with Vietnamese fonts', () async {
    final pdf = await sample(qr: true).toPdf(fonts());
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    expect(pdf.length, greaterThan(5000));
  });

  ExportTable merged() => ExportTable(
        title: 'Danh sách cán bộ đơn vị',
        columns: const [
          ExportColumn('STT', width: 6, center: true),
          ExportColumn('Đơn vị', width: 28),
          ExportColumn('Họ và tên', width: 26),
        ],
        rows: const [
          [1, 'CLB Đà Lạt', 'Trưởng đoàn A'],
          [1, 'CLB Đà Lạt', 'HLV B'],
          [1, 'CLB Đà Lạt', 'Săn sóc viên C'],
          [2, 'CLB Bảo Lộc', 'Chưa đăng ký cán bộ'],
          [3, 'CLB Di Linh', 'HLV D'],
          [3, 'CLB Di Linh', 'HLV E'],
        ],
        mergeColumns: const {0, 1},
      );

  test('merged columns: a unit spans the rows of its officials in every format', () async {
    final t = merged();
    expect([for (var r = 0; r < 6; r++) t.spanAt(r, 1)], [3, 0, 0, 1, 2, 0]);
    expect(t.spanAt(1, 2), 1); // other columns stay plain

    final sheet = unzip(t.toXlsx())['xl/worksheets/sheet1.xml']!;
    expect(sheet, contains('<mergeCells count="7">'));
    for (final ref in ['A6:A8', 'B6:B8', 'A10:A11', 'B10:B11']) {
      expect(sheet, contains('<mergeCell ref="$ref"/>'));
    }
    expect(sheet, isNot(contains('A9:A9')));
    // the covered cells stay, empty, so the merged area keeps its borders
    expect(sheet, contains('<c r="B7" s="3" t="inlineStr"><is><t xml:space="preserve"></t></is></c>'));

    final doc = unzip(t.toDocx())['word/document.xml']!;
    expect('w:vMerge w:val="restart"'.allMatches(doc).length, 4);
    expect('<w:vMerge/>'.allMatches(doc).length, 6);

    for (final html in [t.toHtml(), t.toHtml(sheet: true)]) {
      expect('rowspan="3"'.allMatches(html).length, 2);
      expect('rowspan="2"'.allMatches(html).length, 2);
      expect('CLB Đà Lạt'.allMatches(html).length, 1);
    }

    final pdf = await t.toPdf(fonts());
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
  });

  test('row groups: a team merges only over its own members; individual rows never merge', () async {
    final t = ExportTable(
      title: 'Danh sách vận động viên',
      columns: const [
        ExportColumn('STT', width: 6, center: true),
        ExportColumn('Họ và tên', width: 26),
        ExportColumn('Nội dung thi đấu', width: 30),
        ExportColumn('Đội', width: 8, center: true),
      ],
      rows: const [
        [1, 'A', 'Kata cá nhân nam', ''],
        [2, 'B', 'Kata cá nhân nam', ''], // same category, but individual: stays apart
        [3, 'C', 'Kata đồng đội nam', 'Đội 1'],
        [4, 'D', 'Kata đồng đội nam', 'Đội 1'],
        [5, 'E', 'Kata đồng đội nam', 'Đội 2'],
        [6, 'F', 'Kata đồng đội nam', 'Đội 2'],
      ],
      mergeColumns: const {2, 3},
      rowGroups: const [null, null, 'team1', 'team1', 'team2', 'team2'],
    );
    expect([for (var r = 0; r < 6; r++) t.spanAt(r, 2)], [1, 1, 2, 0, 2, 0]);
    expect([for (var r = 0; r < 6; r++) t.spanAt(r, 3)], [1, 1, 2, 0, 2, 0]);
    final sheet = unzip(t.toXlsx())['xl/worksheets/sheet1.xml']!;
    for (final ref in ['C8:C9', 'D8:D9', 'C10:C11', 'D10:D11']) {
      expect(sheet, contains('<mergeCell ref="$ref"/>'));
    }
    expect(sheet, isNot(contains('C6:C7')));
    expect(String.fromCharCodes((await t.toPdf(fonts())).sublist(0, 5)), '%PDF-');

    // without groups, empty cells never merge
    final plain = ExportTable(
      title: 'x',
      columns: const [ExportColumn('Đội', width: 8)],
      rows: const [[''], [''], ['Đội 1'], ['Đội 1']],
      mergeColumns: const {0},
    );
    expect([for (var r = 0; r < 4; r++) plain.spanAt(r, 0)], [1, 1, 2, 0]);
  });

  ExportTable decision() => ExportTable(
        issuerNote: 'Số: ………/QĐ',
        headerDate: true,
        title: 'Quyết định',
        subtitle: 'Về việc công nhận kết quả kỳ thi thăng đai quý I',
        preamble: const [
          ExportParagraph('CHỦ TỊCH LIÊN ĐOÀN', bold: true, center: true),
          ExportParagraph('Căn cứ Điều lệ;'),
          ExportParagraph('Công nhận kết quả cho 2 võ sinh <đạt>.', lead: 'Điều 1.'),
        ],
        columns: const [ExportColumn('STT', width: 6, center: true), ExportColumn('Họ và tên', width: 26)],
        rows: const [
          [1, 'Nguyễn Văn An'],
          [2, 'Trần Thị Bình'],
        ],
        summary: 'Tổng cộng: 2 võ sinh được công nhận.',
        closing: const [ExportParagraph('Quyết định có hiệu lực kể từ ngày ký.', lead: 'Điều 3.')],
        recipients: const ['- Như Điều 3;', '- Lưu: VT.'],
        signers: const ['Chủ tịch'],
        signerNames: const ['Người Ký Mẫu'],
        signNote: '(Ký tên, đóng dấu)',
        portrait: true,
        createdAt: DateTime(2099, 3, 1),
      );

  test('a decision: number, date under the motto, running text, recipients and the signer, on A4 portrait', () async {
    final t = decision();
    final doc = unzip(t.toDocx())['word/document.xml']!;
    expect(doc, contains('<w:pgSz w:w="11906" w:h="16838"/>'));
    expect(doc, isNot(contains('w:orient="landscape"')));
    expect(doc, contains('w:left="1701"'));
    expect(doc, contains('<w:tblW w:w="${11906 - 1701 - 1134}" w:type="dxa"/>'));
    expect(doc, contains('Số: ………/QĐ'));
    expect(doc, contains('Lâm Đồng, ngày ..... tháng ..... năm 2099'));
    expect('Lâm Đồng, ngày'.allMatches(doc).length, 1); // under the motto only
    expect(doc, contains('<w:t xml:space="preserve">Điều 1. </w:t>'));
    expect(doc, contains('võ sinh &lt;đạt&gt;.'));
    expect(doc, contains('<w:ind w:firstLine="567"/><w:jc w:val="both"/>'));
    expect(doc.indexOf('Căn cứ Điều lệ'), lessThan(doc.indexOf('Nguyễn Văn An')));
    expect(doc.indexOf('Điều 3.'), greaterThan(doc.indexOf('Trần Thị Bình')));
    for (final s in ['Nơi nhận:', '- Như Điều 3;', '(Ký tên, đóng dấu)', 'Người Ký Mẫu', 'CHỦ TỊCH']) {
      expect(doc, contains(s));
    }

    final page = t.toHtml();
    expect(page, contains('size:A4 portrait'));
    expect(page, contains('<p class="pa"><b>Điều 1.</b> Công nhận kết quả cho 2 võ sinh &lt;đạt&gt;.</p>'));
    expect(page, contains('Nơi nhận:'));
    expect(page, contains('<div class="nm">Người Ký Mẫu</div>'));
    expect('Lâm Đồng, ngày'.allMatches(page).length, 1);

    final pdf = await t.toPdf(fonts());
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');

    // An ordinary list keeps its landscape page and the date above the last signature.
    final list = unzip(sample().toDocx())['word/document.xml']!;
    expect(list, contains('<w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/>'));
    expect(list, contains('(Ký, ghi rõ họ tên)'));
    expect(list, isNot(contains('Nơi nhận')));
  });

  test('writes sample files when EXPORT_DIR is set (manual check in Word/Excel)', () async {
    final dir = Platform.environment['EXPORT_DIR'];
    if (dir == null) return;
    File('$dir/sample.xlsx').writeAsBytesSync(sample(qr: true).toXlsx());
    File('$dir/sample.docx').writeAsBytesSync(sample(qr: true).toDocx());
    File('$dir/sample.pdf').writeAsBytesSync(await sample(qr: true).toPdf(fonts()));
    File('$dir/merged.xlsx').writeAsBytesSync(merged().toXlsx());
    File('$dir/merged.docx').writeAsBytesSync(merged().toDocx());
    File('$dir/merged.pdf').writeAsBytesSync(await merged().toPdf(fonts()));
    File('$dir/decision.docx').writeAsBytesSync(decision().toDocx());
    File('$dir/decision.pdf').writeAsBytesSync(await decision().toPdf(fonts()));
    File('$dir/decision.html').writeAsStringSync(decision().toHtml());
  });
}
