// Local preview of the master's tools: paged accounts and reviews, the role confirmation, the new
// password by Zalo, "Tiến độ CLB", "Gửi thông báo" and "Nhật ký", on many made-up clubs.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_operator.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart' show kAdminTabClubs;
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Admin: ${FakeRepository.masterEmail}  ·  Văn phòng: ketoan  ·  Trưởng CLB: truong10';

/// 45 made-up clubs at every stage, with their accounts. The phone has a retired prefix.
void seedOperatorDemo(FakeRepository repo) {
  const phone = '0900000000';
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('truyenthong')] = (StaffRole.media, null, null);
  String account(String login, String? club, String name, MemberPosition position) {
    final email = loginToEmail(login);
    repo.users[email] = (null, club, name);
    repo.positions[email] = position;
    return email;
  }

  for (var i = 10; i < 55; i++) {
    final club = 'm$i', name = 'Trưởng Mẫu $i';
    final AccountProfile? profile = i % 9 == 0
        ? null
        : AccountProfile(
            userId: '',
            fullName: name,
            birthYear: 1970 + i % 20,
            phone: phone,
            status: i % 5 == 0 ? ProfileStatus.pending : ProfileStatus.approved);
    final email = account('truong$i', profile?.status == ProfileStatus.approved ? club : null, name, MemberPosition.clubHead);
    if (profile != null) repo.profiles['u-$email'] = profile;
    if (profile?.status != ProfileStatus.approved) continue;
    repo.clubList.add(Club(id: club, name: 'CLB Karate Mẫu $i'));
    repo.headLinks.add(HeadClub(
        id: 'h$i', userId: email, clubId: club, clubName: 'CLB Karate Mẫu $i', decisionPath: 'profiles/u-$email/qd.jpg', status: HeadClubStatus.approved));
    account('hlv$i', club, 'Huấn luyện Mẫu $i', MemberPosition.coach);
    for (var n = 0; n < (i.isEven ? i ~/ 2 : 0); n++) {
      repo.athleteList.add(Athlete(id: 's$i-$n', clubId: club, fullName: 'Võ sinh Mẫu $i-$n', birthYear: 2010 + n % 8, gender: n.isEven ? 'Nam' : 'Nữ'));
    }
  }
  for (var i = 1; i <= 4; i++) {
    repo.headInviteList.add(HeadInvite(id: 'i$i', fullName: 'Chờ Đăng Ký $i', phone: phone));
  }
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedOperatorDemo(repo);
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
  state
    ..go(AppPage.admin)
    ..pickAdminTab(kAdminTabClubs);
}
