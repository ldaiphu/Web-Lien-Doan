import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/exams/exam_grading.dart' show showExamGradingDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
    resultsDue: DateTime(2099, 3, 22),
  ));
  for (final (i, (name, club)) in const [('Võ Sinh Một', 'c1'), ('Võ Sinh Hai', 'c1'), ('Võ Sinh Ba', 'c2')].indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: club,
      fullName: name,
      birthYear: 2012 + i,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
      createdAt: DateTime(2099, 3, 1, 8, i),
    ));
  }
  return repo;
}

Finder _k(String key) => find.byKey(ValueKey(key));

Future<AppState> _open(WidgetTester tester, FakeRepository repo, Size size, String login) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(login, FakeRepository.password);
  await tester.pumpAndSettle();
  state.openExam('e2');
  await tester.pumpAndSettle();
  return state;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 1600), Size(800, 1600), Size(1440, 1600)]) {
    testWidgets('the organizing club types in the marks, saves and sends them; the federation gets them filled in (${size.width.toInt()} px)',
        (tester) async {
      final repo = _repo();
      final state = await _open(tester, repo, size, FakeRepository.coachEmail);
      await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, _k('exam-marks'));
      expect(_k('exam-mark-sheet'), findsOneWidget);
      expect(find.text('Đã chấm 0/3 thí sinh'), findsOneWidget);

      // scores, one of them no score at first
      await tester.enterText(_k('mark:m0|kata'), '12');
      await tester.pumpAndSettle();
      await _tap(tester, _k('mark-save'));
      expect(repo.markRows, isEmpty);
      expect(find.textContaining('ô điểm chưa đúng'), findsOneWidget);
      await tester.enterText(_k('mark:m0|kata'), '7,5');
      await tester.enterText(_k('mark:m1|kata'), '4');
      // Kumite is judged without scores: blank, Đạt, Không đạt
      await _tap(tester, _k('mark-mode:kumite'));
      await _tap(tester, _k('mark:m0|kumite'));
      await _tap(tester, _k('mark:m2|kumite'));
      await _tap(tester, _k('mark:m2|kumite'));
      await _tap(tester, _k('mark-save'));
      expect(repo.markRows['m0']!.result, ExamResult.passed);
      expect(repo.markRows['m1']!.result, ExamResult.failed);
      expect(repo.markRows['m2']!.result, ExamResult.failed);
      expect(find.text('Đã chấm 3/3 thí sinh'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // no sending without the signed paper sheet
      await _tap(tester, _k('mark-send'));
      expect(tester.widget<Widget>(_k('mark-send-confirm')), isNotNull);
      await _tap(tester, _k('mark-send-confirm'));
      expect(repo.marksSentAt, isEmpty);
      await state.sendDocument(
        ClubDocument(clubId: 'c1', toFederation: true, kind: DocumentKind.examResult, examId: 'e2', title: 'Bảng giấy', fileName: ''),
        PickedFile(Uint8List(4), 'bang.jpg', 'image/jpeg'),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _k('mark-send-confirm'));
      expect(repo.marksSentAt, contains('e2'));
      expect(_k('mark-save'), findsNothing);
      expect(find.textContaining('bảng chấm đã khóa'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final exam = state.examById('e2')!;
      final sheet = examGradingSheet(state, exam, state.examEntries.where((e) => e.examId == 'e2').toList(), marks: repo.markRows);
      expect(sheet.rows.first.sublist(6), ['7,5', '', 'Đạt', '', '', '']);
      expect(sheet.rows[1].last, 'Không đạt');

      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(_k('exam-mark-sheet'), findsNothing);

      // the federation's side
      await state.signOut();
      await state.signIn('ketoan', FakeRepository.password);
      state.openExam('e2');
      await tester.pumpAndSettle();
      showExamGradingDialog(tester.element(find.byType(Scrollable).first), state.examById('e2')!);
      await tester.pumpAndSettle();
      expect(find.textContaining('CLB chấm: Đạt (Kata 7,5 · Kumite Đạt)'), findsOneWidget);
      expect(repo.entryList.where((e) => e.examId == 'e2').map((e) => e.result), everyElement(ExamResult.pending));
      expect(find.text('Lưu 3 kết quả'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // given back to the club: the picks it filled in go too
      await _tap(tester, _k('grade-marks-reopen'));
      await tester.tap(find.text('Mở lại'));
      await tester.pumpAndSettle();
      expect(repo.marksSentAt, isEmpty);
      expect(find.text('Lưu 3 kết quả'), findsNothing);
      expect(find.textContaining('CLB chấm:'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('closing with unsaved marks asks first', (tester) async {
    final repo = _repo();
    await _open(tester, repo, const Size(1440, 1600), FakeRepository.coachEmail);
    await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-marks'));
    await tester.enterText(_k('mark:m0|kata'), '7');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ điểm chưa lưu'), findsOneWidget);
    await tester.tap(find.text('Bỏ và đóng'));
    await tester.pumpAndSettle();
    expect(_k('exam-mark-sheet'), findsNothing);
    expect(repo.markRows, isEmpty);
  });

  testWidgets('an invited club does not see the marks', (tester) async {
    final repo = _repo();
    final i = repo.examList.indexWhere((e) => e.id == 'e2');
    repo.examList[i] = BeltExam(
      id: 'e2', name: 'Kỳ thi của CLB khác', examDate: DateTime(2099, 3, 15), clubId: 'c2', guestClubIds: const ['c1'],
      status: ExamStatus.confirmed, resultsDue: DateTime(2099, 3, 22),
    );
    final state = await _open(tester, repo, const Size(1440, 3000), FakeRepository.coachEmail);
    expect(_k('exam-marks'), findsNothing);
    expect(state.canSeeExamMarks(repo.examList[i]), isFalse);
  });
}
