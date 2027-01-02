// Local preview of a club's belt exams on made-up demo data: candidates added after the confirmation,
// "Link cho giám khảo" (judges mark on their phones), and the fees the club collects, alone or with the tuition
// ("Hồ sơ thành viên" → "Quản lý" → "Lệ phí thi đai"). No Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5602 -t test/preview_exam_judges.dart
// Each tab keeps its own demo data: the judge's page (/cham-thi/gk1) starts with made-up marks,
// and what is typed there does not reach the club's tab. /ho-so-thanh-vien opens the member page.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Made-up candidates: (id, club, name, year, gender, current belt, target belt).
const _people = [
  ('m1', 'c1', 'Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('m2', 'c1', 'Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam'),
  ('m3', 'c1', 'Mai Thu Hà', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
  ('m4', 'c1', 'Nguyễn Hoàng Bảo Trâm', 2011, 'Nữ', 'Đai xanh lá', 'Đai xanh dương'),
  ('m5', 'c2', 'Lâm Gia Khang', 2013, 'Nam', 'Đai trắng', 'Đai vàng'),
  ('m6', 'c2', 'Phan Thảo Vy', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
  ('m7', 'c1', 'Võ Minh Mẫu', 2015, 'Nam', 'Đai trắng', 'Đai vàng'),
  ('m8', 'c1', 'Hồ Thị Thử', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('m9', 'c2', 'Đặng Văn Ví Dụ', 2015, 'Nam', 'Đai trắng', 'Đai vàng'),
  ('m10', 'c1', 'Bùi Ngọc Mẫu', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('m11', 'c2', 'Lý Gia Thử', 2013, 'Nam', 'Đai trắng', 'Đai vàng'),
  ('m12', 'c1', 'Tạ Minh Demo', 2013, 'Nam', 'Đai vàng', 'Đai cam'),
  ('m13', 'c1', 'Châu Thị Mẫu', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
  ('m14', 'c2', 'Kiều Văn Thử', 2012, 'Nam', 'Đai vàng', 'Đai cam'),
  ('m15', 'c1', 'Lưu Bảo Ví Dụ', 2011, 'Nam', 'Đai vàng', 'Đai cam'),
  ('m16', 'c2', 'Tôn Nữ Mẫu', 2011, 'Nữ', 'Đai xanh lá', 'Đai xanh dương'),
  ('m17', 'c1', 'Quách Văn Demo', 2010, 'Nam', 'Đai xanh lá', 'Đai xanh dương'),
  ('m18', 'c2', 'Mạc Thị Thử', 2010, 'Nữ', 'Đai xanh lá', 'Đai xanh dương'),
];

/// Made-up profiles of CLB Quang Trung for "Chọn nhanh từ hồ sơ" (name, year, gender, belt): two black
/// belts, never listed there, and one without a belt, which "Chọn tất cả" leaves out.
const _members = [
  ('Cao Minh Mẫu', 2014, 'Nam', 'Đai trắng'),
  ('Dương Thị Thử', 2015, 'Nữ', 'Đai trắng'),
  ('Giang Văn Demo', 2013, 'Nam', 'Đai trắng'),
  ('Hà Ngọc Ví Dụ', 2014, 'Nữ', 'Đai vàng'),
  ('Kim Gia Mẫu', 2012, 'Nam', 'Đai vàng'),
  ('La Thị Demo', 2013, 'Nữ', 'Đai cam'),
  ('Nghiêm Văn Thử', 2011, 'Nam', 'Đai cam'),
  ('Ông Bảo Mẫu', 2012, 'Nam', 'Đai xanh lá'),
  ('Phùng Thị Ví Dụ', 2010, 'Nữ', 'Đai xanh dương'),
  ('Sơn Minh Thử', 2010, 'Nam', 'Đai đỏ'),
  ('Thạch Văn Mẫu', 2009, 'Nam', 'Đai nâu cấp 1'),
  ('Ung Thị Demo', 2013, 'Nữ', null),
  ('Viên Văn Huyền Đai', 2000, 'Nam', 'Huyền đai Nhất đẳng'),
  ('Xa Thị Huyền Đai', 1996, 'Nữ', 'Huyền đai Nhị đẳng'),
];

/// Made-up marks of the one judge: kata, waza, kumite, kihon, thể lực.
const _marks = {'m1': [7.0, 6.5, 7.0, 8.0, 7.5], 'm2': [6.0, 6.0, 4.5, 7.0, 6.5], 'm3': [8.0, 7.5, 8.0, 8.5, 8.0]};

/// The VIP Trưởng CLB of CLB Quang Trung.
const examHeadLogin = 'truong.clb';

FakeRepository examPreviewDemo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
    examDate: DateTime(2099, 3, 15),
    location: 'Nhà tập CLB Quang Trung',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
    resultsDue: DateTime(2099, 3, 22, 23, 59),
    judgeLinks: true,
    judges: const [ExamJudge(name: 'Nguyễn Văn Mẫu', role: 'Trưởng ban')],
  ));
  for (final (id, club, name, year, gender, current, target) in _people) {
    // the club's candidates come from their profiles, but for one typed by hand
    final profile = club == 'c1' && id != 'm17' ? 'a-$id' : null;
    if (profile != null) {
      repo.athleteList.add(Athlete(id: profile, clubId: club, fullName: name, birthYear: year, gender: gender, beltRank: current));
    }
    repo.entryList.add(BeltExamEntry(
        id: id,
        examId: 'e2',
        clubId: club,
        athleteId: profile,
        fullName: name,
        birthYear: year,
        gender: gender,
        currentBelt: current,
        targetBelt: target));
  }
  // an exam still taking candidates: "Chọn nhanh từ hồ sơ" and its "Chọn tất cả"
  repo.examList.add(BeltExam(id: 'e3', name: 'Kỳ thi thăng đai CLB Quang Trung tháng 6/2099', examDate: DateTime(2099, 6, 15), clubId: 'c1'));
  for (final (i, (name, year, gender, belt)) in _members.indexed) {
    repo.athleteList.add(Athlete(id: 'p$i', clubId: 'c1', fullName: name, birthYear: year, gender: gender, beltRank: belt));
  }
  final end = DateTime.now().add(const Duration(days: 1));
  repo.judgeLinkList.add(ExamJudgeLink(examId: 'e2', judge: 1, judgeName: 'Ông Nguyễn Văn Mẫu', token: 'gk1', expiresAt: end));
  for (final MapEntry(key: entry, value: scores) in _marks.entries) {
    repo.judgeMarkRows[entry] = {
      1: {for (final (i, p) in ExamPart.values.indexed) p: ExamMark.score(scores[i])},
    };
  }
  // groups of 4 at most, so the judges' "Sang Nhóm …" button shows
  repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList(), size: 4);
  // the judge also concluded: Khoa fails, the others pass
  for (final entry in ['m1', 'm2', 'm3']) {
    repo.judgeVerdictRows[entry] = {1: entry != 'm2'};
  }
  // what the club collects from its candidates: five have paid, one is reduced, one is free
  repo.addClubHead(examHeadLogin, 'c1', 'Lê Văn Trưởng');
  final head = 'u-${loginToEmail(examHeadLogin)}';
  repo.vips[head] = DateTime.now().add(const Duration(days: 30));
  repo.vipPlans[head] = VipPlan.album;
  repo.clubAccounts['c1'] = const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');
  repo.clubExamFeeRows[('c1', 'e2')] = 150000;
  final today = dayOf(DateTime.now());
  for (final id in ['m1', 'm2', 'm3', 'm7', 'm8']) {
    repo.clubExamPaymentRows[id] = ClubExamPayment(entryId: id, clubId: 'c1', amount: 150000, paidOn: today);
  }
  repo.clubExamPaymentRows['m4'] = const ClubExamPayment(entryId: 'm4', clubId: 'c1', amount: 75000);
  repo.clubExamPaymentRows['m10'] = const ClubExamPayment(entryId: 'm10', clubId: 'c1', amount: 0);
  // tuition for three months: Trâm owes them all, Tạ Minh Demo two, Châu Thị Mẫu this month, the others nothing
  final first = addMonths(monthOf(today), -2);
  repo.rateRows.add(TuitionRate(clubId: 'c1', fromMonth: first, mode: TuitionMode.month, amount: 300000));
  const owed = {'a-m4': 3, 'a-m12': 2, 'a-m13': 1};
  for (final a in repo.athleteList.where((a) => a.clubId == 'c1')) {
    for (var i = 0; i < 3 - (owed[a.id] ?? 0); i++) {
      repo.paymentRows.add(TuitionPayment(
          id: 't-${a.id}-$i', clubId: 'c1', athleteId: a.id!, fromMonth: addMonths(first, i), months: 1, amount: 300000, paidOn: today));
    }
  }
  return repo;
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB Quang Trung (VIP): $examHeadLogin  ·  HLV: ${FakeRepository.coachEmail}  ·  Admin: ${FakeRepository.masterEmail}\n'
    'Trang giám khảo: /cham-thi/gk1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(examPreviewDemo());
  final judgePage = Uri.base.path.contains('cham-thi');
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  if (judgePage) return;
  await state.signIn(examHeadLogin, FakeRepository.password);
  if (!Uri.base.path.contains('ho-so-thanh-vien')) state.openExam('e2');
}
