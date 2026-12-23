import 'package:data/data.dart';

import 'fake_repository.dart';

const tuitionHeadLogin = 'truong.clb';

/// A VIP club with its Trưởng CLB, a monthly rate and one student in debt for several months, for
/// the tuition QR code's test and preview. No receiving account yet, unless [account] is given.
FakeRepository tuitionQrDemo({PaymentAccount? account}) {
  final repo = FakeRepository();
  repo.addClubHead(tuitionHeadLogin, 'c1', 'Lê Văn Trưởng');
  repo.vips['u-${loginToEmail(tuitionHeadLogin)}'] = DateTime.now().add(const Duration(days: 30));
  final month = monthOf(DateTime.now());
  repo.rateRows.add(TuitionRate(clubId: 'c1', fromMonth: addMonths(month, -2), mode: TuitionMode.month, amount: 300000));
  repo.termRows.add(StudentTerm(athleteId: 'a2', clubId: 'c1', startMonth: month));
  if (account != null) repo.clubAccounts['c1'] = account;
  return repo;
}
