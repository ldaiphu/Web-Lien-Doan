// Local preview of "Bốc thăm & sơ đồ": draws per category, the sheets printed like SET's, bout
// results, and publishing to the units. Made-up demo data: no Supabase, nothing leaves the browser.
// It starts signed in as the master on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_brackets.dart
import 'package:data/data.dart';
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
    'Nội dung từ 5 VĐV có seed mẫu: in ra thấy "(*1)", "(*2)"… như SET; "Gắn số seed" để đổi rồi bốc lại\n'
    '"Mở màn hình 2 (hoạt ảnh bốc thăm)" → kéo cửa sổ sang màn hình khác → "Chiếu lên màn hình 2" (nút loa bật/tắt tiếng)\n'
    '"Nhập kết quả trận": chọn AKA/AO thắng, hoặc "Mở bảng điểm" để chấm rồi "Ghi kết quả vào sơ đồ"\n'
    '"Công bố sơ đồ cho đơn vị", rồi Đăng xuất và đăng nhập ${FakeRepository.coachEmail} / ${FakeRepository.password}: trang Giải đấu → "Sơ đồ thi đấu"';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
  // made-up seeds: the first entrants of each individual category with at least 5 people
  final t = repo.tournamentList.firstWhere((t) => t.id == 't9');
  for (final c in t.categories.where((c) => !t.isTeam(c))) {
    final regs = repo.registrationList.where((r) => r.tournamentId == 't9' && r.category == c).toList();
    if (regs.length < 5) continue;
    for (var i = 0; i < regs.length ~/ 3; i++) {
      repo.entrySeedList.add(EntrySeed(registrationId: regs[i].id!, tournamentId: 't9', category: c, seed: i + 1));
    }
  }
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
