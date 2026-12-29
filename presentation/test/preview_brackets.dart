// Local preview of "Bốc thăm & sơ đồ": draws per category, the sheets printed like SET's, bout
// results, and publishing to the units. Made-up demo data: no Supabase, nothing leaves the browser.
// It starts signed in as the master on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_brackets.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;
import 'preview_schedule.dart' show seedScheduleDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → nút "Bốc thăm" trên dòng "Giải mẫu nhiều lứa tuổi" → "Bốc thăm … nội dung chưa bốc" → "Xem / in" hoặc "In tất cả sơ đồ"\n'
    '"Nhập kết quả trận": chọn AKA hoặc AO thắng; sơ đồ in lại có tên người thắng và huy chương\n'
    '"Công bố sơ đồ cho đơn vị", rồi Đăng xuất và đăng nhập ${FakeRepository.coachEmail} / ${FakeRepository.password}: trang Giải đấu → "Sơ đồ thi đấu"';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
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
  state.pickAdminTab('Giải đấu');
}
