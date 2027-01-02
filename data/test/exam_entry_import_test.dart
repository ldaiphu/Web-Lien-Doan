import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sheet with [columns] and [rows], as Excel would save it.
Uint8List _sheet(List<String> columns, List<List<Object?>> rows) => ExportTable(
      title: 'Danh sách đăng ký thi thăng đai',
      columns: [for (final c in columns) ExportColumn(c)],
      rows: rows,
    ).toXlsx();

void main() {
  test('exam levels are read as people type them', () {
    expect(examLevelFromText('Đai vàng'), 'Đai vàng');
    expect(examLevelFromText('xanh la'), 'Đai xanh lá');
    expect(examLevelFromText('Đai đen'), 'Huyền đai Nhất đẳng');
    expect(examLevelFromText('1 đẳng'), 'Huyền đai Nhất đẳng');
    expect(examLevelFromText('KIỂM TRA ĐAI ĐỎ'), 'Kiểm tra đai đỏ');
    expect(examLevelFromText('kt nâu lần 2'), 'Kiểm tra đai nâu lần 2');
    expect(examLevelFromText('Đai trắng'), isNull, reason: 'no exam leads to the white belt');
    expect(examLevelFromText(''), isNull);
  });

  test('a club\'s list is read: profiles linked, problems named, nothing added twice', () {
    final bytes = _sheet(kExamEntryImportColumns, [
      [1, 'Nguyễn Văn Mẫu', 2014, 'nam', 'Đai trắng', 'vàng'],
      [2, 'Trần Thị Mẫu', '05/06/2013', '', '', 'Đai cam'],
      [3, 'Lê Văn Mẫu', '', 'Nam', '', 'Đai vàng'],
      [4, 'Phạm Văn Mẫu', 2012, 'Nam', 'Đai xanh lá', 'Đai cam'],
      [5, 'Đỗ Thị Mẫu', 2011, 'Nữ', '', 'đai bạc'],
      [6, 'nguyễn văn  MẪU', 2014, 'Nam', '', 'Đai vàng'],
      [7, 'Võ Văn Mẫu', 2010, 'Nam', '', 'Đai đỏ'],
    ]);
    final profiles = [
      const Athlete(id: 'a-tran', clubId: 'c', fullName: 'Trần Thị Mẫu', birthYear: 2013, gender: 'Nữ', beltRank: 'Đai vàng'),
    ];
    final existing = [
      const BeltExamEntry(examId: 'e', clubId: 'c', fullName: 'Võ Văn Mẫu', birthYear: 2010, targetBelt: 'Đai đỏ'),
    ];
    final rows = readExamEntrySheet(bytes, profiles: profiles, existing: existing)!;
    expect(rows, hasLength(7));
    final [a, b, c, d, e, f, g] = rows;
    expect((a.ok, a.gender, a.currentBelt, a.targetBelt, a.athleteId), (true, 'Nam', 'Đai trắng', 'Đai vàng', null));
    expect((b.ok, b.birthYear, b.gender, b.currentBelt, b.athleteId), (true, 2013, 'Nữ', 'Đai vàng', 'a-tran'),
        reason: 'a birth date gives the year, and the profile fills in the gender and belt');
    expect(b.notes, hasLength(2));
    expect(c.error, 'Thiếu năm sinh.');
    expect(d.error, contains('không cao hơn'));
    expect(e.error, contains('Không đọc được cấp đai thi'));
    expect(f.error, 'Trùng với một dòng phía trên.', reason: 'accents, case and spaces are ignored');
    expect(g.error, 'Đã có trong danh sách dự thi.');
    final entry = b.toEntry('e', 'c');
    expect((entry.examId, entry.clubId, entry.athleteId, entry.targetBelt), ('e', 'c', 'a-tran', 'Đai cam'));
  });

  test('a file without the headings is refused', () {
    expect(readExamEntrySheet(_sheet(['Tên', 'Lớp'], [['A', '1']])), isNull);
    expect(readExamEntrySheet(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
