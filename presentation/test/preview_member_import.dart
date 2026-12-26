// Local preview of "Nhập từ Excel" on "Hồ sơ thành viên", on made-up demo data: no Supabase, nothing
// leaves the browser. It starts signed in as the master with a club picked on "Hồ sơ thành
// viên"; the coach has no such button.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_member_import.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'HLV: ${FakeRepository.coachEmail}  ·  Admin: ${FakeRepository.masterEmail}\n'
    '"Nhập từ Excel" → "Chọn tệp Excel": tệp mẫu có ảnh, hoặc "Tải tệp mẫu" rồi chèn ảnh vào cột cuối.';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(FakeRepository());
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
  state.adminClubId = 'c1';
  state.go(AppPage.athletes);
}
