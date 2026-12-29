// Local preview of "Kho ảnh" of VIP clubs, on drawn pictures: no Supabase, nothing leaves the browser.
// It starts signed in as the Trưởng CLB of a VIP club on "Hồ sơ thành viên": "Quản lý" → "Kho ảnh".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_vip_photos.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'club_photos_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB (VIP): $photosHeadLogin  ·  HLV: $photosCoachLogin  ·  VIP hết hạn: $photosExpiredLogin  ·  Admin: ${FakeRepository.masterEmail}\n'
    'Thử đăng ký Trưởng CLB: Lê Thị Mới, 0909123456';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(clubPhotosDemo());
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        right: 8,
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
  await state.signIn(photosHeadLogin, FakeRepository.password);
  state.go(AppPage.athletes);
}
