// Local preview of the VIP plans with their prices and of the website fee in "Xin tổ chức giải", on
// made-up data: no Supabase. It starts signed in as a master on "VIP & phí web", with both
// features off as on the real site. What a Trưởng CLB sees, with buying VIP on:
//   /?xem=chua-vip (club without VIP), /?xem=vip (VIP club); add &tat for buying VIP off.
//   cd presentation && flutter run -d web-server --web-port 5607 -t test/preview_vip_plans.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'club_photos_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'CLB chưa VIP: $photosExpiredLogin  ·  CLB Gói 2: $photosHeadLogin  ·  Admin: ${FakeRepository.masterEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final asked = Uri.base.queryParameters;
  final club = switch (asked['xem']) { 'chua-vip' => photosExpiredLogin, 'vip' => photosHeadLogin, _ => null };
  final repo = clubPhotosDemo()..clubPhotoFiles.removeWhere((path, _) => path.startsWith('c2/'));
  // a made-up account: the QR code pays nobody
  repo.webAccount = const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');
  repo.webPriceList = WebPrices.standard.copyWith(vipOpen: club != null && !asked.containsKey('tat'));
  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        right: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.bottomRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
              child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
            ),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(club ?? FakeRepository.masterEmail, FakeRepository.password);
  // the first frame opens the page of the address
  await WidgetsBinding.instance.endOfFrame;
  club == null ? state.openAdminTab(kAdminTabWebFees) : state.go(AppPage.athletes);
}
