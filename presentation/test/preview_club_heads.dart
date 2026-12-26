import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

/// Local preview of the Trưởng CLB redesign with made-up data, without Supabase:
///   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_club_heads.dart
/// then open http://localhost:5601. Every account's password is "secret123". Nothing is saved:
/// a reload starts over. It sits next to the fake because web entry points cannot import files
/// outside their own folder, and `flutter test` skips it (no `_test` suffix).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(previewRepo());
  runApp(LienDoanApp(state: state, location: Uri.base));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
}

/// The made-up federation of the preview.
FakeRepository previewRepo() {
  final repo = FakeRepository()..requireProfiles = true;
  final papers = <ProfileFile, String>{};

  // kế toán: verifies profiles, clubs and founding decisions
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  // truong.clb: a verified Trưởng CLB of c1, with a second club waiting for review
  repo.addClubHead('truong.clb', 'c1', 'Nguyễn Văn Mẫu');
  final head = loginToEmail('truong.clb');
  for (final f in ProfileFile.values) {
    papers[f] = 'profiles/u-$head/${f.name}.pdf';
  }
  repo.profiles['u-$head'] = AccountProfile(
    userId: 'u-$head',
    fullName: 'Nguyễn Văn Mẫu',
    birthYear: 1979,
    phone: '0123 456 789',
    residence: kLamDongCommunes.first,
    hometown: kVietnamProvinces.first,
    ethnicity: 'Kinh',
    education: '12/12',
    occupation: 'Huấn luyện viên',
    qualification: 'Đai đen 3 Dan (dữ liệu mẫu)',
    files: Map.of(papers),
    status: ProfileStatus.approved,
  );
  repo.headLinks.add(HeadClub(id: 'h-mau-2', userId: head, clubName: 'CLB Karate Mẫu 2', decisionPath: 'profiles/u-$head/qd-2.pdf'));
  // its HLV (coach@example.com) already has a profile; tg.moi, its trợ giảng, has none yet
  repo.profiles['u-${FakeRepository.coachEmail}'] = AccountProfile(
    userId: 'u-${FakeRepository.coachEmail}',
    fullName: 'Phạm Huấn Luyện',
    birthYear: 1990,
    phone: '0123 456 788',
  );
  final assistant = loginToEmail('tg.moi');
  repo.users[assistant] = (null, 'c1', 'Võ Trợ Giảng');
  repo.positions[assistant] = MemberPosition.assistant;

  // truong.cho: no club yet, profile waiting for the federation
  final waiting = loginToEmail('truong.cho');
  repo.users[waiting] = (null, null, 'Trần Thị Chờ');
  repo.positions[waiting] = MemberPosition.clubHead;
  repo.profiles['u-$waiting'] = AccountProfile(
    userId: 'u-$waiting',
    fullName: 'Trần Thị Chờ',
    birthYear: 1985,
    phone: '0123 456 786',
    files: {for (final f in ProfileFile.values) f: 'profiles/u-$waiting/${f.name}.jpg'},
    status: ProfileStatus.pending,
    updatedAt: DateTime.now(),
  );

  // truong.moi: just made with a code, nothing filled in yet
  final fresh = loginToEmail('truong.moi');
  repo.users[fresh] = (null, null, 'Lê Văn Mới');
  repo.positions[fresh] = MemberPosition.clubHead;

  // a code nobody used yet, to try the sign-up
  repo.headInviteList.add(HeadInvite(
    id: 'i-mau',
    fullName: 'Đỗ Văn Khách',
    phone: '0123 456 787',
    code: 'TRMAU2026',
    createdAt: DateTime.now(),
  ));

  // enough Trưởng CLB for three pages of the list
  for (var i = 1; i <= 20; i++) {
    final email = loginToEmail('truong.mau.$i');
    repo.users[email] = (null, null, 'Trưởng Mẫu ${'$i'.padLeft(2, '0')}');
    repo.positions[email] = MemberPosition.clubHead;
    if (i.isEven) {
      repo.profiles['u-$email'] = AccountProfile(
        userId: 'u-$email',
        fullName: 'Trưởng Mẫu ${'$i'.padLeft(2, '0')}',
        birthYear: 1980 + i,
        phone: '0123 456 ${600 + i}',
        status: ProfileStatus.approved,
      );
    }
  }

  return repo;
}
