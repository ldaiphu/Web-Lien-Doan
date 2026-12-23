// Local preview of "Tải CSV cho SET": the tournament's athletes as a CSV file that Sportdata SET
// imports ("Import" panel → "Import Athlete Entry").
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master on
// "Quản trị viên".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_set_export.dart
import 'package:data/data.dart';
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
    'File Nội dung vào SET: Kata cá nhân, Kata đồng đội, Kumite cá nhân, Kumite đồng đội; mỗi loại đến 10 tuổi → 11-15 → trên 15\n'
    'Nhập vào SET, thẻ "Import": Import Categories (for Athletes) → Import Athlete Entry →\n'
    'Import Coach, Referee, Official Entry (sao lưu thư mục database trước)';

/// Two more age groups, each with all four kinds, typed oldest first and out of order.
void seedSetDemo(FakeRepository repo) {
  seedAthleteExportDemo(repo);
  const young = AgeGroup('Đến 10 tuổi', maxAge: 10), old = AgeGroup('Trên 15 tuổi', minAge: 16);
  final t = repo.tournamentList.first;
  final ages = {
    for (final (group, suffix, weights) in [(old, 'trên 15 tuổi', ['60kg', 'trên 60kg']), (young, 'đến 10 tuổi', ['30kg', '25kg'])])
      for (final name in [
        'Kumite đồng đội nam $suffix',
        for (final w in weights) 'Kumite cá nhân nam $suffix $w',
        'Kata đồng đội nam $suffix',
        'Kata cá nhân nữ $suffix',
        'Kata cá nhân nam $suffix',
      ])
        name: group,
  };
  repo.tournamentList[0] = Tournament(
    id: t.id,
    name: t.name,
    startDate: t.startDate,
    days: t.days,
    location: t.location,
    registrationDeadline: t.registrationDeadline,
    categories: [...ages.keys, ...t.categories],
    categoryAges: {...ages, ...t.categoryAges},
    categoryKinds: {for (final c in ages.keys) if (c.contains('đồng đội')) c: CategoryKind.team4, ...t.categoryKinds},
    feeIndividual1: t.feeIndividual1,
    feeIndividual2: t.feeIndividual2,
    feeTeam4: t.feeTeam4,
  );
  var n = 0;
  for (final MapEntry(key: category, value: group) in ages.entries) {
    final girl = category.contains('nữ'), team = category.contains('đồng đội');
    for (final (i, name) in (girl ? ['Đào Thị Mẫu'] : ['Trịnh Văn Mẫu', if (team) ...['Cao Văn Mẫu', 'Lâm Văn Mẫu']]).indexed) {
      repo.registrationList.add(Registration(
        id: 's${++n}',
        tournamentId: t.id!,
        clubId: 'c1',
        fullName: '$name ${group == young ? 'Nhỏ' : 'Lớn'}',
        birthYear: (group == young ? 2018 : 2008) - i,
        gender: girl ? 'Nữ' : 'Nam',
        category: category,
        teamNo: team ? 1 : null,
        createdAt: DateTime(2027, 1, 2, 0, n),
      ));
    }
  }
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedSetDemo(repo);
  // made-up accounts, enough for more than one page of "Tài khoản đăng ký giải"
  const people = ['Phan Thị Mẫu', 'Trần Văn Thử', 'Lê Thị Ví Dụ', 'Đỗ Văn Mẫu', 'Bùi Thị Thử'];
  for (var i = 1; i <= 16; i++) {
    repo.clubList.add(Club(id: 'g$i', name: 'Võ đường Karate Mẫu số $i', guest: true));
    repo.tournamentAccountList.add(Coach(
      userId: 'demo-$i',
      email: loginToEmail('vo.duong.mau.$i'),
      fullName: people[i % people.length],
      phone: '0123 456 7${i.toString().padLeft(2, '0')}',
      clubId: 'g$i',
      active: i != 3,
      fullAccess: false,
      tournamentId: 't1',
      createdAt: DateTime(2026, 12, i),
    ));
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
}
