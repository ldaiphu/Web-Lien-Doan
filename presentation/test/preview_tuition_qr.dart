// Local preview of the tuition QR codes, on made-up demo data: no Supabase, nothing leaves the browser.
// It starts signed in as the Trưởng CLB of a VIP club on "Hồ sơ thành viên": "Quản lý" → "Học phí".
// The bank account is not real: do not transfer to it.
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_tuition_qr.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'tuition_qr_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu, tài khoản ngân hàng không có thật · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB (VIP): $tuitionHeadLogin  ·  Admin: ${FakeRepository.masterEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(tuitionQrDemo(account: const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU')));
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
  await state.signIn(tuitionHeadLogin, FakeRepository.password);
  state.go(AppPage.athletes);
}
