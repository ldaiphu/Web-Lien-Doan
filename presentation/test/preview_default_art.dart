// Local preview of the built-in pictures (2026-12-22): the tournament covers and A6 card backgrounds
// picked in step 4 of the tournament form, and the sign-in background picked in "Giao diện & Zalo".
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_default_art.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Master. Tab "Giao diện & Zalo": Nền trang đăng nhập (đăng xuất để xem).\n'
    'Tab "Giải đấu" > Chỉnh sửa > bước 4 "Ảnh & phôi thẻ": ảnh nền thẻ giải và nền thẻ A6 có sẵn. Trang "Giải đấu": 4 giải mẫu.';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  Tournament demo(String id, String name, DateTime start, {String cover = '', String background = ''}) => Tournament(
        id: id,
        name: name,
        startDate: start,
        days: 2,
        location: 'Nhà thi đấu mẫu',
        registrationOpensAt: DateTime(2026, 12, 1),
        registrationDeadline: start.subtract(const Duration(days: 10)),
        categories: const ['Kata cá nhân nam', 'Kata cá nhân nữ', 'Kumite cá nhân nam', 'Kumite cá nhân nữ'],
        cardLayout: CardLayout(cover: cover, background: background),
      );
  repo.tournamentList
    ..clear()
    ..addAll([
      demo('t1', 'Giải mẫu Karate các CLB mở rộng năm 2027', DateTime(2027, 3, 20), cover: 'kata', background: 'red'),
      demo('t2', 'Giải mẫu Karate trẻ mùa hè 2027', DateTime(2027, 6, 12), cover: 'podium', background: 'gold'),
      demo('t3', 'Giải mẫu quyền đồng đội 2027', DateTime(2027, 8, 7), cover: 'team-kata', background: 'mountain'),
      demo('t4', 'Giải mẫu giao hữu đầu năm 2027', DateTime(2027, 1, 16)),
    ]);
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn Mẫu Một', birthYear: 2013, gender: 'Nam', category: 'Kata cá nhân nam'),
    Registration(id: 'r2', tournamentId: 't2', clubId: 'c1', fullName: 'Trần Thị Mẫu Hai', birthYear: 2012, gender: 'Nữ', category: 'Kata cá nhân nữ'),
    Registration(id: 'r3', tournamentId: 't3', clubId: 'c1', fullName: 'Lê Văn Mẫu Ba', birthYear: 2010, gender: 'Nam', category: 'Kumite cá nhân nam'),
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
