// Local preview of the mat scoreboard ("Bảng điểm thi đấu": kumite by WKF points, kata by flags),
// on made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_scoreboard.dart
// Control: http://localhost:5604/bang-diem?giai=t1   Big screen: http://localhost:5604/bang-diem/man-hinh
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đang đăng nhập Master';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.clubList.addAll(const [
    Club(id: 'c3', name: 'CLB Karate Mẫu Hòa Bình'),
    Club(id: 'c4', name: 'CLB Karate Mẫu Bình Minh'),
  ]);
  const categories = ['Kumite nam -55kg', 'Kumite nữ -50kg', 'Kata cá nhân nam', 'Kata cá nhân nữ', 'Kumite đồng đội nam'];
  repo.tournamentList[0] = Tournament(
    id: 't1',
    name: 'Giải vô địch các CLB Karate mẫu năm 2026',
    startDate: DateTime(2026, 12, 20),
    days: 2,
    location: 'Nhà thi đấu mẫu',
    categories: categories,
    categoryKinds: const {'Kumite đồng đội nam': CategoryKind.team4},
    categoryAges: const {
      'Kumite nam -55kg': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
      'Kumite nữ -50kg': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
    },
    registrationDeadline: DateTime(2026, 12, 10),
  );
  const people = {
    'Kumite nam -55kg': [('Phạm Minh Khang', 'c1'), ('Võ Gia Bảo', 'c2'), ('Đặng Quốc Huy', 'c3'), ('Bùi Đức Anh', 'c4'), ('Lý Hoàng Nam', 'c1')],
    'Kumite nữ -50kg': [('Lê Thị Mỹ Duyên', 'c2'), ('Ngô Bảo Ngọc', 'c3'), ('Trịnh Thu Hà', 'c4'), ('Mai Thảo Vy', 'c1')],
    'Kata cá nhân nam': [('Đỗ Minh Trí', 'c1'), ('Hồ Văn Tâm', 'c3'), ('Tạ Quang Vinh', 'c4')],
    'Kata cá nhân nữ': [('Hồ Ngọc Lan', 'c2'), ('Tạ Khánh Linh', 'c3'), ('Phan Thu Trang', 'c4')],
  };
  var n = 0;
  for (final MapEntry(key: category, value: list) in people.entries) {
    for (final (name, club) in list) {
      repo.registrationList.add(Registration(
        id: 'sb${n++}',
        tournamentId: 't1',
        clubId: club,
        fullName: name,
        birthYear: 2012,
        gender: category.contains('nữ') ? 'Nữ' : 'Nam',
        category: category,
      ));
    }
  }
  for (final club in const ['c1', 'c3']) {
    for (var i = 0; i < 3; i++) {
      repo.registrationList.add(Registration(
        id: 'sb${n++}',
        tournamentId: 't1',
        clubId: club,
        fullName: 'VĐV đồng đội ${i + 1}',
        birthYear: 2008,
        gender: 'Nam',
        category: 'Kumite đồng đội nam',
        teamNo: 1,
      ));
    }
  }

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
  // the master on "Giải đấu", unless the address opens the scoreboard
  if (Uri.base.path == '/' || Uri.base.path.isEmpty) state.go(AppPage.tournaments);
}
