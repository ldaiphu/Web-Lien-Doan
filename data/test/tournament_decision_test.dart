import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a club\'s request and the decision allowing it read like the federation\'s papers', () {
    final request = tournamentRequestLetter(
      clubName: 'CLB Karate Mẫu Một',
      tournamentName: 'Giải Karate mở rộng năm 2099',
      startDate: DateTime(2099, 5, 1),
      days: 2,
      location: 'Nhà thi đấu Mẫu',
      commune: 'Phường Mẫu',
      expectedAthletes: 120,
      categories: 'Kata cá nhân\n\nKumite cá nhân',
      headName: 'Trần Văn Mẫu',
      createdAt: DateTime(2099, 3, 2),
    );
    expect(request.issuer.last, 'CLB KARATE MẪU MỘT');
    expect(request.subject, 'Về việc xin tổ chức Giải Karate mở rộng năm 2099');
    expect(request.texts, contains('- Thời gian: từ ngày 01/05/2099 đến ngày 02/05/2099.'));
    expect(request.texts, contains('- Địa điểm: Nhà thi đấu Mẫu, Phường Mẫu.'));
    expect(request.texts, contains('+ Kumite cá nhân'));
    expect(request.texts.where((t) => t.startsWith('+ ')), hasLength(2), reason: 'blank lines are left out');
    expect(request.signerName, 'Trần Văn Mẫu');

    final decision = tournamentApprovalDecision(
      clubName: 'CLB Karate Mẫu Một',
      tournamentName: 'Giải Karate mở rộng năm 2099',
      startDate: DateTime(2099, 5, 1),
      requestDate: DateTime(2099, 3, 2),
      number: '7',
      decisionDate: DateTime(2099, 3, 9),
      signerTitle: 'Chủ tịch Liên đoàn',
      signerName: 'Người Ký Mẫu',
    );
    expect(decision.number, 'Số: 7/QĐ-LĐKRT');
    expect(decision.dateLine, 'Lâm Đồng, ngày 09 tháng 03 năm 2099');
    expect(decision.subject, 'Về việc cho phép Câu lạc bộ Karate Mẫu Một tổ chức Giải Karate mở rộng năm 2099');
    expect(decision.authority, 'CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG');
    expect(decision.grounds[1], startsWith('Căn cứ Tờ trình ngày 02/03/2099 của Câu lạc bộ Karate Mẫu Một'));
    expect(decision.texts, contains('1. Thời gian: ngày 01/05/2099.'));
    expect(decision.signerHeadings, ['TM. BAN CHẤP HÀNH', 'CHỦ TỊCH']);
    // without a number or a date the office fills them in by hand
    final blank = tournamentApprovalDecision(clubName: 'CLB Mẫu', tournamentName: 'Giải mẫu', startDate: DateTime(2099, 5, 1));
    expect(blank.number, contains('/QĐ-LĐKRT'));
    expect(blank.number, isNot(contains('Số: /')));
    expect(decision.toDocx(), isNotEmpty);
  });
}
