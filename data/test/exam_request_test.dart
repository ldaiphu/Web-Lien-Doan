import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ExamRequest sample({String commune = 'Phường Xuân Hương - Đà Lạt', String time = '07:30', String head = 'Nguyễn Văn Mẫu'}) =>
      ExamRequest(
        clubName: 'CLB Karate Mẫu Ba',
        commune: commune,
        location: 'Nhà thi đấu Mẫu',
        examDate: DateTime(2027, 1, 9),
        examTime: time,
        headName: head,
        createdAt: DateTime(2026, 12, 21),
        rows: const [
          ExamRequestRow(name: 'Võ Sinh Một', birthYear: 2014, gender: 'Nam', club: 'CLB Karate Mẫu Ba', currentBelt: 'Trắng', level: 'Đai vàng'),
          ExamRequestRow(name: 'Võ Sinh Hai', birthYear: 2013, gender: 'Nữ', club: 'CLB Karate Mẫu Ba', currentBelt: 'Vàng', level: 'Đai cam'),
          ExamRequestRow(name: 'Võ Sinh Ba', birthYear: 2015, gender: 'Nam', club: 'CLB Karate Mẫu Bốn', currentBelt: 'Trắng', level: 'Đai vàng'),
        ],
      );

  test('exam times read in the ways clubs type them', () {
    expect(parseExamTime('7:30'), '07:30');
    expect(parseExamTime(' 07:30 '), '07:30');
    expect(parseExamTime('7h30'), '07:30');
    expect(parseExamTime('7H'), '07:00');
    expect(parseExamTime('14g'), '14:00');
    expect(parseExamTime('7.05'), '07:05');
    expect(parseExamTime('14'), '14:00');
    expect(parseExamTime('24:00'), isNull);
    expect(parseExamTime('7:60'), isNull);
    expect(parseExamTime('sáng'), isNull);
    expect(parseExamTime(''), isNull);
  });

  test('the request says what the form says, with the count of the list', () {
    final r = sample();
    expect(r.clubHeading, 'CLB KARATE MẪU BA');
    expect(r.dateLine, 'Lâm Đồng, ngày 21 tháng 12 năm 2026');
    expect(r.subject, 'Về việc tổ chức kỳ thi lên đai tại phường Xuân Hương - Đà Lạt');
    expect(r.timeLine, '- Thời gian: 07 giờ 30, ngày 09 tháng 01 năm 2027.');
    expect(r.placeLine, '- Địa điểm: Nhà thi đấu Mẫu.');
    expect(r.countLine, '- Số lượng: 3 võ sinh.');
    expect(r.intro, startsWith('Câu lạc bộ Karate Mẫu Ba kính trình'));
  });

  test('missing time, commune and place stay as dots', () {
    final r = ExamRequest(clubName: 'CLB Karate Mẫu Ba', examDate: DateTime(2027, 1, 9), rows: const []);
    expect(r.subject, contains('xã/phường/đặc khu…'));
    expect(r.timeLine, startsWith('- Thời gian: …'));
    expect(r.placeLine, startsWith('- Địa điểm: …'));
    expect(r.countLine, '- Số lượng: 0 võ sinh.');
  });

  test('the list runs from the highest level, then by club, in the order given', () {
    final names = [for (final row in sample().sortedRows) row.name];
    expect(names, ['Võ Sinh Hai', 'Võ Sinh Một', 'Võ Sinh Ba']);
    expect(sample().cells(0, sample().sortedRows.first), ['1', 'Võ Sinh Hai', '2013', 'Nữ', 'CLB Karate Mẫu Ba', 'Vàng', 'Đai cam']);
  });

  test('the Word file carries the head and every candidate, without the form guidance', () {
    final doc = utf8.decode(sample().toDocx(), allowMalformed: true);
    expect(doc, contains('TỜ TRÌNH'));
    expect(doc, contains('Nguyễn Văn Mẫu'));
    expect(doc, contains('Võ Sinh Ba'));
    expect(doc, contains('TỈNH LÂM ĐỒNG'));
    expect(doc, contains('DANH SÁCH ĐĂNG KÝ THI ĐAI'));
    expect(doc, isNot(contains('footnote')));
    expect(doc, isNot(contains('Ký, ghi rõ họ tên')), reason: 'the name of the head is printed');
    expect(doc, isNot(contains('Kết quả')));
  });

  test('the number runs from 1 and a long club name shrinks to stay on one line', () {
    expect(sample().number, startsWith('Số:  '));
    expect(ExamRequest(clubName: 'X', examDate: DateTime(2027), rows: const [], serial: 3).number, 'Số: 3/TTr-CLB');
    expect(ExamRequest.fitSize('CLB KARATE AN', 183, 13, bold: true), 13);
    const long = 'CLB KARATE QUANG TRUNG - LỘC AN';
    expect(ExamRequest.fitSize(long, 183, 13, bold: true) * ExamRequest.timesWidth(long, bold: true), lessThanOrEqualTo(183));
  });
}
