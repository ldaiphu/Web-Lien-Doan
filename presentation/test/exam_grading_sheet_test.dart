import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/exams/exam_grading.dart' show showExamGradingDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    examTime: '07:30',
    location: 'Nhà tập mẫu',
    clubId: 'c1',
    guestClubIds: const ['c2'],
  ));
  // (name, club, level, minute entered)
  const people = [
    ('Võ Sinh Một', 'c1', 'Đai cam', 1),
    ('Võ Sinh Hai', 'c1', 'Đai vàng', 2),
    ('Võ Sinh Ba', 'c2', 'Đai vàng', 0),
    ('Võ Sinh Bốn', 'c1', 'Kiểm tra đai đỏ', 3),
    ('Võ Sinh Năm', 'c1', 'Đai xanh dương', 4),
  ];
  for (final (i, (name, club, level, minute)) in people.indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: club,
      fullName: name,
      birthYear: 2012 + i,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: level,
      createdAt: DateTime(2099, 3, 1, 8, minute),
    ));
  }
  return repo;
}

void main() {
  for (final size in const [Size(390, 2400), Size(1440, 2400)]) {
    testWidgets('the exam page offers the judges\' grading sheet, lowest belt first (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(_repo());
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      await tester.pumpAndSettle();
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-grading-sheet')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const ValueKey('exam-grading-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);

      final exam = state.beltExams.firstWhere((e) => e.id == 'e2');
      final sheet = examGradingSheet(state, exam, state.visibleExamEntries.where((e) => e.examId == 'e2').toList());
      expect(sheet.title, 'Danh sách thi đai CLB Quang Trung Karate ngày 15-03-2099');
      expect([for (final c in sheet.columns) c.title],
          ['STT', 'Họ và tên', 'Năm sinh', 'Nơi sinh', 'Câu lạc bộ', 'Cấp đai thi', 'Kata', 'Waza', 'Kumite', 'Kihon', 'Thể lực', 'Ghi chú']);
      // by level from the lowest; within a level the club that entered first, then entry order
      expect([for (final r in sheet.rows) r[1]], ['Võ Sinh Ba', 'Võ Sinh Hai', 'Võ Sinh Một', 'Võ Sinh Năm', 'Võ Sinh Bốn']);
      expect([for (final r in sheet.rows) r[0]], [1, 2, 3, 4, 5]);
      expect(sheet.rows.first.sublist(3, 6), ['Lâm Đồng', 'Karate Center', 'Đai vàng']);
      expect(sheet.rows.first.sublist(6), everyElement(''));
      expect(sheet.signers, ['Giám khảo 1', 'Giám khảo 2']);
      expect(sheet.signersInSheet, isTrue);

      // one club only: no club column
      final own = examGradingSheet(state, exam, state.visibleExamEntries.where((e) => e.examId == 'e2' && e.clubId == 'c1').toList());
      expect([for (final c in own.columns) c.title], isNot(contains('Câu lạc bộ')));
      expect(own.rows.first.sublist(1, 5), ['Võ Sinh Hai', 2013, 'Lâm Đồng', 'Đai vàng']);
    });
  }

  testWidgets('the grading window reads a filled-in grading sheet into unsaved results', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();
    repo.examList[repo.examList.indexWhere((e) => e.id == 'e2')] = repo.examList.firstWhere((e) => e.id == 'e2').copyWith(status: ExamStatus.confirmed);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();

    // the sheet as the judges send it back: marks and notes typed in, one stranger added
    final blank = examGradingSheet(state, state.examById('e2')!, state.examEntries.where((e) => e.examId == 'e2').toList());
    final notes = {'Võ Sinh Ba': 'Thủ khoa', 'Võ Sinh Hai': '', 'Võ Sinh Một': 'Không đạt', 'Võ Sinh Năm': 'Á khoa', 'Võ Sinh Bốn': 'Đạt'};
    final filled = ExportTable(
      title: blank.title,
      columns: blank.columns,
      rows: [
        for (final r in blank.rows) [...r.sublist(0, 6), 8, 7, 8, 7, 8, notes[r[1]]],
        [6, 'Người Ngoài Danh Sách', 2010, 'Lâm Đồng', 'Karate Center', 'Đai cam', 8, 8, 8, 8, 8, ''],
      ],
    ).toXlsx();
    debugPickFile = () async => PickedFile(filled, 'ket qua.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    addTearDown(() => debugPickFile = null);

    showExamGradingDialog(tester.element(find.byType(Scaffold).first), state.examById('e2')!);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('grade-read-local')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grade-read-summary')), findsOneWidget);
    expect(find.textContaining('Đã điền kết quả cho 5 thí sinh: 2 Đạt, 1 Thủ khoa, 1 Á khoa, 1 Không đạt.'), findsOneWidget);
    expect(find.byKey(const ValueKey('grade-read-unknown')), findsOneWidget);
    expect(find.textContaining('Người Ngoài Danh Sách (2010) · dòng 11'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grade-read-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Lưu 5 kết quả'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('grade-save')));
    await tester.pumpAndSettle();
    final results = {for (final e in state.examEntries.where((e) => e.examId == 'e2')) e.fullName: e.result};
    expect(results, {
      'Võ Sinh Một': ExamResult.failed,
      'Võ Sinh Hai': ExamResult.passed,
      'Võ Sinh Ba': ExamResult.top,
      'Võ Sinh Bốn': ExamResult.passed,
      'Võ Sinh Năm': ExamResult.runnerUp,
    });
  });
}
