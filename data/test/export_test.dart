import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads the stored entries back out of a ZIP built by [buildZip].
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
    files[name] = utf8.decode(data);
    o = start + size;
  }
  expect(u32(o), 0x02014b50, reason: 'central directory follows the entries');
  return files;
}

ExportTable sample() => ExportTable(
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
      createdAt: DateTime(2026, 12, 6, 10, 30),
    );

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

  test('writes sample files when EXPORT_DIR is set (manual check in Word/Excel)', () {
    final dir = Platform.environment['EXPORT_DIR'];
    if (dir == null) return;
    File('$dir/sample.xlsx').writeAsBytesSync(sample().toXlsx());
    File('$dir/sample.docx').writeAsBytesSync(sample().toDocx());
  });
}
