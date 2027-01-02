// Local preview of "Danh sách trọng tài", a tournament's referees and the report that counts them;
// made-up demo data, no Supabase, nothing leaves the browser. It
// starts signed in as the thư ký giải on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_referees.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đang là admin Liên đoàn\n'
    '1. "Danh sách trọng tài"   2. Trên khung giải: "Trọng tài"   3. "Báo cáo gửi Liên đoàn"\n'
    'Đăng nhập khác: tk.giai, ketoan · mật khẩu secret123';

const _people = [
  ('Trọng Tài Mẫu Một', RefereeLevel.international, 'Kata A, Kumite phụ A, Kumite chính A'),
  ('Trọng Tài Mẫu Hai', RefereeLevel.national, 'Kata A, Kumite phụ A, Kumite chính B'),
  ('Trọng Tài Mẫu Ba', RefereeLevel.national, 'Kumite phụ B'),
  ('Trọng Tài Mẫu Bốn', RefereeLevel.national, 'Kata B'),
  ('Trọng Tài Mẫu Năm', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Sáu', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Bảy', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Tám', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Chín', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Mười', RefereeLevel.provincial, ''),
  ('Trọng Tài Mẫu Mười Một', RefereeLevel.none, ''),
  ('Trọng Tài Mẫu Mười Hai', RefereeLevel.none, ''),
];

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  for (final (i, p) in _people.indexed) {
    repo.refereeList.add(Referee(
      id: 'tt${i + 1}',
      fullName: p.$1,
      birthYear: 1975 + i,
      unit: 'CLB Karate Mẫu ${1 + i % 3}',
      level: p.$2,
      licence: p.$3,
      phone: '0123 456 ${700 + i}',
    ));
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
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
}
