// Local preview of "Liên hệ" filled from the verified Trưởng CLB, and the commune picked when a club is
// added, on made-up demo data: no Supabase, nothing leaves the browser. It opens as a visitor on
// "Liên hệ"; the Trưởng CLB and the master sign in with the logins at the bottom left.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_contact_from_heads.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    '"CLB Karate Đồi Thông" và "CLB Karate Mẫu Một" để trống người phụ trách, số điện thoại: trang tự lấy theo hồ sơ Trưởng CLB.\n'
    'Trưởng CLB: truong.mau (sửa "Thông tin liên hệ", thêm CLB có chọn phường, xã)  ·  admin Liên đoàn: ${FakeRepository.masterEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  final head = loginToEmail('truong.mau');
  repo.users[head] = (null, 'd1', 'Trần Văn Mẫu');
  repo.positions[head] = MemberPosition.clubHead;
  repo.profiles['u-$head'] = const AccountProfile(
    userId: 'u-truong.mau',
    fullName: 'Trần Văn Mẫu',
    birthYear: 1980,
    phone: '0123 456 789',
    status: ProfileStatus.approved,
  );
  repo.clubList.addAll([const Club(id: 'd1', name: 'CLB Karate Đồi Thông'), const Club(id: 'g1', name: 'CLB Karate Mẫu Một')]);
  for (final (id, club, name) in [('h1', 'd1', 'CLB Karate Đồi Thông'), ('h2', 'g1', 'CLB Karate Mẫu Một')]) {
    repo.headLinks.add(HeadClub(id: id, clubId: club, clubName: name, status: HeadClubStatus.approved, userId: head));
  }
  repo.contactList
    ..clear()
    ..addAll(const [
      ClubContact(id: 'd1', name: 'CLB Karate Đồi Thông', area: 'Phường Xuân Hương - Đà Lạt', address: '1 Đường Mẫu'),
      ClubContact(id: 'g1', name: 'CLB Karate Mẫu Một', area: 'Phường Lâm Viên - Đà Lạt'),
      ClubContact(id: 'd2', name: 'CLB Karate Hồ Xanh', area: 'Bảo Lộc', contactPerson: 'HLV Lê Mẫu', phone: '0123 456 704'),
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
            child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  state.go(AppPage.contact);
}
