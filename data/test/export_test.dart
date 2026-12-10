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

  test('writes sample files when EXPORT_DIR is set (manual check in Word/Excel)', () async {
    final dir = Platform.environment['EXPORT_DIR'];
    if (dir == null) return;
    File('$dir/sample.xlsx').writeAsBytesSync(sample(qr: true).toXlsx());
    File('$dir/sample.docx').writeAsBytesSync(sample(qr: true).toDocx());
    File('$dir/sample.pdf').writeAsBytesSync(await sample(qr: true).toPdf(fonts()));
    File('$dir/merged.xlsx').writeAsBytesSync(merged().toXlsx());
    File('$dir/merged.docx').writeAsBytesSync(merged().toDocx());
    File('$dir/merged.pdf').writeAsBytesSync(await merged().toPdf(fonts()));
  });
}
