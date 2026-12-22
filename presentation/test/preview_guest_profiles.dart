// Local preview of member profiles for units outside the federation, on made-up demo data: no
// Supabase, nothing leaves the browser. It starts signed in as a guest unit's tournament account on
// "Hồ sơ thành viên"; the thư ký giải (tk.giai) enters profiles for a unit it created.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_guest_profiles.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập tài khoản thi đấu của "Võ đường Karate Mẫu" (vo.duong.mau): "Hồ sơ thành viên" → "Thêm hồ sơ", rồi "Giải đấu".\n'
    'Thư ký giải: tk.giai → "Giải đấu", chọn đơn vị "Đội Karate Ví Dụ (ngoài LĐ)" ở thanh "đang xem" → "Hồ sơ của đơn vị".';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.clubList
    ..clear()
    ..addAll([
      Club(id: 'c1', name: 'CLB Karate Mẫu', accessCode: FakeRepository.validCode, codeExpiresAt: DateTime(2099)),
      const Club(id: 'c2', name: 'CLB Karate Thử Nghiệm'),
      // a unit the thư ký giải created for a list sent straight to the organisers
      const Club(id: 'c4', name: 'Đội Karate Ví Dụ', guest: true, guestTournamentId: 't1'),
    ]);
  await repo.registerCoach(
    username: 'vo.duong.mau',
    password: FakeRepository.password,
    fullName: 'Phan Thị Mẫu',
    phone: '0123 456 789',
    tournamentId: 't1',
    unitName: 'Võ đường Karate Mẫu',
  );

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
  await state.signIn('vo.duong.mau', FakeRepository.password);
  state.go(AppPage.athletes);
}
