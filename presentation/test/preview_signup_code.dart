// Local preview of suggestion 13 from the user review: sign-up asks for the code first, then fills
// in the name and phone the federation typed for a personal Trưởng CLB code. Made-up demo data:
// no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_signup_code.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo codes, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · "Đăng nhập · Đăng ký" → "Đăng ký tài khoản"\n'
    'Mã Trưởng CLB: TRDEMO26 (có SĐT)  ·  TRDEMO27 (chưa có SĐT)  ·  TRHETHAN (hết hạn)  ·  TRDADUNG (đã dùng)\n'
    'Mã giải đấu: GIAI2099  ·  Mã CLB cũ: ${FakeRepository.validCode}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  final until = DateTime.now().add(const Duration(days: 30));
  repo.headInviteList
    ..add(HeadInvite(id: 'i-demo', fullName: 'Trần Thị Mẫu', phone: '0123 456 789', code: 'TRDEMO26', expiresAt: until))
    ..add(HeadInvite(id: 'i-demo2', fullName: 'Nguyễn Văn Thử', code: 'TRDEMO27', expiresAt: until))
    ..add(HeadInvite(id: 'i-old', fullName: 'Lê Văn Cũ', code: 'TRHETHAN', expiresAt: DateTime(2020)))
    ..add(HeadInvite(
      id: 'i-used',
      fullName: 'Phạm Văn Rồi',
      code: 'TRDADUNG',
      expiresAt: until,
      usedBy: 'u-x',
      usedAt: DateTime.now(),
    ));
  repo.clubList[1] = Club(id: 'c2', name: 'Karate Center', tournamentCode: 'GIAI2099', tournamentCodeExpiresAt: until);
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
}
