// Local preview of the first eight suggestions from the user review (forgot password, username in
// the club bar, the floating button, "Tổng quan", the sign-up phone, attendance, phone figures,
// the admin link), on made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_quick_fixes.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB (VIP, điểm danh): truong.clb  ·  Master: ${FakeRepository.masterEmail}\n'
    'Đăng ký Trưởng CLB mới: mã TRDEMO26';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
  repo.vips['u-${loginToEmail('truong.clb')}'] = DateTime.now().add(const Duration(days: 30));
  repo.headInviteList.add(HeadInvite(id: 'i-demo', fullName: 'Trần Thị Mẫu', code: 'TRDEMO26', expiresAt: DateTime(2099)));
  // a made-up Zalo number (retired prefix), so "Nhắn Zalo admin" shows in "Quên mật khẩu"
  repo.federation = FederationInfo(
    address: repo.federation.address,
    phone: repo.federation.phone,
    workingHours: repo.federation.workingHours,
    zalo: '0123 456 789',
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
}
