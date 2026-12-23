import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

BeltExamEntry _entry(String id, String name, int year, {String club = 'c1'}) =>
    BeltExamEntry(id: id, examId: 'e1', clubId: club, fullName: name, birthYear: year, targetBelt: 'Đai vàng');

/// A grading sheet as the site exports it, filled in by the judges.
Uint8List _filled(List<List<Object?>> rows) => ExportTable(
      title: 'Danh sách thi đai CLB Mẫu ngày 15-03-2099',
      columns: [
        for (final c in const ['STT', 'Họ và tên', 'Năm sinh', 'Nơi sinh', 'Cấp đai thi', 'Kata', 'Waza', 'Kumite', 'Kihon', 'Thể lực', 'Ghi chú'])
          ExportColumn(c),
      ],
      rows: rows,
      signers: const ['Giám khảo 1', 'Giám khảo 2'],
      signersInSheet: true,
    ).toXlsx();

void main() {
  test('a judges\' note gives the result', () {
    expect(resultFromNote(''), ExamResult.passed);
    expect(resultFromNote('Đạt'), ExamResult.passed);
    expect(resultFromNote('Không đạt'), ExamResult.failed);
    expect(resultFromNote('khong dat'), ExamResult.failed);
    expect(resultFromNote('Ko đạt kumite'), ExamResult.failed);
    expect(resultFromNote('Rớt'), ExamResult.failed);
    expect(resultFromNote('Vắng'), ExamResult.failed);
    expect(resultFromNote('Thủ khoa đai vàng'), ExamResult.top, reason: '"vàng" is not "vắng"');
    expect(resultFromNote('THỦ KHOA'), ExamResult.top);
    expect(resultFromNote('Á khoa'), ExamResult.runnerUp);
    expect(resultFromNote('A khoa'), ExamResult.runnerUp);
    expect(resultFromNote('', graded: false), ExamResult.pending);
  });

  test('the site\'s grading sheet, filled in, is read back and placed on the candidates', () {
    final bytes = _filled([
      [1, 'Nguyễn Văn Một', 2015, 'Lâm Đồng', 'Đai vàng', 8, 7, 8, 7, 8, 'Thủ khoa'],
      [2, 'Trần Thị Hai', 2016, 'Lâm Đồng', 'Đai vàng', 6, 5, 6, 5, 6, ''],
      [3, 'Lê Văn Ba', 2014, 'Lâm Đồng', 'Đai cam', 3, 4, '', 3, 4, 'Không đạt'],
      [4, 'Phạm Văn Bốn', 2013, 'Lâm Đồng', 'Đai cam', '', '', '', '', '', ''],
      [5, 'Người Lạ', 2012, 'Lâm Đồng', 'Đai cam', 7, 7, 7, 7, 7, 'Á khoa'],
    ]);
    final rows = readGradingSheet(bytes)!;
    expect([for (final r in rows) r.name], ['Nguyễn Văn Một', 'Trần Thị Hai', 'Lê Văn Ba', 'Phạm Văn Bốn', 'Người Lạ']);
    expect([for (final r in rows) r.result],
        [ExamResult.top, ExamResult.passed, ExamResult.failed, ExamResult.pending, ExamResult.runnerUp]);
    expect(rows.first.row, 6);
    expect(rows.first.birthYear, 2015);

    final match = matchGradingRows(rows, [
      _entry('a', 'Nguyễn Văn Một', 2015),
      _entry('b', 'TRẦN THỊ HAI', 2016),
      _entry('c', 'Le Van Ba', 2014),
      _entry('d', 'Phạm Văn Bốn', 2013),
      _entry('e', 'Đỗ Văn Năm', 2011),
    ]);
    expect(match.results, {'a': ExamResult.top, 'b': ExamResult.passed, 'c': ExamResult.failed, 'd': ExamResult.pending});
    expect([for (final r in match.unknown) r.name], ['Người Lạ']);
    expect([for (final e in match.missing) e.id], ['e']);
    expect(match.doubtful, isEmpty);
  });

  test('namesakes go by birth year, then club; a row that fits two candidates is left to check', () {
    final rows = [
      const GradingRow(row: 6, name: 'Nguyễn An', birthYear: 2015, result: ExamResult.passed),
      const GradingRow(row: 7, name: 'Nguyễn An', birthYear: 2016, club: 'CLB Hai', result: ExamResult.failed),
      const GradingRow(row: 8, name: 'Nguyễn An', birthYear: 2016, result: ExamResult.passed),
      const GradingRow(row: 9, name: 'Nguyễn An', birthYear: 2010, result: ExamResult.passed),
    ];
    final match = matchGradingRows(rows, [
      _entry('a', 'Nguyễn An', 2015),
      _entry('b', 'Nguyễn An', 2016, club: 'c1'),
      _entry('c', 'Nguyễn An', 2016, club: 'c2'),
    ], clubName: (id) => id == 'c2' ? 'CLB Hai' : 'CLB Một');
    expect(match.results, {'a': ExamResult.passed, 'c': ExamResult.failed});
    // row 8 fits b and c; row 9's year is nobody's, so it falls back to all three namesakes
    expect([for (final r in match.doubtful) r.row], [8, 9]);
  });

  test('a club\'s own form saved by Excel (shared strings, title on row 1) reads too', () {
    String cell(String ref, int i) => '<c r="$ref" t="s"><v>$i</v></c>';
    final strings = ['DANH SÁCH THI ĐAI CLB QUANG TRUNG', 'STT', 'HỌ VÀ TÊN', 'NĂM SINH', 'CẤP ĐAI THI', 'KATA', 'GHI CHÚ', 'Võ Sinh Một', 'Đai Vàng', 'Thủ khoa', 'Võ Sinh Hai', 'GIÁM KHẢO 1'];
    final sheet = '<worksheet><sheetData>'
        '<row r="1">${cell('A1', 0)}</row>'
        '<row r="2">${cell('A2', 1)}${cell('B2', 2)}${cell('C2', 3)}${cell('D2', 4)}${cell('E2', 5)}${cell('F2', 6)}</row>'
        '<row r="3"><c r="A3"><v>1</v></c>${cell('B3', 7)}<c r="C3"><v>2019</v></c>${cell('D3', 8)}<c r="E3"><v>8.5</v></c>${cell('F3', 9)}</row>'
        '<row r="4"><c r="A4"><v>2</v></c>${cell('B4', 10)}<c r="C4"><v>2018</v></c>${cell('D4', 8)}<c r="E4"><v>7</v></c></row>'
        '<row r="6">${cell('B6', 11)}</row>'
        '</sheetData></worksheet>';
    final shared = '<sst>${[for (final s in strings) '<si><t>$s</t></si>'].join()}</sst>';
    final zip = Archive()
      ..add(ArchiveFile.bytes('xl/workbook.xml', utf8.encode('<workbook><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>')))
      ..add(ArchiveFile.bytes('xl/_rels/workbook.xml.rels', utf8.encode('<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>')))
      ..add(ArchiveFile.bytes('xl/worksheets/sheet1.xml', utf8.encode(sheet)))
      ..add(ArchiveFile.bytes('xl/sharedStrings.xml', utf8.encode(shared)));
    final rows = readGradingSheet(Uint8List.fromList(ZipEncoder().encode(zip)))!;
    expect([for (final r in rows) (r.name, r.birthYear, r.result)], [
      ('Võ Sinh Một', 2019, ExamResult.top),
      ('Võ Sinh Hai', 2018, ExamResult.passed),
    ]);
  });

  test('a file that is not an Excel workbook, or has no heading, gives null', () {
    expect(readGradingSheet(Uint8List.fromList(utf8.encode('not a zip'))), isNull);
    final noHeading = ExportTable(title: 'Khác', columns: const [ExportColumn('Tên CLB')], rows: const [['A']]).toXlsx();
    expect(readGradingSheet(noHeading), isNull);
  });
}
