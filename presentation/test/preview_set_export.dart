// Local preview of "Tải CSV cho SET": the tournament's athletes as a CSV file that Sportdata SET
// imports ("Import" panel → "Import Athlete Entry").
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_set_export.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_athlete_export.dart' show seedAthleteExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → "Xuất danh sách" trên dòng giải mẫu → "File CSV cho phần mềm SET":\n'
    'Nội dung · Vận động viên · Cán bộ (hoặc chọn giải trong "Danh sách tổng đăng ký")\n'
    'Nhập vào SET, thẻ "Import": Import Categories (for Athletes) → Import Athlete Entry →\n'
    'Import Coach, Referee, Official Entry (sao lưu thư mục database trước)';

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
