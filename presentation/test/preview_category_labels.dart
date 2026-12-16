// Local preview of category labels without the age group when the name already gives it. Made-up
// demo tournament with the 43 category names and age groups of a real one, as they were typed. It
// starts signed in as the coach on "Giải đấu" (registration form and the list of entries).
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_category_labels.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập HLV trên "Giải đấu": form đăng ký (chọn giới tính, năm sinh để lọc) và "Danh sách đã đăng ký".\n'
    'Master: ${FakeRepository.masterEmail} (Quản trị viên → Giải đấu → Tổng quan, Kết quả)';

/// Category → age group (name, min, max), as the real tournament has them.
const _ages = <String, (String, int?, int?)>{
  'Kata cá nhân nam lứa tuổi trên 15': ('Trên 15', 15, null),
  'Kata cá nhân nam từ 11-15 tuổi': ('từ 11 đên 15 tuổi', 11, 15),
  'Kata cá nhân nữ lứa tuổi trên 15': ('Trên 15', 15, null),
  'Kata cá nhân nữ từ 11-15 tuổi': ('từ 11 đên 15 tuổi', 11, 15),
  'Kata đồng đội nam trên 15 tuổi': ('trên 15', 15, null),
  'Kata đồng đội nam từ 11-15 tuổi': ('từ 11 đên 15 tuổi', 11, 15),
  'Kata đồng đội nữ trên 15 tuổi': ('trên 15', 15, null),
  'Kata đồng đội nữ từ 11-15 tuổi': ('11-15', 11, 15),
  'Kumite cá nhân nam đến 10 35kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nam đến 10 40kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nam đến 10 45kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nam đến 10 trên 45kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nam đến 10 tuổi 30kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nam trên 15 tuổi 40kg': ('trên 15', 15, null),
  'Kumite cá nhân nam trên 15 tuổi 45kg': ('trên 15', 15, null),
  'Kumite cá nhân nam trên 15 tuổi 50kg': ('trên 15', 15, null),
  'Kumite cá nhân nam trên 15 tuổi 55kg': ('trên 15', 15, null),
  'Kumite cá nhân nam trên 15 tuổi 60kg': ('trên 15', 15, null),
  'Kumite cá nhân nam trên 15 tuổi trên 60kg': ('trên 15', 15, null),
  'Kumite cá nhân nam từ 11-15 tuổi 35kg': ('từ 11 đên 15 tuổi', 11, 15),
  'Kumite cá nhân nam từ 11-15 tuổi 40kg': ('từ 11 đên 15 tuổi', 11, 15),
  'Kumite cá nhân nam từ 11-15 tuổi 45kg': ('từ 11 đên 15 tuổi', 11, 15),
  'Kumite cá nhân nam từ 11-15 tuổi 50kg': ('từ 11 đên 15 tuổi', 11, 15),
  'Kumite cá nhân nam từ 11-15 tuổi trên 50kg': ('từ 11 đên 15 tuổi', 11, 15),
  'Kumite cá nhân nữ đến 10 tuổi 25kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nữ đến 10 tuổi 30kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nữ đến 10 tuổi 35kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nữ đến 10 tuổi 40kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nữ đến 10 tuổi trên 40kg': ('Đến 10 tuổi', null, 10),
  'Kumite cá nhân nữ trên 15 tuổi 35kg': ('trên 15', 15, null),
  'Kumite cá nhân nữ trên 15 tuổi 40kg': ('trên 15', 15, null),
  'Kumite cá nhân nữ trên 15 tuổi 45kg': ('trên 15', 15, null),
  'Kumite cá nhân nữ trên 15 tuổi 50kg': ('trên 15', 15, null),
  'Kumite cá nhân nữ trên 15 tuổi trên 50kg': ('trên 15', 15, null),
  'Kumite cá nhân nữ từ 11-15 tuổi 30kg': ('11-15', 11, 15),
  'Kumite cá nhân nữ từ 11-15 tuổi 35kg': ('11-15', 11, 15),
  'Kumite cá nhân nữ từ 11-15 tuổi 40kg': ('11-15', 11, 15),
  'Kumite cá nhân nữ từ 11-15 tuổi 45kg': ('11-15', 11, 15),
  'Kumite cá nhân nữ từ 11-15 tuổi trên 45kg': ('11-15', 11, 15),
  'Kumite đồng đội nam trên 15 tuổi': ('trên 15', 15, null),
  'Kumite đồng đội namtừ 11-15 tuổi': ('11-15', 11, 15),
  'Kumite đồng đội nữ trên 15 tuổi': ('trên 15', 15, null),
  'Kumite đồng đội nữ từ 11-15 tuổi': ('11-15', 11, 15),
};

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  const seven = {'Kumite đồng đội nam trên 15 tuổi', 'Kumite đồng đội namtừ 11-15 tuổi'};
  // read as the app reads it from the database
  final demo = Tournament.fromJson({
    'id': 't9',
    'name': 'Giải mẫu Karate mở rộng (43 nội dung)',
    'start_date': '2027-03-20',
    'days': 2,
    'location': 'Nhà thi đấu mẫu',
    'registration_deadline': '2027-03-05T16:59:00Z',
    'categories': _ages.keys.toList(),
    'category_ages': {
      for (final e in _ages.entries) e.key: {'name': e.value.$1, 'min': e.value.$2, 'max': e.value.$3},
    },
    'category_kinds': {
      for (final c in _ages.keys)
        if (c.contains('đồng đội')) c: seven.contains(c) ? 'team7' : 'team4',
    },
    'category_genders': {for (final c in _ages.keys) c: c.contains(' nữ ') ? 'Nữ' : 'Nam'},
  });
  repo.tournamentList
    ..clear()
    ..add(demo);
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't9', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2014, gender: 'Nam', category: 'Kumite cá nhân nam từ 11-15 tuổi 40kg'),
    Registration(id: 'r2', tournamentId: 't9', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2014, gender: 'Nam', category: 'Kata cá nhân nam từ 11-15 tuổi'),
    Registration(id: 'r3', tournamentId: 't9', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ', category: 'Kumite đồng đội nữ từ 11-15 tuổi', teamNo: 1),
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
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.tournaments);
}
