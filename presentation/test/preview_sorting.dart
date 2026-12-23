// Local preview of the order of the member list and of a belt exam's candidates, on made-up demo data:
// no Supabase, nothing leaves the browser. It starts signed in as a coach on "Hồ sơ thành viên".
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_sorting.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'sorting_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'HLV: ${FakeRepository.coachEmail}  ·  Admin: ${FakeRepository.masterEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(sortingDemo());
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
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.athletes);
}
