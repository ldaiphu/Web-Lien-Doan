// Local preview of "Lịch thi đấu": categories placed on mats with estimated times.
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_schedule.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → "Lịch thi đấu" trên dòng "Giải mẫu nhiều lứa tuổi" (4 lứa tuổi, 40 nội dung) → chọn số thảm → "Tự xếp lịch"\n'
    'Giờ kết thúc buổi chiều, trao huy chương giữa buổi sáng / chiều và cuối ngày sửa được; giải 2 ngày: chọn 2 thảm để thấy ngày 2\n'
    'Chuyển nội dung lên / xuống / sang thảm khác; "Lưu & công bố lịch" rồi Đăng xuất để xem như khách ở trang Giải đấu';

/// A made-up tournament with four age groups, kata and kumite, individual and team, entered by five
/// made-up clubs, for "Tự xếp lịch" to spread on the mats.
void seedScheduleDemo(FakeRepository repo) {
  repo.clubList.addAll(const [Club(id: 'c4', name: 'CLB Karate Mẫu Bốn'), Club(id: 'c5', name: 'CLB Karate Mẫu Năm')]);
  const groups = [
    ('đến 10 tuổi', AgeGroup('Đến 10 tuổi', maxAge: 10), 2018),
    ('11-13 tuổi', AgeGroup('11-13 tuổi', minAge: 11, maxAge: 13), 2015),
    ('14-17 tuổi', AgeGroup('14-17 tuổi', minAge: 14, maxAge: 17), 2012),
    ('từ 18 tuổi', AgeGroup('Từ 18 tuổi', minAge: 18), 2006),
  ];
  const weights = {
    'đến 10 tuổi': ['25kg', '30kg', 'trên 30kg'],
    '11-13 tuổi': ['35kg', '40kg', 'trên 40kg'],
    '14-17 tuổi': ['45kg', '55kg', 'trên 55kg'],
    'từ 18 tuổi': ['55kg', '67kg', 'trên 67kg'],
  };
  final cats = <String>[];
  final ages = <String, AgeGroup>{};
  final kinds = <String, CategoryKind>{};
  final genders = <String, String>{};
  final years = <String, int>{};
  void add(String c, AgeGroup age, int year, {CategoryKind? kind, String? gender}) {
    cats.add(c);
    ages[c] = age;
    years[c] = year;
    if (kind != null) kinds[c] = kind;
    if (gender != null) genders[c] = gender;
  }
  for (final (name, age, year) in groups) {
    for (final g in ['nam', 'nữ']) {
      add('Kata cá nhân $g $name', age, year);
      for (final w in weights[name]!) {
        add('Kumite cá nhân $g $name $w', age, year);
      }
    }
    add('Kata đồng đội nam $name', age, year, kind: CategoryKind.team4, gender: 'Nam');
    add('Kumite đồng đội nam $name', age, year, kind: CategoryKind.team7, gender: 'Nam');
  }
  repo.tournamentList.insert(
    0,
    Tournament(
      id: 't9',
      name: 'Giải mẫu nhiều lứa tuổi (xếp lịch)',
      startDate: DateTime(2027, 4, 10),
      days: 2,
      location: 'Nhà thi đấu mẫu',
      registrationDeadline: DateTime(2027, 3, 31, 23, 59),
      categories: cats,
      categoryAges: ages,
      categoryKinds: kinds,
      categoryGenders: genders,
    ),
  );

  const family = ['Nguyễn', 'Trần', 'Lê', 'Phạm', 'Hoàng', 'Võ', 'Đặng', 'Bùi'];
  const boys = ['An', 'Bình', 'Cường', 'Dũng', 'Hải', 'Khoa', 'Long', 'Minh', 'Nam', 'Phúc'];
  const girls = ['Anh', 'Chi', 'Hà', 'Lan', 'Mai', 'Ngân', 'Oanh', 'Quyên', 'Thảo', 'Vy'];
  const clubs = ['c1', 'c2', 'c3', 'c4', 'c5'];
  var n = 0;
  final regs = <Registration>[];
  void enter(String club, String name, int year, String gender, String category, {int? team}) => regs.add(Registration(
        id: 'sch${++n}',
        tournamentId: 't9',
        clubId: club,
        fullName: name,
        birthYear: year,
        gender: gender,
        category: category,
        teamNo: team,
        createdAt: DateTime(2027, 3, 1, 0, n % 60),
      ));
  // each club sends a few athletes per age group and gender; most fight kata and one kumite weight,
  // and the boys of kata make the kata and kumite teams
  for (final (gi, (name, _, year)) in groups.indexed) {
    for (final (ci, club) in clubs.indexed) {
      for (final female in [false, true]) {
        final gender = female ? 'Nữ' : 'Nam';
        final g = female ? 'nữ' : 'nam';
        final people = 1 + (gi + ci + (female ? 1 : 0)) % 3;
        final kata = <String>[];
        for (var k = 0; k < people; k++) {
          final person = '${family[(ci * 3 + k + gi) % family.length]} ${female ? 'Thị' : 'Văn'} ${(female ? girls : boys)[(ci + k * 4 + gi) % 10]}';
          final weight = weights[name]![(k + ci) % 3];
          if ((k + ci) % 4 != 3) enter(club, person, year, gender, 'Kata cá nhân $g $name');
          enter(club, person, year, gender, 'Kumite cá nhân $g $name $weight');
          if (!female) kata.add(person);
        }
        if (!female && kata.length >= 2) {
          for (final person in kata) {
            enter(club, person, year, gender, 'Kata đồng đội nam $name', team: 1);
            enter(club, person, year, gender, 'Kumite đồng đội nam $name', team: 1);
          }
        }
      }
    }
  }
  repo.registrationList.addAll(regs);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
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
            child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
}
