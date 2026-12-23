import 'package:data/data.dart';

import 'fake_repository.dart';

/// Made-up exam, tournament and book for the preview of fees and "Thu chi".
FakeRepository feesFinanceDemo() {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  final today = DateTime.now();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai mẫu',
    examDate: today.add(const Duration(days: 12)),
    location: 'Nhà tập mẫu',
    status: ExamStatus.confirmed,
    registrationDeadline: today.add(const Duration(days: 5)),
  ));
  const names = ['Đỗ Hải Yến', 'Trịnh Văn Khoa', 'Mai Thu Hà', 'Lý Minh Quân', 'Tô Ngọc Ánh', 'Kiều Văn Sơn', 'Quách Gia Bảo'];
  for (final (i, n) in names.indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: i < 5 ? 'c1' : 'c2',
      fullName: n,
      birthYear: 2012,
      gender: i.isEven ? 'Nữ' : 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
      createdAt: today,
    ));
  }
  repo.accountList
    ..add(const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU'))
    ..add(const PaymentAccount(tournamentId: 't1', bankBin: '970418', accountNo: '1111111111', accountName: 'THU KY GIAI MAU'));
  final t = repo.tournamentList.first;
  repo.tournamentList[0] = Tournament.fromJson({
    ...t.toJson(),
    'id': t.id,
    'fee_individual_1': 150000,
    'fee_individual_2': 100000,
    'fee_late': 50000,
  });
  repo.registrationList.addAll([
    Registration(
        id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam', createdAt: today),
    Registration(
        id: 'r2',
        tournamentId: 't1',
        clubId: 'c1',
        fullName: 'Trần Thị Bình',
        birthYear: 2012,
        gender: 'Nữ',
        category: 'Kumite cá nhân nữ',
        isLate: true,
        createdAt: today),
  ]);
  final q = FinanceQuarter.of(today);
  FinanceEntry e(String id, FinanceKind kind, DateTime d, String category, String what, String who, int amount) =>
      FinanceEntry(id: id, kind: kind, date: d, category: category, description: what, party: who, amount: amount);
  repo.financeList.addAll([
    e('s1', FinanceKind.income, q.start.subtract(const Duration(days: 40)), kOpeningCategory, 'Quỹ có sẵn (mẫu)', '', 12000000),
    e('s2', FinanceKind.income, q.start.add(const Duration(days: 8)), 'Tài trợ', 'Tài trợ giải trẻ (mẫu)', 'Công ty Mẫu Một', 10000000),
    e('s3', FinanceKind.income, q.start.add(const Duration(days: 20)), 'Tài trợ', 'Tài trợ võ phục (mẫu)', 'Cửa hàng Mẫu Hai', 5500000),
    e('s4', FinanceKind.expense, q.start.add(const Duration(days: 11)), 'Văn phòng phẩm, in ấn', 'In giấy chứng nhận (mẫu)', 'Nhà in Mẫu', 1850000),
    e('s5', FinanceKind.expense, q.start.add(const Duration(days: 25)), 'Tổ chức thi thăng đai', 'Bồi dưỡng Ban giám khảo (mẫu)', 'Ban giám khảo', 3000000),
    e('s6', FinanceKind.expense, q.start.add(const Duration(days: 26)), 'Tổ chức thi thăng đai', 'Nước uống, âm thanh (mẫu)', 'Cửa hàng Mẫu Ba', 640000),
  ]);
  repo.feeList.add(FeeConfirmation(kind: FeeKind.exam, eventId: 'e2', clubId: 'c2', amount: 100000, confirmedAt: today));
  return repo;
}
