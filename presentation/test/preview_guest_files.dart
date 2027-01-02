// Local preview of guest units after a tournament: they leave the club lists, and a master clears the
// pictures they sent ("Dọn ảnh đơn vị ngoài"). Made-up demo data, no Supabase.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_guest_files.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đang là admin Liên đoàn\n'
    'Trên khung "Giải trẻ mẫu năm 2026" (đã xong từ tháng 6), bấm "Dọn ảnh đơn vị ngoài"\n'
    'Các ô chọn CLB không còn "Võ đường Mẫu Phương Nam", trừ khi chọn đúng giải đó';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  final june = DateTime(2026, 6, 6);
  repo.tournamentList.add(Tournament(
    id: 'cu',
    name: 'Giải trẻ mẫu năm 2026',
    startDate: june,
    days: 1,
    categories: const ['Kata cá nhân nữ', 'Kumite cá nhân nam'],
    registrationDeadline: DateTime(2026, 5, 20),
  ));
  repo.clubList.add(const Club(id: 'g-cu', name: 'Võ đường Mẫu Phương Nam', guest: true, guestTournamentId: 'cu'));
  for (var i = 0; i < 12; i++) {
    repo.registrationList.add(Registration(
      id: 'cu$i',
      tournamentId: 'cu',
      clubId: i < 8 ? 'g-cu' : 'c1',
      fullName: 'Vận Động Viên Mẫu ${i + 1}',
      birthYear: 2010,
      gender: i.isEven ? 'Nữ' : 'Nam',
      category: i.isEven ? 'Kata cá nhân nữ' : 'Kumite cá nhân nam',
    ));
  }
  repo.guestFiles['cu'] = [for (var i = 0; i < 8; i++) GuestFile('g-cu/$i.jpg', 700000 + i * 90000, kept: i < 2)];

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
