// Local preview of suggestion 14 from the user review: the own profile in steps, with "Lưu tạm".
// Made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --release --web-port 5601 -t test/preview_profile_steps.dart
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Trưởng CLB mới, chưa có hồ sơ (đang mở): truong.moi  ·  Trưởng CLB có bản lưu tạm: truong.tam\n'
    'Trưởng CLB đã xác thực: truong.clb  ·  HLV chưa có hồ sơ: ${FakeRepository.coachEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository()..requireProfiles = true;
  final until = DateTime.now().add(const Duration(days: 30));
  repo.headInviteList
    ..add(HeadInvite(id: 'i1', fullName: 'Trần Thị Mẫu', phone: '0123 456 789', code: 'TRDEMO26', expiresAt: until))
    ..add(HeadInvite(id: 'i2', fullName: 'Nguyễn Văn Tạm', phone: '0123 456 788', code: 'TRDEMO27', expiresAt: until));
  await repo.registerCoach(
      username: 'truong.moi', password: FakeRepository.password, fullName: 'Trần Thị Mẫu', phone: '0123 456 789', clubCode: 'TRDEMO26');
  await repo.registerCoach(
      username: 'truong.tam', password: FakeRepository.password, fullName: 'Nguyễn Văn Tạm', phone: '0123 456 788', clubCode: 'TRDEMO27');

  // truong.tam kept part of the profile earlier: the first step and one CCCD side.
  await repo.signIn('truong.tam', FakeRepository.password);
  final front = await repo.uploadProfileFile(PickedFile(Uint8List(4), 'cccd-truoc.jpg', 'image/jpeg'));
  await repo.saveMyProfileDraft(AccountProfile(
    userId: '',
    fullName: 'Nguyễn Văn Tạm',
    birthYear: 1979,
    phone: '0123 456 788',
    ethnicity: 'Kinh',
    hometown: 'Lâm Đồng',
    files: {ProfileFile.idFront: front},
  ));

  // truong.clb heads Quang Trung Karate with a verified profile.
  repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
  await repo.signIn('truong.clb', FakeRepository.password);
  await repo.saveMyProfile(AccountProfile(
    userId: '',
    fullName: 'Lê Văn Trưởng',
    birthYear: 1975,
    phone: '0123 456 787',
    occupation: 'Huấn luyện viên',
    files: {for (final f in ProfileFile.values) f: 'profiles/demo/${f.name}.jpg'},
  ));
  final head = 'u-${loginToEmail('truong.clb')}';
  repo.profiles[head] = repo.profiles[head]!.reviewed(ProfileStatus.approved, at: DateTime.now());
  await repo.signOut();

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
  await state.signIn('truong.moi', FakeRepository.password);
}
