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
      useWeb: true,
      webFee: 500000,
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
    expect(request.texts, contains('- Sử dụng website của Liên đoàn để tổ chức giải: có, phí 500.000 đồng/giải.'));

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

  test('a federation tournament\'s decisions: holding it, and forming its organising committee', () {
    final plan = tournamentPlanDecision(
      tournamentName: 'Giải vô địch Karate mẫu năm 2099',
      startDate: DateTime(2099, 7, 4),
      days: 3,
      location: 'Nhà thi đấu Mẫu',
      number: '12',
      decisionDate: DateTime(2099, 5, 2),
    );
    expect(plan.number, 'Số: 12/QĐ-LĐKRT');
    expect(plan.subject, 'Về việc tổ chức Giải vô địch Karate mẫu năm 2099');
    expect(plan.texts, contains('1. Thời gian: từ ngày 04/07/2099 đến ngày 06/07/2099.'));
    expect(plan.texts, contains('2. Địa điểm: Nhà thi đấu Mẫu.'));

    final committee = tournamentCommitteeDecision(
      tournamentName: 'Giải vô địch Karate mẫu năm 2099',
      members: const [
        ExamJudge(name: 'Người Mẫu Một', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban'),
        ExamJudge(salutation: 'Bà', name: 'Người Mẫu Hai', role: 'Thư ký'),
      ],
      planNumber: '12',
      planDate: DateTime(2099, 5, 2),
      number: '13',
    );
    expect(committee.number, 'Số: 13/QĐ-LĐKRT');
    expect(committee.grounds[1], 'Căn cứ Quyết định số 12/QĐ-LĐKRT ngày 02/05/2099 của Liên đoàn Karate tỉnh Lâm Đồng '
        'về việc tổ chức Giải vô địch Karate mẫu năm 2099;');
    expect(committee.texts, contains('Điều 1. Thành lập Ban tổ chức Giải vô địch Karate mẫu năm 2099 gồm các Ông, Bà có tên sau:'));
    expect(committee.texts, contains('1. Ông Người Mẫu Một, Phó Chủ tịch Liên đoàn – Trưởng ban;'));
    expect(committee.texts, contains('2. Bà Người Mẫu Hai – Thư ký;'));
    expect(committee.toDocx(), isNotEmpty);
    // without the plan's number its ground is left out
    final bare = tournamentCommitteeDecision(tournamentName: 'Giải mẫu', members: const [ExamJudge(name: 'A Mẫu')]);
    expect(bare.grounds, hasLength(2));
  });
}
