// Local preview of results kept from all but masters 7 days after a tournament, on made-up demo data:
// no Supabase, nothing leaves the browser. One tournament ended 3 days ago (results shown to everyone),
// the other in June (results only for masters).
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_results_archived.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đang xem như khách: chỉ thấy kết quả giải vừa kết thúc 3 ngày; giải trẻ tháng 6 đã ẩn\n'
    'admin Liên đoàn: ${FakeRepository.masterEmail} (thấy cả hai, giải tháng 6 có dòng "Đã ẩn với mọi người")';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.clubList.addAll(const [
    Club(id: 'c3', name: 'CLB Karate Mẫu Hòa Bình'),
    Club(id: 'c4', name: 'CLB Karate Mẫu Bình Minh'),
    Club(id: 'c5', name: 'CLB Karate Mẫu Sao Mai'),
    Club(id: 'g1', name: 'Võ đường Mẫu Phương Nam', guest: true, guestTournamentId: 't1'),
  ]);
  // category: clubs taking gold, silver, bronze, bronze
  const podiums = {
    'Kata nhi đồng nam': ['c1', 'c3', 'c2', 'c4'],
    'Kata nhi đồng nữ': ['c3', 'c1', 'c5', 'g1'],
    'Kata thiếu niên nam': ['c2', 'c1', 'c3', 'g1'],
    'Kata thiếu niên nữ': ['c1', 'c2', 'c4', 'c5'],
    'Kumite nam -45kg': ['c4', 'c3', 'c1', 'g1'],
    'Kumite nữ -42kg': ['c3', 'c4', 'c2', 'c1'],
    'Kumite nam -55kg': ['c1', 'c5', 'c3', 'c2'],
    'Kumite nữ -50kg': ['c5', 'c2', 'c1', 'c3'],
    'Kata đồng đội nam': ['c2', 'c3', 'c1', 'c5'],
    'Kata đồng đội nữ': ['c3', 'c1', 'c4', 'c2'],
  };
  repo.tournamentList[0] = Tournament(
    id: 't1',
    name: 'Giải vô địch các CLB Karate mẫu (vừa kết thúc)',
    startDate: DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day - 4),
    days: 2,
    location: 'Nhà thi đấu mẫu',
    categories: podiums.keys.toList(),
    categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4, 'Kata đồng đội nữ': CategoryKind.team4},
    registrationDeadline: DateTime(2026, 11, 1),
  );
  repo.tournamentList[1] = Tournament(
    id: 't0',
    name: 'Giải trẻ mẫu năm 2026',
    startDate: DateTime(2026, 6, 6),
    days: 1,
    categories: const ['Kata cá nhân nữ', 'Kumite cá nhân nam'],
    registrationDeadline: DateTime(2026, 5, 20),
  );
  const people = [
    'Phạm Minh Khang', 'Lê Thị Mỹ Duyên', 'Võ Gia Bảo', 'Ngô Bảo Ngọc', 'Đặng Quốc Huy', 'Trịnh Thu Hà',
    'Bùi Đức Anh', 'Hồ Ngọc Lan', 'Đỗ Minh Trí', 'Mai Thảo Vy', 'Lý Hoàng Nam', 'Tạ Khánh Linh',
  ];
  String club(String id) => repo.clubList.firstWhere((c) => c.id == id).name;
  var n = 0;
  void podium(String tournament, String category, List<String> clubs, {bool team = false}) {
    for (final (i, c) in clubs.indexed) {
      repo.resultList.add(TournamentResult(
        id: 'res${n++}',
        tournamentId: tournament,
        category: category,
        place: i + 1,
        clubId: c,
        fullName: team ? 'Đồng đội ${club(c)}' : people[(n * 5) % people.length],
        clubName: club(c),
      ));
    }
  }

  for (final e in podiums.entries) {
    podium('t1', e.key, e.value, team: e.key.contains('đồng đội'));
  }
  podium('t0', 'Kata cá nhân nữ', const ['c2', 'c1', 'c3', 'c4']);
  podium('t0', 'Kumite cá nhân nam', const ['c1', 'c5', 'c2', 'g1']);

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
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  // a visitor on "Giải đấu", unless the address opens another page (the podium screen)
  if (Uri.base.path == '/' || Uri.base.path.isEmpty) state.go(AppPage.tournaments);
}
