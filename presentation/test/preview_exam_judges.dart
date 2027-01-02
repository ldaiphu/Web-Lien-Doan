// Local preview of "Link cho giám khảo" (belt exam judges mark on their phones) on made-up demo data:
// no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5602 -t test/preview_exam_judges.dart
// Each tab keeps its own demo data: the judges' pages (/cham-thi/gk1, gk2, gk3) start with made-up marks,
// and what is typed there does not reach the club's tab.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Made-up candidates: (id, club, name, year, gender, current belt, target belt).
const _people = [
  ('m1', 'c1', 'Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('m2', 'c1', 'Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam'),
  ('m3', 'c1', 'Mai Thu Hà', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
  ('m4', 'c1', 'Nguyễn Hoàng Bảo Trâm', 2011, 'Nữ', 'Đai xanh lá', 'Đai xanh dương'),
  ('m5', 'c2', 'Lâm Gia Khang', 2013, 'Nam', 'Đai trắng', 'Đai vàng'),
  ('m6', 'c2', 'Phan Thảo Vy', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
];

/// Made-up marks of judges 1 and 2: kata, waza, kumite, kihon, thể lực.
const _marks = {
  1: {'m1': [7.0, 6.5, 7.0, 8.0, 7.5], 'm2': [6.0, 6.0, 5.5, 7.0, 6.5], 'm3': [8.0, 7.5, 8.0, 8.5, 8.0]},
  2: {'m1': [7.5, 7.0, 6.5, 8.0, 8.0], 'm2': [5.0, 5.5, 4.5, 6.5, 6.0], 'm3': [8.5, 8.0, 8.0, 9.0, 8.5]},
};

FakeRepository _demo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
    examDate: DateTime(2099, 3, 15),
    location: 'Nhà tập CLB Quang Trung',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
    resultsDue: DateTime(2099, 3, 22, 23, 59),
    judgeLinks: true,
    judges: const [
      ExamJudge(name: 'Nguyễn Văn Mẫu', role: 'Trưởng ban'),
      ExamJudge(salutation: 'Bà', name: 'Trần Thị Thử', role: 'Phó ban'),
      ExamJudge(name: 'Lê Văn Demo'),
    ],
  ));
  for (final (id, club, name, year, gender, current, target) in _people) {
    repo.entryList.add(BeltExamEntry(
        id: id, examId: 'e2', clubId: club, fullName: name, birthYear: year, gender: gender, currentBelt: current, targetBelt: target));
  }
  final end = DateTime.now().add(const Duration(days: 1));
  for (final (i, name) in const ['Ông Nguyễn Văn Mẫu', 'Bà Trần Thị Thử', 'Ông Lê Văn Demo'].indexed) {
    // judge 3 was given Kumite, Kihon and Thể lực only
    repo.judgeLinkList.add(ExamJudgeLink(
        examId: 'e2',
        judge: i + 1,
        judgeName: name,
        token: 'gk${i + 1}',
        expiresAt: end,
        parts: i == 2 ? const {ExamPart.kumite, ExamPart.kihon, ExamPart.fitness} : kAllExamParts));
  }
  for (final MapEntry(key: judge, value: byEntry) in _marks.entries) {
    for (final MapEntry(key: entry, value: scores) in byEntry.entries) {
      final parts = repo.judgeLinkList[judge - 1].parts;
      repo.judgeMarkRows.putIfAbsent(entry, () => {})[judge] = {
        for (final (i, p) in ExamPart.values.indexed)
          if (parts.contains(p)) p: ExamMark.score(scores[i]),
      };
    }
  }
  // judge 1 and 2 also concluded: Khoa fails with both, the others pass
  for (final judge in [1, 2]) {
    for (final entry in ['m1', 'm2', 'm3']) {
      repo.judgeVerdictRows.putIfAbsent(entry, () => {})[judge] = entry != 'm2';
    }
  }
  return repo;
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'HLV CLB Quang Trung: ${FakeRepository.coachEmail}  ·  Admin (bật/tắt link giám khảo): ${FakeRepository.masterEmail}\n'
    'Trang giám khảo: /cham-thi/gk1, gk2, gk3';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(_demo());
  final judgePage = Uri.base.path.contains('cham-thi');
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
  if (judgePage) return;
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.openExam('e2');
}
