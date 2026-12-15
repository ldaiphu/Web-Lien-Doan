// Local preview of the categories in their automatic order (Kata before Kumite, individual before
// team, youngest age group first, men before women, light to heavy). Made-up demo data, with a
// list of 43 categories typed in no particular order, as a real tournament had them. It starts
// signed in as the master on "Quản trị viên"; the coach sees the registration form.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_category_order.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Master: tab "Giải đấu" → "Chỉnh sửa" giải mẫu → bước 2 "Nội dung thi đấu"\n'
    'HLV (${FakeRepository.coachEmail}): trang "Giải đấu" → form đăng ký, "Đăng ký theo bảng"';

/// The order a tournament's admin typed them in (kept as it was, to show the sorting).
const _typed = [
  'Kumite cá nhân nam đến 10 tuổi 30kg', 'Kumite cá nhân nam đến 10 35kg', 'Kumite cá nhân nam đến 10 40kg',
  'Kumite cá nhân nam đến 10 45kg', 'Kumite cá nhân nam đến 10 trên 45kg', 'Kata cá nhân nam từ 11-15 tuổi',
  'Kata đồng đội nam 11-15 tuổi', 'Kumite cá nhân nam lứa 11-15 tuổi 45kg', 'Kumite cá nhân nam lứa 11-15 tuổi 35kg',
  'Kumite cá nhân nam lứa 11-15 tuổi 40kg', 'Kumite cá nhân nam lứa 11-15 tuổi 50kg', 'Kumite cá nhân nam lứa 11-15 tuổi trên 50kg',
  'Kata cá nhân nữ lứa 11-15 tuổi', 'Kata đồng đội nữ 11-15 tuổi', 'Kumite đồng đội nữ 11-15 tuổi',
  'Kumite cá nhân nữ lứa 11-15 tuổi 30kg', 'Kumite cá nhân nữ lứa 11-15 tuổi 35kg', 'Kumite cá nhân nữ lứa 11-15 tuổi 40kg',
  'Kumite cá nhân nữ lứa 11-15 tuổi 45kg', 'Kumite cá nhân nữ lứa 11-15 tuổi trên 45kg', 'Kumite đồng đội nam lứa 11-15 tuổi',
  'Kumite đồng đội nam trên 15 tuổi', 'Kumite đồng đội nữ trên 15 tuổi', 'Kata đồng đội nữ trên 15 tuổi',
  'Kata đồng đội nam trên 15 tuổi', 'Kumite cá nhân nam trên 15 tuổi 40kg', 'Kumite cá nhân nam trên 15 tuổi 45kg',
  'Kumite cá nhân nam trên 15 tuổi 50kg', 'Kumite cá nhân nam trên 15 tuổi 55kg', 'Kumite cá nhân nam trên 15 tuổi 60kg',
  'Kumite cá nhân nam trên 15 tuổi trên 60kg', 'Kumite cá nhân nữ trên 15 tuổi 35kg', 'Kumite cá nhân nữ trên 15 tuổi 40kg',
  'Kumite cá nhân nữ trên 15 tuổi 45kg', 'Kumite cá nhân nữ trên 15 tuổi 50kg', 'Kumite cá nhân nữ trên 15 tuổi trên 50kg',
  'Kumite cá nhân nữ đến 10 tuổi 30kg', 'Kumite cá nhân nữ đến 10 tuổi 25kg', 'Kumite cá nhân nữ đến 10 tuổi 35kg',
  'Kumite cá nhân nữ đến 10 tuổi 40kg', 'Kumite cá nhân nữ đến 10 tuổi trên 40kg', 'Kata cá nhân nam lứa tuổi trên 15',
  'Kata cá nhân nữ lứa tuổi trên 15',
];

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();

  Map<String, Object?> age(String c) => c.contains('đến 10')
      ? {'name': 'Đến 10 tuổi', 'min': null, 'max': 10}
      : (c.contains('11-15') ? {'name': '11-15', 'min': 11, 'max': 15} : {'name': 'trên 15', 'min': 15, 'max': null});
  const seven = {'Kumite đồng đội nam trên 15 tuổi', 'Kumite đồng đội nam lứa 11-15 tuổi'};
  // read as the app reads it from the database, so the order is the one the site will show
  final demo = Tournament.fromJson({
    'id': 't9',
    'name': 'Giải mẫu Karate mở rộng (43 nội dung)',
    'start_date': '2027-03-20',
    'days': 2,
    'location': 'Nhà thi đấu mẫu',
    'registration_deadline': '2027-03-05T16:59:00Z',
    'categories': _typed,
    'category_ages': {for (final c in _typed) c: age(c)},
    'category_kinds': {
      for (final c in _typed)
        if (c.contains('đồng đội')) c: seven.contains(c) ? 'team7' : 'team4',
    },
    'category_genders': {for (final c in _typed) c: c.contains(' nữ ') ? 'Nữ' : 'Nam'},
  });
  repo.tournamentList
    ..clear()
    ..add(demo);
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't9', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2014, gender: 'Nam', category: 'Kumite cá nhân nam lứa 11-15 tuổi 40kg'),
    Registration(id: 'r2', tournamentId: 't9', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2014, gender: 'Nam', category: 'Kata cá nhân nam từ 11-15 tuổi'),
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
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
}
