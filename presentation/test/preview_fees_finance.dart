// Local preview of fees with payment QR codes and the office's income and expense book, on made-up
// demo data: no Supabase, nothing leaves the browser. It starts signed in as the kế toán on "Quản trị
// viên". The bank accounts are not real: do not transfer to them.
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_fees_finance.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'fees_finance_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu, tài khoản ngân hàng không có thật · mật khẩu ${FakeRepository.password}\n'
    'Văn phòng: ketoan  ·  Thư ký giải: tk.giai  ·  Chủ tịch: ${FakeRepository.presidentLogin}\n'
    'Admin: ${FakeRepository.masterEmail}  ·  CLB Quang Trung: ${FakeRepository.coachEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(feesFinanceDemo());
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
  await state.signIn(loginToEmail('ketoan'), FakeRepository.password);
  state.go(AppPage.admin);
}
