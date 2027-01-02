// Local preview of "Chia nhóm thi" and "Chiếu kết quả" (belt exams) on made-up demo data: no Supabase,
// nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5610 -t test/preview_exam_groups.dart
// Each tab keeps its own demo data; the big screen (/ket-qua-thi) follows the control window of the same
// browser. /cham-thi/gk1 is a judge's page, with the groups divided.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _names = [
  'Đỗ Hải Yến', 'Trịnh Văn Khoa', 'Mai Thu Hà', 'Nguyễn Hoàng Bảo Trâm', 'Lâm Gia Khang', 'Phan Thảo Vy', 'Hồ Minh Nhật', //
  'Võ Ngọc Anh', 'Đặng Quốc Bảo', 'Bùi Khánh Linh', 'Trần Đức Huy', 'Lê Tường Vi', 'Ngô Thanh Tùng', 'Phạm Gia Hân',
  'Huỳnh Tấn Phát', 'Đinh Mỹ Duyên', 'Cao Hữu Nghĩa', 'Tạ Kim Ngân', 'Dương Chí Kiên', 'Lý Phương Nhi',
];

/// The made-up exam: 20 candidates at three levels, all marked but the last two.
FakeRepository examGroupsDemo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
    examDate: DateTime(2099, 3, 15),
    examTime: '08:00',
    location: 'Nhà tập CLB Quang Trung',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
    resultsDue: DateTime(2099, 3, 22, 23, 59),
    judgeLinks: true,
    judges: const [ExamJudge(name: 'Nguyễn Văn Mẫu', role: 'Trưởng ban')],
  ));
  for (final (i, name) in _names.indexed) {
    final (current, target) = i < 11 ? ('Đai trắng', 'Đai vàng') : (i < 17 ? ('Đai vàng', 'Đai cam') : ('Đai xanh lá', 'Đai xanh dương'));
    // one member in five has no portrait, and the guests' profiles are not the club's to see
    repo.athleteList.add(Athlete(
      id: 'g$i',
      clubId: i % 4 == 3 ? 'c2' : 'c1',
      fullName: name,
      birthYear: 2010 + i * 7 % 8,
      portraitPath: i % 5 == 4 ? null : 'demo/$i.png',
    ));
    final entry = BeltExamEntry(
      athleteId: 'g$i',
      id: 'm${i + 10}',
      examId: 'e2',
      clubId: i % 4 == 3 ? 'c2' : 'c1',
      fullName: name,
      birthYear: 2010 + i * 7 % 8,
      gender: i.isEven ? 'Nữ' : 'Nam',
      currentBelt: current,
      targetBelt: target,
    );
    repo.entryList.add(entry);
    if (i < 18) {
      repo.markRows[entry.id!] = ExamMarks(entryId: entry.id!, examId: 'e2', marks: {
        for (final (p, part) in ExamPart.values.indexed) part: ExamMark.score(i == 4 && p == 2 ? 4 : 6 + (i * 3 + p * 5) % 7 / 2),
      });
    }
  }
  repo.judgeLinkList.add(ExamJudgeLink(
      examId: 'e2', judge: 1, judgeName: 'Ông Nguyễn Văn Mẫu', token: 'gk1', expiresAt: DateTime.now().add(const Duration(days: 1))));
  return repo;
}

/// A drawn figure as a picture address, in place of a portrait.
Future<String> drawnPortrait(int i) async {
  const suits = [UIColor.red, UIColor.success, UIColor.scoreWarn, UIColor.scoreDim];
  final recorder = ui.PictureRecorder();
  final skin = Paint()..color = UIColor.medalGold;
  Canvas(recorder)
    ..drawColor(suits[i % suits.length], BlendMode.src)
    ..drawOval(Rect.fromCenter(center: const Offset(150, 400), width: 280, height: 260), Paint()..color = UIColor.white)
    ..drawCircle(const Offset(150, 170), 82, Paint()..color = UIColor.scoreBg)
    ..drawOval(Rect.fromCenter(center: const Offset(150, 190), width: 130, height: 160), skin);
  final image = await recorder.endRecording().toImage(300, 400);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return 'data:image/png;base64,${base64Encode(png!.buffer.asUint8List())}';
}

/// Demo sign-in, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'HLV CLB Quang Trung: ${FakeRepository.coachEmail}  ·  Admin: ${FakeRepository.masterEmail}  ·  Trang giám khảo: /cham-thi/gk1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = examGroupsDemo();
  for (final a in repo.athleteList) {
    if (a.portraitPath case final path?) repo.pictureUrls[path] = await drawnPortrait(int.parse(a.id!.substring(1)));
  }
  repo.federation = repo.federation.copyWith(examPhotos: true);
  final state = AppState(repo);
  final screen = Uri.base.path.contains('ket-qua-thi'), judge = Uri.base.path.contains('cham-thi');
  if (judge) repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      if (!screen)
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
  if (screen || judge) return;
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.openExam('e2');
}
