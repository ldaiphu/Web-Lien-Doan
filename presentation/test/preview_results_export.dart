// Local preview of the results sheet ("Kết quả thi đấu"): a numbered heading per category in the
// order its results were entered, then Huy chương vàng, bạc, đồng, đồng, each team member on a row
// of their own.
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_results_export.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_athlete_export.dart' show seedAthleteExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → "Xuất danh sách" trên dòng giải mẫu → "Kết quả thi đấu" → Excel / Word / PDF\n'
    'hoặc "Kết quả & trao huy chương" → "Xuất kết quả"\n'
    'Thứ tự nội dung = thứ tự đã nhập kết quả: Kumite 40kg → Kata cá nhân nam → Kumite đồng đội → …\n'
    '"In lên phôi": 2 giấy Kumite 40kg đã in nên không được chọn sẵn; bấm In / Tải PDF để đánh dấu đã in';

/// The athlete export demo, plus results: some categories with all four places, some with fewer,
/// one with none yet.
void seedResultsExportDemo(FakeRepository repo) {
  seedAthleteExportDemo(repo);
  const units = {'c1': 'Quang Trung Karate', 'c2': 'Karate Center', 'c3': 'CLB Karate Mẫu Ba'};
  var n = 0;
  void win(String category, int place, String reg) {
    final r = repo.registrationList.firstWhere((x) => x.id == reg);
    final team = r.teamNo != null;
    repo.resultList.add(TournamentResult(
      id: 'res${++n}',
      tournamentId: 't1',
      category: category,
      place: place,
      registrationId: r.id,
      clubId: r.clubId,
      fullName: team ? 'Đồng đội ${units[r.clubId]}' : r.fullName,
      clubName: units[r.clubId],
      // a minute apart, in the order of the calls below, before anything entered in the preview
      enteredAt: DateTime(2026, 1, 10, 9).add(Duration(minutes: n)),
    ));
  }

  // Entered as the bouts ended, not in the tournament's order: Kumite 40kg first, then Kata cá nhân
  // nam, ... (r numbers as seedAthleteExportDemo enters them)
  win('Kumite cá nhân nam từ 11-15 tuổi 40kg', 1, 'r20');
  win('Kumite cá nhân nam từ 11-15 tuổi 40kg', 2, 'r4');
  win('Kata cá nhân nam từ 11-15 tuổi', 1, 'r10');
  win('Kata cá nhân nam từ 11-15 tuổi', 2, 'r12');
  win('Kata cá nhân nam từ 11-15 tuổi', 3, 'r24');
  win('Kata cá nhân nam từ 11-15 tuổi', 4, 'r25');
  win('Kumite đồng đội nam từ 11-15 tuổi', 1, 'r1');
  win('Kumite đồng đội nam từ 11-15 tuổi', 2, 'r21');
  win('Kumite đồng đội nam từ 11-15 tuổi', 3, 'r13');
  win('Kata cá nhân nữ từ 11-15 tuổi', 1, 'r9');
  win('Kata cá nhân nữ từ 11-15 tuổi', 2, 'r19');
  win('Kata đồng đội nam từ 11-15 tuổi', 1, 'r16');
  win('Kata đồng đội nam từ 11-15 tuổi', 2, 'r6');
  win('Kata đồng đội nam từ 11-15 tuổi', 3, 'r26');
  // Kumite 45kg: no results yet
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  // the first category's two forms were printed earlier, on another computer
  repo.printMarks['t1'] = {
    'res1|Tạ Văn Mười Một': DateTime(2026, 1, 10, 9, 30),
    'res2|Nguyễn Văn Một': DateTime(2026, 1, 10, 9, 30),
  };

  // typed with combining marks ("Unicode tổ hợp"), as many live names are: the PDF must print the
  // marks in place
  repo.resultList.add(TournamentResult(
    id: 'res-nfd',
    tournamentId: 't1',
    category: 'Kumite cá nhân nam từ 11-15 tuổi 45kg',
    place: 1,
    clubId: 'c3',
    fullName: 'Phu\u031Bo\u031Bng Thi\u0323 Nguye\u0302\u0303n',
    clubName: 'CLB Karate Đa\u0323 Te\u0309h',
    enteredAt: DateTime(2026, 1, 10, 10),
  ));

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
