// Local preview of "Biểu mẫu" (the wording of the site's papers);
// made-up demo data, no Supabase, nothing leaves the browser. It starts signed in as the office.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_forms.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đang là Văn phòng Liên đoàn\n'
    '1. "Xem mẫu"   2. "Sửa câu chữ" → "Xem thử" → "Lưu"\n'
    'Đăng nhập khác: tong.thu.ky (chỉ xem) · mật khẩu secret123';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  repo.users[loginToEmail('tong.thu.ky')] = (StaffRole.generalSecretary, null, null);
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
  await state.signIn('ketoan', FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Biểu mẫu');
}
