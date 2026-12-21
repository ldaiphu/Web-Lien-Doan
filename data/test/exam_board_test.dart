import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ExamBoardDecision sample({List<String> clubs = const ['CLB Karate Mẫu Ba'], List<ExamJudge>? judges, String number = ''}) =>
      ExamBoardDecision(
        examDate: DateTime(2027, 1, 10),
        examTime: '08:30',
        commune: 'Xã Mẫu Một',
        location: 'Nhà văn hóa xã Mẫu Một – Lâm Đồng',
        clubs: clubs,
        requestSerial: 3,
        requestDate: DateTime(2027, 1, 2),
        number: number,
        signerName: 'Người Ký Mẫu',
        createdAt: DateTime(2027, 1, 4),
        judges: judges ??
            const [
              ExamJudge(name: 'Giám Khảo Một', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban'),
              ExamJudge(name: 'Giám Khảo Hai', position: 'Phó Chủ tịch Liên đoàn', role: 'Phó ban'),
              ExamJudge(name: 'Giám Khảo Ba', position: 'HLV Karate', role: 'Ủy viên'),
            ],
      );

  test('the decision says what the federation form says', () {
    final d = sample();
    expect(d.numberLine, matches(RegExp(r'^Số:\s+/QĐ-LĐKRT$')), reason: 'the number stays blank for the office');
    expect(d.dateLine, contains('tháng 1 năm 2027'));
    expect(d.subject, 'Về việc thành lập Ban giám khảo kỳ thi lên đai tại xã Mẫu Một');
    expect(d.authority, 'CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG');
    expect(d.grounds, hasLength(3));
    expect(d.grounds[1], 'Căn cứ Tờ trình số 3/TTr-CLB ngày 02/01/2027 của Câu lạc bộ Karate Mẫu Ba về việc tổ chức kỳ thi lên đai.');
    expect(d.article1, 'Thành lập Ban giám khảo kỳ thi lên đai tại xã Mẫu Một gồm các Ông có tên sau:');
    expect(ExamBoardDecision.judgeCells(0, d.judges.first), ['1. Ông: Giám Khảo Một', 'Chức vụ: Phó Chủ tịch Liên đoàn', 'Trưởng ban']);
    expect(d.timeLine, '1. Thời gian: 08h30 ngày 10/01/2027 (Chủ nhật)');
    expect(d.placeLine, '2. Địa điểm: Nhà văn hóa xã Mẫu Một – Lâm Đồng');
    expect(d.execution, 'Ban Thường vụ Liên đoàn, các Ông có tên trên và Câu lạc bộ Karate Mẫu Ba chịu trách nhiệm thi hành Quyết định./.');
    expect(d.recipients, ['- Như Điều 3;', '- CLB Karate Mẫu Ba;', '- Lưu: LĐ.']);
  });

  test('numbers, invited clubs, women judges and missing details', () {
    expect(sample(number: '105').numberLine, 'Số: 105/QĐ-LĐKRT');
    expect(sample(number: '105/QĐ-LĐKRT').numberLine, 'Số: 105/QĐ-LĐKRT');
    final invited = sample(clubs: ['CLB Karate Mẫu Ba', 'Câu lạc bộ Mẫu Bốn', 'Karate Mẫu Năm']);
    expect(invited.execution, contains('các Câu lạc bộ Karate: Mẫu Ba, Mẫu Bốn và Mẫu Năm chịu'));
    expect(invited.recipients, hasLength(5));
    final mixed = sample(judges: const [ExamJudge(name: 'A', role: 'Trưởng ban'), ExamJudge(salutation: 'Bà', name: 'B')]);
    expect(mixed.article1, endsWith('gồm các Ông, Bà có tên sau:'));
    expect(sample(judges: const [ExamJudge(salutation: 'Bà', name: 'B')]).execution, contains('các Bà có tên trên'));
    final federation = ExamBoardDecision(examDate: DateTime(2027, 1, 9), judges: const [ExamJudge(name: 'A')]);
    expect(federation.grounds, hasLength(2), reason: 'no club request to quote');
    expect(federation.execution, 'Ban Thường vụ Liên đoàn, các Ông có tên trên chịu trách nhiệm thi hành Quyết định./.');
    expect(federation.timeLine, '1. Thời gian: ……h…… ngày 09/01/2027 (Thứ Bảy)');
    expect(federation.subject, matches(RegExp(r'tại …+$')));
    expect(ExamBoardDecision.judgeCells(0, const ExamJudge(name: 'A')), ['1. Ông: A', '', 'Ủy viên']);
  });

  test('the day of the decision prints in full, and long names keep one line', () {
    final dated = sample().withDates(decisionDate: DateTime(2027, 1, 5), requestDate: DateTime(2027, 1, 3));
    expect(dated.dateLine, 'Lâm Đồng, ngày 05 tháng 01 năm 2027');
    expect(dated.grounds[1], contains('ngày 03/01/2027'));
    expect(dated.judges, hasLength(3));
    final long = sample(judges: const [
      ExamJudge(name: 'Nguyễn Văn Mẫu Dài Tên', position: 'Ủy viên Ban chấp hành', role: 'Trưởng ban'),
      ExamJudge(name: 'Lê A', position: 'HLV', role: 'Ủy viên'),
    ]);
    final cols = long.judgeColumns;
    expect(cols.reduce((a, b) => a + b), closeTo(453.5, 0.01));
    // the list shrinks just enough for each name, position and role to keep one line
    final size = long.judgeSize;
    expect(size, inInclusiveRange(12, 14));
    expect(cols[0], greaterThanOrEqualTo(21.25 + ExamBoardDecision.textWidth('1. Ông: Nguyễn Văn Mẫu Dài Tên') * size));
    expect(cols[1], greaterThanOrEqualTo(ExamBoardDecision.textWidth('Chức vụ: Ủy viên Ban chấp hành') * size));
    expect(cols[2], greaterThanOrEqualTo(ExamBoardDecision.textWidth('Trưởng ban') * size));
    expect(sample().judgeSize, 14, reason: 'short lines keep the size of the text');
  });

  test('the Word file carries every judge and the signer, never a stamp', () {
    final doc = utf8.decode(sample().toDocx(), allowMalformed: true);
    for (final text in ['QUYẾT ĐỊNH', 'Giám Khảo Ba', 'HLV Karate', 'Ủy viên', 'TM. BAN CHẤP HÀNH', 'Người Ký Mẫu', 'Điều 4.']) {
      expect(doc, contains(text));
    }
    expect(doc, isNot(contains('<w:drawing')));
  });

  test('judges read back from the exam row', () {
    final exam = BeltExam.fromJson({
      'id': 'e1',
      'name': 'Kỳ thi',
      'exam_date': '2027-01-10',
      'judges': [
        {'salutation': 'Bà', 'name': 'B', 'position': 'HLV', 'role': 'Phó ban'},
      ],
    });
    expect(exam.judges, [const ExamJudge(salutation: 'Bà', name: 'B', position: 'HLV', role: 'Phó ban')]);
    expect(exam.toJson().containsKey('judges'), isFalse, reason: 'saved on its own, by those who manage exams');
    expect(BeltExam.fromJson({'id': 'e2', 'name': 'x', 'exam_date': '2027-01-10'}).judges, isEmpty);
  });
}
