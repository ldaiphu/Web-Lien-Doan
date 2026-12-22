// Local preview: the home page with no built-in photo or slogan, and the sign-up window without
// tournament codes (Trưởng CLB by name and phone, or a tournament account for a unit outside the
// federation). Made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_signup_guest.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · trang chủ chưa có ảnh, chưa có slogan\n'
    '"Đăng ký tài khoản" → Trưởng CLB: Trần Thị Mẫu · 0123 456 789  ·  hoặc "Tài khoản giải đấu"';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.headInviteList.add(HeadInvite(id: 'i-demo', fullName: 'Trần Thị Mẫu', phone: '0123 456 789'));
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
}
