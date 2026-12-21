// Local preview of the Trưởng CLB's signature: kept in "Hồ sơ của tôi" → "Chữ ký" (its paper made
// transparent), and drawn on the club's "Tờ trình tổ chức thi lên đai" with "Chèn chữ ký của tôi".
// Made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the demo club's
// Trưởng CLB on its exam.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_signature.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Trưởng CLB (coach@example.com / secret123)\n'
    '1. "Hồ sơ của tôi" (thanh bên) → mục "Chữ ký" → "Tải ảnh chữ ký" hoặc "Chụp chữ ký"\n'
    '2. "Thi thăng đai" → kỳ thi mẫu → "Xem & gửi tờ trình" → "Chèn chữ ký của tôi"';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
  repo.examList.add(BeltExam(
    id: 'e-sig',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2027, 1, 9),
    examTime: '07:30',
    commune: 'Phường Xuân Hương - Đà Lạt',
    location: 'Nhà tập mẫu',
    clubId: 'c1',
  ));
  for (final (i, name) in ['Võ Sinh Một', 'Võ Sinh Hai', 'Võ Sinh Ba'].indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'sig$i',
      examId: 'e-sig',
      clubId: 'c1',
      fullName: name,
      birthYear: 2012 + i,
      gender: i == 1 ? 'Nữ' : 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: i == 0 ? 'Đai cam' : 'Đai vàng',
      createdAt: DateTime(2026, 12, 20, 8, i),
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
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.openExam('e-sig');
}
