// Local preview of "Thay đổi từ lần xuất trước" (SET) and the weigh-in tolerance for women.
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên", with an athletes file "exported" three days ago that differs from the entries now.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_set_changes.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_set_export.dart' show seedSetDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → "Xuất danh sách" trên dòng giải mẫu → dòng "File CSV cho phần mềm SET":\n'
    '"Thay đổi từ lần xuất trước" (lần xuất mẫu cách đây 3 ngày: 1 thêm, 1 rút, 1 đổi nội dung)\n'
    'Cân ký: "Danh sách tổng đăng ký" → chọn giải → "Cân ký trên web": dòng dung sai nam và nữ\n'
    'Tạo giải từ điều lệ: "Tạo giải đấu" → "Tải điều lệ" (file điều lệ có dòng dung sai và số VĐV tối thiểu)';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedSetDemo(repo);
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

  // the file as it was "exported" three days ago: one entry came later, one person has withdrawn
  // since, and one moved class after the weigh-in
  final t = state.tournaments.first;
  final now = SetEntryExport.of(t, state.registrations, unitName: (u) => state.unitName(t.id, u)).rows;
  final before = [for (final l in now.skip(1)) [...l]];
  final moved = before.indexWhere((l) => l[7].contains('Kumite cá nhân'));
  if (moved >= 0) before[moved][7] = '${before[moved][7]} (hạng cũ)';
  before.add([...now.first]
    ..[3] = 'Thử'
    ..[4] = 'Hoàng Văn');
  repo.setExportList[t.id!] = SetExportSnapshot(lines: before, exportedAt: DateTime.now().subtract(const Duration(days: 3)));
  state.go(AppPage.admin);
}
