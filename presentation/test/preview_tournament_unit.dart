// Local preview of "Thêm đơn vị tham gia giải" on made-up demo data: no Supabase, nothing leaves
// the browser. It starts signed in as the thư ký giải on "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_tournament_unit.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập Thư ký giải (tk.giai) trên "Giải đấu": bấm "Thêm đơn vị tham gia giải" ở thanh "đang xem".\n'
    'Thử gõ "karate" hoặc "vo duong mau" để thấy gợi ý đơn vị đã có. Master: ${FakeRepository.masterEmail} · Kế toán: ketoan';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.clubList
    ..clear()
    ..addAll([
      Club(id: 'c1', name: 'CLB Karate Mẫu', accessCode: FakeRepository.validCode, codeExpiresAt: DateTime(2099)),
      const Club(id: 'c2', name: 'CLB Karate Thử Nghiệm'),
      const Club(id: 'c3', name: 'Võ đường Mẫu'),
      // an outside unit that signed up for the tournament on the site
      const Club(id: 'c4', name: 'Đội Karate Ví Dụ', guest: true, guestTournamentId: 't1'),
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
  await state.signIn('tk.giai', FakeRepository.password);
  state.go(AppPage.tournaments);
}
