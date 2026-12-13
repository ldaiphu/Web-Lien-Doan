// Local preview of the tournament tab of "Quản trị viên": the list first, and "Tạo giải đấu" in
// steps. Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the
// master on "Quản trị viên"; open the "Giải đấu" tab.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_tournament_admin.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Master (${FakeRepository.masterEmail}): mở tab "Giải đấu". "Chỉnh sửa" giải mẫu 2027 = form đã điền đủ\n'
    'Thư ký giải: tk.giai  ·  Kế toán được cấp "Xem và sửa" giải mẫu 2027 (không thấy lệ phí): ketoan';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  final accountant = loginToEmail('ketoan');
  repo.users[accountant] = (StaffRole.accountant, null, null);
  repo.tournamentGrants[accountant] = {'t1': TournamentAccessLevel.edit};

  // demo tournaments: one filled in on every step, one not open yet, one finished
  const kids = AgeGroup('Thiếu nhi', minAge: 9, maxAge: 11);
  const young = AgeGroup('Thiếu niên', minAge: 12, maxAge: 14);
  const youth = AgeGroup('Trẻ', minAge: 15, maxAge: 17);
  repo.tournamentList
    ..clear()
    ..addAll([
      Tournament(
        id: 't1',
        name: 'Giải mẫu Karate các CLB mở rộng năm 2027',
        startDate: DateTime(2027, 3, 20),
        days: 2,
        location: 'Nhà thi đấu mẫu',
        decisionNo: '01/QĐ-MẪU',
        description: 'Dữ liệu mẫu để xem thử. Các CLB nộp danh sách có chữ ký trước ngày thi đấu.',
        registrationOpensAt: DateTime(2026, 12, 1),
        registrationDeadline: DateTime(2027, 3, 5, 23, 59),
        categories: const [
          'Kata cá nhân nam',
          'Kata cá nhân nữ',
          'Kumite cá nhân nam',
          'Kumite cá nhân nữ',
          'Kata cá nhân nhi đồng',
          'Kata đồng đội nam',
          'Kumite đồng đội nữ',
        ],
        categoryAges: const {
          'Kata cá nhân nam': young,
          'Kata cá nhân nữ': young,
          'Kumite cá nhân nam': youth,
          'Kumite cá nhân nữ': youth,
          'Kata cá nhân nhi đồng': kids,
        },
        categoryGenders: const {
          'Kata cá nhân nam': 'Nam',
          'Kata cá nhân nữ': 'Nữ',
          'Kumite cá nhân nam': 'Nam',
          'Kumite cá nhân nữ': 'Nữ',
          'Kata đồng đội nam': 'Nam',
          'Kumite đồng đội nữ': 'Nữ',
        },
        categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4, 'Kumite đồng đội nữ': CategoryKind.team7},
        feeIndividual1: 200000,
        feeIndividual2: 150000,
        feeTeam4: 400000,
        feeTeam7: 600000,
        feeLate: 50000,
        signerName: 'Nguyễn Văn Mẫu',
        signerTitle: 'Trưởng ban tổ chức (mẫu)',
      ),
      Tournament(
        id: 't2',
        name: 'Giải mẫu Karate trẻ mùa hè 2027',
        startDate: DateTime(2027, 7, 10),
        days: 1,
        location: 'Nhà văn hóa mẫu',
        registrationOpensAt: DateTime(2027, 5, 1),
        registrationDeadline: DateTime(2027, 6, 20, 23, 59),
        categories: const ['Kata cá nhân thiếu nhi', 'Kata cá nhân thiếu niên'],
        categoryAges: const {'Kata cá nhân thiếu nhi': kids, 'Kata cá nhân thiếu niên': young},
        allowAgeUp: false,
      ),
      Tournament(
        id: 't3',
        name: 'Giải mẫu Karate cúp mùa thu 2026',
        startDate: DateTime(2026, 10, 10),
        days: 2,
        location: 'Sân mẫu',
        registrationDeadline: DateTime(2026, 9, 30, 23, 59),
        categories: const ['Kata cá nhân nam', 'Kata cá nhân nữ', 'Kumite cá nhân nam'],
        feeIndividual1: 150000,
      ),
      Tournament(
        id: 't0',
        name: 'Giải mẫu giao hữu đầu năm 2027',
        startDate: DateTime(2027, 1, 16),
        days: 1,
        registrationDeadline: DateTime(2027, 1, 6, 23, 59),
        categories: const ['Kata cá nhân'],
      ),
    ]);
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn Mẫu Một', birthYear: 2013, gender: 'Nam', category: 'Kata cá nhân nam'),
    Registration(id: 'r2', tournamentId: 't1', clubId: 'c1', fullName: 'Trần Thị Mẫu Hai', birthYear: 2012, gender: 'Nữ', category: 'Kata cá nhân nữ'),
    Registration(id: 'r3', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Văn Mẫu Ba', birthYear: 2010, gender: 'Nam', category: 'Kumite cá nhân nam'),
  ]);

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
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
}
