// Local preview of "Nhập kết quả từ SET": the medals Sportdata SET recorded (ket-qua-SET.csv, made by
// the tool the dialog downloads) matched to the registrations and saved as the results.
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_set_results.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_athlete_export.dart' show seedAthleteExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu (như giải thử đã nhập vào SET) · đã đăng nhập Master\n'
    'Tab "Giải đấu" → "Kết quả & trao huy chương" → "Nhập kết quả từ SET"\n'
    '"Tải công cụ xuất kết quả (.bat)" → chép vào thư mục SET → đóng SET → bấm đúp → chọn ket-qua-SET.csv';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedAthleteExportDemo(repo);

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
}
