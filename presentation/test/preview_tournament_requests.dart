// Local preview of "Xin tổ chức giải", the office's approval with the next decision number, the
// book of decision numbers and "Sao lưu toàn bộ dữ liệu", on made-up demo data: no Supabase,
// nothing leaves the browser. It starts signed in as the thư ký giải (tk.giai) on "Quản trị viên",
// where each tournament row has "Quyết định của giải".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_tournament_requests.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu\n'
    'Quản trị viên → Giải đấu → "Quyết định của giải" trên khung giải\n'
    'Đăng nhập (mật khẩu secret123): tk.giai (thư ký giải) · ketoan (Văn phòng)\n'
    '${FakeRepository.coachEmail} (CLB) · ${FakeRepository.masterEmail} (admin)';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  final now = DateTime.now();
  repo.tournamentRequestList.addAll([
    TournamentRequest(
      id: 'treq-demo1',
      clubId: 'c1',
      name: 'Giải Karate các CLB mở rộng mẫu',
      startDate: DateTime(now.year + 1, 4, 18),
      days: 2,
      location: 'Nhà thi đấu Mẫu, số 1 đường Mẫu',
      commune: kLamDongCommunes.first,
      expectedAthletes: 180,
      categories: 'Kata cá nhân nam, nữ các lứa tuổi\nKumite cá nhân nam, nữ theo hạng cân\nKata đồng đội',
      createdAt: now.subtract(const Duration(days: 2)),
    ),
    TournamentRequest(
      id: 'treq-demo2',
      clubId: 'c2',
      name: 'Giải Karate thiếu nhi mẫu',
      startDate: DateTime(now.year + 1, 6, 1),
      location: 'Sân vận động Mẫu',
      expectedAthletes: 90,
      createdAt: now.subtract(const Duration(days: 1)),
    ),
  ]);
  repo.decisionSeries[now.year] = 12;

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
