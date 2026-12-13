// Local preview of "Đăng ký theo bảng" (several athletes in several categories at once), on
// made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_registration_grid.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn HLV CLB Quang Trung (${FakeRepository.coachEmail})  ·  Master: ${FakeRepository.masterEmail}\n'
    'Kéo xuống phần đăng ký → bấm "Đăng ký theo bảng"';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  const ages = {
    'Kata nhi đồng nam': AgeGroup('Nhi đồng', minAge: 9, maxAge: 11),
    'Kata nhi đồng nữ': AgeGroup('Nhi đồng', minAge: 9, maxAge: 11),
    'Kata thiếu niên nam': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
    'Kata thiếu niên nữ': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
    'Kumite nam -45kg': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
    'Kumite nữ -42kg': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
    'Kata trẻ': AgeGroup('Trẻ', minAge: 15, maxAge: 17),
  };
  repo.tournamentList[0] = Tournament(
    id: 't1',
    name: 'Giải vô địch các CLB Karate mẫu năm 2027',
    startDate: DateTime(2027, 3, 12),
    days: 2,
    location: 'Nhà thi đấu mẫu',
    categories: [...ages.keys, 'Kata đồng đội nam'],
    categoryAges: ages,
    categoryGenders: const {
      'Kata nhi đồng nam': 'Nam',
      'Kata nhi đồng nữ': 'Nữ',
      'Kata thiếu niên nam': 'Nam',
      'Kata thiếu niên nữ': 'Nữ',
      'Kumite nam -45kg': 'Nam',
      'Kumite nữ -42kg': 'Nữ',
    },
    categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
  );
  repo.athleteList.addAll(const [
    Athlete(id: 'd1', clubId: 'c1', fullName: 'Phạm Minh Khang', birthYear: 2014, gender: 'Nam', beltRank: 'Đai xanh lá'),
    Athlete(id: 'd2', clubId: 'c1', fullName: 'Lê Thị Mỹ Duyên', birthYear: 2013, gender: 'Nữ', beltRank: 'Đai cam'),
    Athlete(id: 'd3', clubId: 'c1', fullName: 'Võ Gia Bảo', birthYear: 2017, gender: 'Nam'),
    Athlete(id: 'd4', clubId: 'c1', fullName: 'Ngô Bảo Ngọc', birthYear: 2016, gender: 'Nữ'),
    Athlete(id: 'd5', clubId: 'c1', fullName: 'Đặng Quốc Huy', birthYear: 2012, gender: 'Nam', beltRank: 'Đai xanh dương'),
    Athlete(id: 'd6', clubId: 'c1', fullName: 'Hồ Chưa Ghi Giới Tính', birthYear: 2015),
  ]);
  // one entry made before, shown green and fixed in the grid
  repo.registrationList.add(const Registration(
    id: 'r-demo',
    tournamentId: 't1',
    clubId: 'c1',
    athleteId: 'd1',
    fullName: 'Phạm Minh Khang',
    birthYear: 2014,
    gender: 'Nam',
    category: 'Kata thiếu niên nam',
  ));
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
  // starts signed in as the demo coach, on "Giải đấu", so the example shows at once
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.tournaments);
}
