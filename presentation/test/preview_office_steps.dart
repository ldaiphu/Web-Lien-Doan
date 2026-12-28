// Local preview of the office's work: "Việc cần xử lý" opening its windows, and the exam rows with
// their next step, on made-up demo data. It starts signed in as the office on "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_office_steps.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Văn phòng: ketoan  ·  Admin: ${FakeRepository.masterEmail}  ·  Chủ tịch: ${FakeRepository.presidentLogin}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  // a new Trưởng CLB whose profile waits for review
  final fresh = loginToEmail('truong.moi');
  repo.users[fresh] = (null, null, 'Trần Văn Mẫu');
  repo.positions[fresh] = MemberPosition.clubHead;
  repo.profiles['u-$fresh'] = const AccountProfile(
      userId: '', fullName: 'Trần Văn Mẫu', birthYear: 1980, phone: '0123456789', status: ProfileStatus.pending);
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

  // one exam at every step of the way
  final now = DateTime.now();
  DateTime day(int days) => DateTime(now.year, now.month, now.day + days);
  DateTime end(int days) => DateTime(now.year, now.month, now.day + days, 23, 59);
  BeltExam exam(String id, String name, int days, {ExamStatus status = ExamStatus.confirmed, int? due, String club = 'c1'}) => BeltExam(
      id: id, name: name, examDate: day(days), clubId: club, status: status, resultsDue: due == null ? null : end(due), location: 'Nhà tập mẫu');
  BeltExamEntry entry(String id, String exam, String name, {String club = 'c1'}) => BeltExamEntry(
      id: id, examId: exam, clubId: club, fullName: name, birthYear: 2012, currentBelt: 'Đai cam', targetBelt: 'Đai đỏ');
  repo.examList
    ..clear()
    ..addAll([
      exam('e1', 'Kỳ thi mẫu 1: mới đề nghị', 20, status: ExamStatus.proposed),
      exam('e2', 'Kỳ thi mẫu 2: chưa có danh sách', 13, club: 'c2'),
      exam('e3', 'Kỳ thi mẫu 3: sắp thi', 6),
      exam('e4', 'Kỳ thi mẫu 4: vừa thi hôm qua', -1, due: 0),
      exam('e5', 'Kỳ thi mẫu 5: quá hạn gửi kết quả', -12, due: -4, club: 'c2'),
      exam('e6', 'Kỳ thi mẫu 6: đã gửi kết quả', -8, due: 1),
    ]);
  repo.entryList
    ..clear()
    ..addAll([
      entry('g1', 'e1', 'Nguyễn Văn Mẫu'),
      entry('g3', 'e3', 'Trần Thị Mẫu'),
      entry('g4', 'e4', 'Lê Văn Mẫu'),
      entry('g5', 'e5', 'Phạm Thị Mẫu', club: 'c2'),
      entry('g6', 'e6', 'Hoàng Văn Mẫu'),
      entry('g7', 'e6', 'Vũ Thị Mẫu', club: 'c2'),
    ]);
  repo.documentList.addAll(const [
    ClubDocument(id: 'd-ask', clubId: 'c1', toFederation: true, kind: DocumentKind.examApplication, examId: 'e1', title: 'Tờ trình', fileName: 'to-trinh.pdf'),
    ClubDocument(id: 'd-result', clubId: 'c1', toFederation: true, kind: DocumentKind.examResult, examId: 'e6', title: 'Kết quả thi đai', fileName: 'ket-qua.xlsx'),
  ]);

  // tournament: two units entered, fees not confirmed yet
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
    Registration(id: 'r2', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam', category: 'Kata cá nhân nam'),
  ]);

  final state = AppState(repo);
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
  await state.signIn('ketoan', FakeRepository.password);
  state.go(AppPage.admin);
}
