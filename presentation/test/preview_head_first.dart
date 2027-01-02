// Local preview: the first steps of a Trưởng CLB made easier (2026-12-28). Made-up data, no Supabase.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_head_first.dart
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB mới (đang mở): truong.moi  ·  Trưởng CLB có CLB: truong.clb  ·  Văn phòng: ketoan';

Future<void> _addHead(FakeRepository repo, String login, String name, String phone, String code) async {
  repo.headInviteList.add(HeadInvite(id: code, fullName: name, phone: phone, code: code));
  await repo.registerCoach(username: login, password: FakeRepository.password, fullName: name, phone: phone, clubCode: code);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository()..requireProfiles = true;
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  await _addHead(repo, 'truong.moi', 'Trần Thị Mẫu', '0123 456 789', 'TRDEMO26');
  await _addHead(repo, 'truong.cho', 'Nguyễn Văn Chờ', '0123 456 788', 'TRDEMO27');

  // truong.cho sent the profile and the club: they wait for the office
  final state = AppState(repo);
  await state.init();
  await state.signIn('truong.cho', FakeRepository.password);
  await state.saveMyProfile(
    AccountProfile(
      userId: '',
      fullName: 'Nguyễn Văn Chờ',
      birthYear: 1982,
      phone: '0123 456 788',
      clubName: 'CLB Karate Mẫu',
      clubCommune: kLamDongCommunes.first,
      lostPapers: const {ProfileFile.application, ProfileFile.decision},
    ),
    portrait: PickedImage(Uint8List(4), 'image/jpeg'),
    papers: {for (final f in ProfileFile.values) if (f.imageOnly) f: PickedFile(Uint8List(4), '${f.name}.jpg', 'image/jpeg')},
  );
  repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
  final head = loginToEmail('truong.clb');
  repo.profiles['u-$head'] = AccountProfile(
    userId: 'u-$head',
    fullName: 'Lê Văn Trưởng',
    birthYear: 1975,
    phone: '0123 456 787',
    files: {for (final f in ProfileFile.values) f: 'profiles/u-$head/${f.name}.jpg'},
    status: ProfileStatus.approved,
  );
  await state.signOut();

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
  await state.signIn('truong.moi', FakeRepository.password);
}
