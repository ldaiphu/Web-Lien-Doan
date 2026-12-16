// Local preview of the athlete list export: unit by unit, Kata cá nhân → Kata đồng đội → Kumite cá
// nhân → Kumite đồng đội, with each category and each team printed once over its rows. Made-up demo
// data: no Supabase, nothing leaves the browser. It starts signed in as the master on "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_athlete_export.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → nút "Xuất danh sách" trên dòng giải mẫu → "Vận động viên" → Excel / Word / PDF\n'
    'Mỗi đơn vị: Kata cá nhân → Kata đồng đội → Kumite cá nhân → Kumite đồng đội (đã nhập lẫn lộn thứ tự)';

/// Three made-up units, each with entries of all four kinds, entered in no particular order.
void seedAthleteExportDemo(FakeRepository repo) {
  repo.clubList.add(const Club(id: 'c3', name: 'CLB Karate Mẫu Ba'));

  // categories typed in no particular order, as the live tournament had them
  const kataBoys = 'Kata cá nhân nam từ 11-15 tuổi';
  const kataGirls = 'Kata cá nhân nữ từ 11-15 tuổi';
  const kataTeam = 'Kata đồng đội nam từ 11-15 tuổi';
  const kumite40 = 'Kumite cá nhân nam từ 11-15 tuổi 40kg';
  const kumite45 = 'Kumite cá nhân nam từ 11-15 tuổi 45kg';
  const kumiteTeam = 'Kumite đồng đội nam từ 11-15 tuổi';
  const age = AgeGroup('Từ 11-15 tuổi', minAge: 11, maxAge: 15);
  repo.tournamentList
    ..clear()
    ..add(Tournament(
      id: 't1',
      name: 'Giải mẫu Karate các CLB mở rộng năm 2027',
      startDate: DateTime(2027, 3, 20),
      days: 2,
      location: 'Nhà thi đấu mẫu',
      registrationDeadline: DateTime(2027, 3, 5, 23, 59),
      categories: const [kumiteTeam, kumite45, kataTeam, kataGirls, kumite40, kataBoys],
      categoryAges: const {kumiteTeam: age, kumite45: age, kataTeam: age, kataGirls: age, kumite40: age, kataBoys: age},
      categoryKinds: const {kataTeam: CategoryKind.team4, kumiteTeam: CategoryKind.team4},
      feeIndividual1: 200000,
      feeIndividual2: 100000,
      feeTeam4: 400000,
    ));

  var n = 0;
  Registration reg(String club, String name, String category, {String gender = 'Nam', int? team}) => Registration(
        id: 'r${++n}',
        tournamentId: 't1',
        clubId: club,
        fullName: name,
        birthYear: 2012,
        gender: gender,
        category: category,
        teamNo: team,
        createdAt: DateTime(2027, 1, 1, 0, n),
      );
  repo.registrationList.addAll([
    // Quang Trung Karate, entered team first, kumite before kata
    reg('c1', 'Lê Văn Ba', kumiteTeam, team: 1),
    reg('c1', 'Võ Văn Năm', kumiteTeam, team: 1),
    reg('c1', 'Đỗ Văn Sáu', kumiteTeam, team: 1),
    reg('c1', 'Nguyễn Văn Một', kumite40),
    reg('c1', 'Phạm Văn Bốn', kumite45),
    reg('c1', 'Lê Văn Ba', kataTeam, team: 1),
    reg('c1', 'Phạm Văn Bốn', kataTeam, team: 1),
    reg('c1', 'Nguyễn Văn Một', kataTeam, team: 1),
    reg('c1', 'Trần Thị Hai', kataGirls, gender: 'Nữ'),
    reg('c1', 'Nguyễn Văn Một', kataBoys),
    // Karate Center
    reg('c2', 'Hoàng Văn Bảy', kumite45),
    reg('c2', 'Bùi Văn Tám', kataBoys),
    reg('c2', 'Hoàng Văn Bảy', kumiteTeam, team: 1),
    reg('c2', 'Bùi Văn Tám', kumiteTeam, team: 1),
    reg('c2', 'Mai Văn Chín', kumiteTeam, team: 1),
    reg('c2', 'Hoàng Văn Bảy', kataTeam, team: 1),
    reg('c2', 'Bùi Văn Tám', kataTeam, team: 1),
    reg('c2', 'Mai Văn Chín', kataTeam, team: 1),
    reg('c2', 'Đinh Thị Mười', kataGirls, gender: 'Nữ'),
    // CLB Karate Mẫu Ba
    reg('c3', 'Tạ Văn Mười Một', kumite40),
    reg('c3', 'Lý Văn Mười Hai', kumiteTeam, team: 1),
    reg('c3', 'Tạ Văn Mười Một', kumiteTeam, team: 1),
    reg('c3', 'Hồ Văn Mười Ba', kumiteTeam, team: 1),
    reg('c3', 'Lý Văn Mười Hai', kataBoys),
    reg('c3', 'Hồ Văn Mười Ba', kataBoys),
    reg('c3', 'Lý Văn Mười Hai', kataTeam, team: 1),
    reg('c3', 'Tạ Văn Mười Một', kataTeam, team: 1),
    reg('c3', 'Hồ Văn Mười Ba', kataTeam, team: 1),
  ]);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedAthleteExportDemo(repo);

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
}
