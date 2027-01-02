// Local preview of "Thu nhỏ ảnh chân dung" in "Giao diện & Zalo", on made-up demo data: no Supabase,
// nothing leaves the browser. It starts signed in as the master on that tab; four demo profiles
// carry heavy made-up portraits (coloured noise, no real person).
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_speed.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/app.dart';

import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Admin: ${FakeRepository.masterEmail}\n'
    '"Thu nhỏ ảnh chân dung": 4 hồ sơ mẫu có ảnh nặng.';

Uint8List _photo(int w, int h, int seed) {
  final p = img.Image(width: w, height: h);
  for (final px in p) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    px
      ..r = seed & 0xff
      ..g = (seed >> 8) & 0xff
      ..b = (seed >> 16) & 0xff;
  }
  return img.encodeJpg(p, quality: 95);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  for (var i = 0; i < repo.athleteList.length; i++) {
    final a = repo.athleteList[i];
    if (i < 4) {
      final path = '${a.clubId}/demo-$i.jpg';
      repo.athleteImages[path] = _photo(1200, 1600, i + 1);
      repo.athleteList[i] = a.copyWith(portraitPath: path);
    } else {
      repo.athleteList[i] = a.copyWith(clearPortrait: true);
    }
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
  state.pickAdminTab('Giao diện & Zalo');
}
