import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sheet with [columns] and [rows], as Excel would save it.
Uint8List _sheet(List<String> columns, List<List<Object?>> rows) => ExportTable(
      title: 'Danh sách thành viên câu lạc bộ',
      columns: [for (final c in columns) ExportColumn(c)],
      rows: rows,
    ).toXlsx();

void main() {
  test('the template is read: positions, belts and genders typed loosely, dates and phones', () {
    final bytes = _sheet(kMemberImportColumns, [
      ['Nguyễn Văn Mẫu', 2012, 'nam', '', 'vang', 'GCN-01', '05/06/2024', '', '', '123456789'],
      ['Trần Thị Mẫu', '2010', 'NU', 'HLV', 'Huyền đai 1 đẳng', '', '', '41/2026/LĐK', '2026-01-16', '0123 456 789'],
      ['Lê Văn Mẫu', 2011, 'x', 'Trợ giảng', 'xanh la', '', '31/02/2024', '', '', ''],
      ['Phạm Mẫu', 2013, '', 'Kế toán CLB', 'dai do', '', '', '', '', ''],
    ]);
    final sheet = readMemberSheet(bytes, now: DateTime(2026, 12, 25));
    expect(sheet.error, isNull);
    expect(sheet.rows, hasLength(4));
    expect(sheet.readyCount, 4);
    final [a, b, c, d] = sheet.rows;
    expect((a.fullName, a.birthYear, a.gender, a.position, a.beltRank), ('Nguyễn Văn Mẫu', 2012, 'Nam', MemberPosition.student, 'Đai vàng'));
    expect(a.beltCertificateNo, 'GCN-01');
    expect(a.beltCertificateDate, DateTime(2024, 6, 5));
    expect(a.phone, '0123456789', reason: 'Excel drops the leading 0 of a number');
    expect((b.gender, b.position, b.beltRank), ('Nữ', MemberPosition.coach, 'Huyền đai Nhất đẳng'));
    expect((b.federationCertNo, b.federationCertDate, b.phone), ('41/2026/LĐK', DateTime(2026, 1, 16), '0123456789'));
    expect((c.gender, c.position, c.beltRank, c.beltCertificateDate), (null, MemberPosition.assistant, 'Đai xanh lá', null));
    expect(c.notes, hasLength(2), reason: 'the gender "x" and the 31st of February are left out');
    expect((d.position, d.positionOther, d.beltRank), (MemberPosition.other, 'Kế toán CLB', 'Đai đỏ'));
    final saved = b.toAthlete('club-1');
    expect((saved.clubId, saved.fullName, saved.birthYear, saved.id), ('club-1', 'Trần Thị Mẫu', 2010, null));
  });

  test('the site\'s own member list is read back, headings in any order, with STT and the club', () {
    final bytes = _sheet(
      ['STT', 'Họ và tên', 'Chức vụ', 'Năm sinh', 'Giới tính', 'Cấp đai', 'Số chứng nhận', 'Ngày cấp', 'Số GCN Liên đoàn', 'Ngày cấp GCN', 'Điện thoại', 'Câu lạc bộ'],
      [
        [1, 'Võ Thị Mẫu', 'Võ sinh', 2014, 'Nữ', 'Đai cam', '', '', 'GCN-9', '01/02/2025', '', 'CLB Mẫu'],
      ],
    );
    final row = readMemberSheet(bytes).rows.single;
    expect((row.fullName, row.birthYear, row.gender, row.beltRank), ('Võ Thị Mẫu', 2014, 'Nữ', 'Đai cam'));
    expect((row.beltCertificateNo, row.federationCertNo, row.federationCertDate), (null, 'GCN-9', DateTime(2025, 2, 1)));
  });

  test('missing names and years, a Trưởng CLB, profiles already there and repeated rows are not saved', () {
    final bytes = _sheet(kMemberImportColumns, [
      ['Đỗ Văn Mẫu', 2012],
      ['', 2011, 'Nam'],
      ['Hồ Văn Mẫu', ''],
      ['Bùi Văn Mẫu', 2030],
      ['Mai Văn Mẫu', 1990, 'Nam', 'Trưởng CLB'],
      ['DO VAN MAU', 2012],
      ['Ngô Văn Mẫu', 2009],
      ['Ngô  Văn Mẫu', 2009],
      ['Tổng cộng: 8'],
    ]);
    final existing = [const Athlete(clubId: 'c', fullName: 'Đỗ Văn Mẫu', birthYear: 2012)];
    final rows = readMemberSheet(bytes, existing: existing, now: DateTime(2026, 12, 25)).rows;
    expect([for (final r in rows) r.status], [
      MemberImportStatus.existing,
      MemberImportStatus.invalid,
      MemberImportStatus.invalid,
      MemberImportStatus.invalid,
      MemberImportStatus.invalid,
      MemberImportStatus.existing,
      MemberImportStatus.ready,
      MemberImportStatus.invalid,
    ]);
    expect(rows[1].problems.single, 'Thiếu họ và tên.');
    expect(rows[2].problems.single, 'Thiếu năm sinh.');
    expect(rows[3].problems.single, contains('2030'));
    expect(rows[4].problems.single, contains('Thêm hồ sơ'));
    expect(rows[7].problems.single, 'Trùng với một dòng phía trên.');
  });

  test('a unit outside the federation: no certificates, a Trưởng CLB is kept as "Khác"', () {
    final bytes = _sheet(kMemberImportColumns, [
      ['Lý Văn Mẫu', 2001, 'Nam', 'Trưởng CLB', 'Đai nâu', 'GCN-1', '01/01/2024'],
    ]);
    final row = readMemberSheet(bytes, compact: true).rows.single;
    expect(row.ready, isTrue);
    expect((row.position, row.positionOther, row.beltCertificateNo, row.beltCertificateDate), (MemberPosition.other, 'Trưởng CLB', null, null));
    expect(row.notes.single, contains('không lưu giấy chứng nhận'));
  });

  test('a file that is not a workbook, or has no heading, says so', () {
    expect(readMemberSheet(Uint8List.fromList([1, 2, 3])).error, contains('.xlsx'));
    expect(readMemberSheet(_sheet(['Tên CLB', 'Địa chỉ'], [['A', 'B']])).error, contains('tiêu đề'));
  });

  test('belts, genders and dates read loosely', () {
    expect(beltFromText('Đai đen'), 'Huyền đai Nhất đẳng');
    expect(beltFromText('2 dang'), 'Huyền đai Nhị đẳng');
    expect(beltFromText('huyen dai tam dang'), 'Huyền đai Tam đẳng');
    expect(beltFromText('xanh duong'), 'Đai xanh dương');
    expect(beltFromText('Đai trắng'), 'Đai trắng');
    expect(beltFromText('tím'), isNull);
    expect(genderFromText('Nữ'), 'Nữ');
    expect(genderFromText('Female'), 'Nữ');
    expect(genderFromText('?'), isNull);
    expect(dateFromCell('45000'), DateTime(2023, 3, 15));
    expect(dateFromCell('5.6.2024'), DateTime(2024, 6, 5));
    expect(dateFromCell('hôm qua'), isNull);
  });
}
