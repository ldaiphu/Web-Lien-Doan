// Local preview: new work shows by itself on the admin page, on made-up demo data (no Supabase).
// It starts signed in as the master on "Quản trị viên"; 30 seconds later a Trưởng CLB profile comes in.
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_news.dart
import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Master (${FakeRepository.masterEmail})  ·  Kế toán: ketoan  ·  Chủ tịch: ${FakeRepository.presidentLogin}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  // a verified Trưởng CLB who typed in a second club, which waits for approval
  repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
  final head = loginToEmail('truong.clb');
  repo.profiles['u-$head'] = const AccountProfile(userId: '', fullName: 'Lê Văn Trưởng', birthYear: 1978, status: ProfileStatus.approved);
  repo.headLinks.add(HeadClub(id: 'h-new', userId: head, clubName: 'Võ đường Mẫu Sơn Trà', decisionPath: 'profiles/u-$head/qd.jpg'));
  // another club's founding decision waits for confirmation
  final other = loginToEmail('truong.kc');
  repo.users[other] = (null, 'c2', 'Phạm Thị Mẫu');
  repo.positions[other] = MemberPosition.clubHead;
  repo.profiles['u-$other'] = const AccountProfile(userId: '', fullName: 'Phạm Thị Mẫu', birthYear: 1982, status: ProfileStatus.approved);
  repo.headLinks.add(HeadClub(
      id: 'h-kc', userId: other, clubId: 'c2', clubName: 'Karate Center', decisionPath: 'profiles/u-$other/qd.jpg', status: HeadClubStatus.approved));

  // exams: one proposed by a club, one whose result file came in, fees not confirmed yet
  repo.examList.add(BeltExam(
      id: 'e2', name: 'Kỳ thi thăng đai CLB Quang Trung tháng 1/2027', examDate: DateTime(2027, 1, 20), clubId: 'c1', status: ExamStatus.proposed));
  repo.entryList.addAll(const [
    BeltExamEntry(id: 'g1', examId: 'e1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, currentBelt: 'Đai cam', targetBelt: 'Đai đỏ'),
    BeltExamEntry(id: 'g2', examId: 'e1', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, currentBelt: 'Đai đỏ', targetBelt: 'Đai xanh lá'),
  ]);
  repo.documentList.add(const ClubDocument(
      id: 'd-result', clubId: 'c1', toFederation: true, kind: DocumentKind.examResult, examId: 'e1', title: 'Kết quả thi đai', fileName: 'ket-qua.xlsx'));

  // tournament: two units entered, fees not confirmed yet
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
    Registration(id: 'r2', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam', category: 'Kata cá nhân nam'),
  ]);

  // already signed in, so F5 restores the session as on the live site
  await repo.signIn(FakeRepository.masterEmail, FakeRepository.password);
  final state = AppState(repo, pollInterval: const Duration(seconds: 60));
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
  state.go(AppPage.admin);
  Timer(const Duration(seconds: 30), () {
    final fresh = loginToEmail('truong.moi');
    repo.users[fresh] = (null, null, 'Trần Văn Mẫu');
    repo.positions[fresh] = MemberPosition.clubHead;
    repo.profiles['u-$fresh'] = const AccountProfile(
        userId: '', fullName: 'Trần Văn Mẫu', birthYear: 1980, phone: '0123456789', status: ProfileStatus.pending);
    repo.notificationList.insert(0, AppNotification(
        id: 9, createdAt: DateTime.now(), title: 'Hồ sơ Trưởng CLB chờ xác thực', body: 'Trần Văn Mẫu', page: 'admin'));
  });
}
