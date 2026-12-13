import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

ExamDecisionRow _row(String name, String club, String level, {bool passed = true, String honor = ''}) =>
    ExamDecisionRow(name: name, birthYear: 2014, club: club, level: level, passed: passed, honor: honor);

void main() {
  final rows = ExamDecision.sortRows([
    _row('Võ sinh A', 'CLB Karate Mẫu', 'Đai vàng', honor: 'Thủ khoa'),
    _row('Võ sinh B', 'Karate Thử', 'Kiểm tra đai đỏ'),
    _row('Võ sinh C', 'CLB Karate Mẫu', 'Huyền đai Nhất đẳng'),
    _row('Võ sinh D', 'Karate Thử', 'Đai vàng', passed: false),
    _row('Võ sinh E', 'CLB Karate Mẫu', 'Đai vàng', honor: 'Á khoa'),
    _row('Võ sinh F', 'Karate Thử', 'Huyền đai Nhất đẳng', honor: 'Thủ khoa'),
  ], clubOrder: (r) => r.club == 'CLB Karate Mẫu' ? 0 : 1);
  final d = ExamDecision(
    examDate: DateTime(2099, 9, 20),
    place: 'phường Mẫu, tỉnh Lâm Đồng',
    rows: rows,
    clubs: const ['CLB Karate Mẫu', 'Karate Thử'],
    createdAt: DateTime(2099, 10, 2),
  );

  test('the appendix goes by level, then club, then entry; check levels pass without a certificate', () {
    expect(d.rows.map((r) => r.name), ['Võ sinh C', 'Võ sinh F', 'Võ sinh B', 'Võ sinh A', 'Võ sinh E', 'Võ sinh D']);
    expect(d.cells(0, d.rows[0]), ['1', 'Võ sinh C', '2014', '', 'CLB Karate Mẫu', 'Đai đen', 'Đạt', 'GCN', '']);
    expect(d.cells(2, d.rows[2]).sublist(5), ['Kiểm tra đai đỏ', 'Đạt', '', '']);
    expect(d.cells(5, d.rows[5]).sublist(5), ['Đai vàng', 'Không đạt', '', '']);
    expect(d.certifiedCount, 4);
  });

  test('the decision reads like the federation\'s paper', () {
    expect(d.examPhrase, 'kỳ thi lên đai ngày 20/9/2099 tại phường Mẫu, tỉnh Lâm Đồng');
    expect(d.article1, 'Công nhận kết quả kỳ thi lên đai ngày 20/9/2099 tại phường Mẫu, tỉnh Lâm Đồng cho 6 võ sinh '
        'và cấp giấy chứng nhận lên đai cho 4 võ sinh.');
    expect(d.grounds[1], 'Căn cứ Biên bản chấm thi lên đai ngày 20/9/2099 tại phường Mẫu, tỉnh Lâm Đồng.');
    expect(d.honorsIntro, contains('đạt thủ khoa, á khoa các cấp đai'));
    expect(d.honors.map(ExamDecision.honorText), ['Thủ khoa đai đen', 'Thủ khoa đai vàng', 'Á khoa đai vàng']);
    expect(d.execution, 'Ban chấp hành Liên đoàn và các Câu lạc bộ Karate: Mẫu và Thử chịu trách nhiệm thi hành Quyết định này.');
    expect(d.recipients, ['- Như Điều 3;', '- Lưu: LĐ.']);
    expect(d.authority, 'CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG');
    expect(d.dateLine, 'Lâm Đồng, ngày       tháng 10 năm 2099');
    expect(d.appendixTitle, 'KẾT QUẢ KỲ THI LÊN ĐAI NGÀY 20/9/2099 TẠI PHƯỜNG MẪU, TỈNH LÂM ĐỒNG');
  });

  test('without honours the effect is article 2', () {
    final plain = ExamDecision(examDate: DateTime(2099, 1, 5), place: '', rows: [_row('Võ sinh A', 'X', 'Đai cam')], clubs: const ['X']);
    expect(plain.lastArticle, 2);
    expect(plain.recipients.first, '- Như Điều 2;');
    expect(plain.examPhrase, 'kỳ thi lên đai ngày 5/1/2099');
  });

  test('the signer\'s office reads the same whether or not "Chức vụ" names the federation', () {
    for (final title in ['', 'Chủ tịch', 'Chủ tịch Liên đoàn', 'Chủ tịch Liên đoàn Karate tỉnh Lâm Đồng']) {
      final x = ExamDecision(examDate: DateTime(2099), place: '', rows: const [], clubs: const [], signerTitle: title);
      expect(x.authority, 'CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', reason: title);
      expect(x.signerHeading, 'CHỦ TỊCH', reason: title);
    }
    final deputy = ExamDecision(examDate: DateTime(2099), place: '', rows: const [], clubs: const [], signerTitle: 'Phó Chủ tịch');
    expect(deputy.signerHeading, 'PHÓ CHỦ TỊCH');
  });

  test('club names lose a leading CLB, Câu lạc bộ or Karate', () {
    expect(ExamDecision.shortClubName('CLB Karate Hoa Sen'), 'Hoa Sen');
    expect(ExamDecision.shortClubName('Câu lạc bộ Karate Đồi Thông'), 'Đồi Thông');
    expect(ExamDecision.shortClubName('Trung tâm Thể thao'), 'Trung tâm Thể thao');
    expect(ExamDecision.shortClubName('CLB Karate'), 'CLB Karate');
  });

  test('the Word file has the portrait decision, the landscape appendix and the page number header', () {
    final zip = d.toDocx();
    final text = latin1.decode(zip, allowInvalid: true);
    for (final part in ['word/document.xml', 'word/styles.xml', 'word/header1.xml', 'word/header2.xml']) {
      expect(text, contains(part));
    }
    final xml = utf8.decode(zip, allowMalformed: true);
    expect(xml, contains('<w:pgSz w:w="11906" w:h="16838"/>'));
    expect(xml, contains('<w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/>'));
    expect(xml, contains('<w:tblHeader/>'));
    expect(xml, contains('<w:titlePg/>'));
    expect(xml, contains('Võ sinh F'));
  });
}
