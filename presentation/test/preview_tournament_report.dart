// Local preview of "Báo cáo gửi Liên đoàn" (the organisers' report on a tournament);
// made-up demo data, no Supabase, nothing leaves the browser. It
// starts signed in as the thư ký giải on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_tournament_report.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đang là thư ký giải\n'
    'Trên khung giải, bấm "Báo cáo gửi Liên đoàn"\n'
    'Xem phía Văn phòng: đăng nhập ketoan, mật khẩu secret123';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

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
  await state.signIn('tk.giai', FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
}
