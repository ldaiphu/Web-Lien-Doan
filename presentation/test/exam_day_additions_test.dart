import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

import 'fake_repository.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

BeltExamEntry _entry(String? id, String club, String name) => BeltExamEntry(
      id: id,
      examId: 'own',
      clubId: club,
      fullName: name,
      birthYear: 2012,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
    );

FakeRepository _repo(DateTime examDate) {
  final repo = FakeRepository();
  // Organized by the coach's club (c1) and confirmed by the federation.
  repo.examList.add(BeltExam(
    id: 'own',
    name: 'Kỳ thi CLB',
    examDate: examDate,
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
  ));
  repo.entryList.add(_entry('x1', 'c1', 'Võ Sinh Đã Chốt'));
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

void main() {
  test('a confirmed club exam takes candidates from its clubs until the end of the exam day', () {
    final day = DateTime(2099, 3, 15);
    final e = BeltExam(name: 'x', examDate: day, clubId: 'c1', guestClubIds: const ['c2'], status: ExamStatus.confirmed);
    expect(e.lateOpenAt('c1', DateTime(2099, 3, 15, 7)), isTrue);
    expect(e.lateOpenAt('c2', DateTime(2099, 3, 15, 23, 59)), isTrue, reason: 'an invited club adds its own too');
    expect(e.lateOpenAt('c9', DateTime(2099, 3, 15, 7)), isFalse);
    expect(e.lateOpenAt(null, DateTime(2099, 3, 15, 7)), isFalse);
    expect(e.lateOpenAt('c1', DateTime(2099, 3, 14, 23)), isTrue, reason: 'the day before too');
    expect(e.lateOpenAt('c2', DateTime(2098, 12, 31)), isTrue, reason: 'from the confirmation on');
    expect(e.lateOpenAt('c1', DateTime(2099, 3, 16, 0, 1)), isFalse);
    expect(e.copyWith(status: ExamStatus.proposed).lateOpenAt('c1', DateTime(2099, 3, 15)), isFalse);
    expect(e.copyWith(status: ExamStatus.completed).lateOpenAt('c1', DateTime(2099, 3, 15)), isFalse);
    expect(BeltExam(name: 'x', examDate: day, status: ExamStatus.confirmed).lateOpenAt('c1', DateTime(2099, 3, 15)), isFalse,
        reason: 'a federation exam keeps its own deadline');
    expect(BeltExamEntry.fromJson({..._entry('i', 'c1', 'A').toJson(), 'id': 'i', 'added_late': true}).addedLate, isTrue);
    expect(_entry(null, 'c1', 'A').toJson().containsKey('added_late'), isFalse, reason: 'only the server sets it');
  });

  testWidgets('on the exam day the club adds a candidate, marked "Bổ sung", and may remove only that one', (tester) async {
    final repo = _repo(_today());
    final state = await _pump(tester, repo);
    state.openExam('own');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-late-note')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Chọn nhanh từ hồ sơ'), findsOneWidget);
    expect(find.byTooltip('Xóa'), findsNothing, reason: 'the confirmed list stays as it was');

    await state.saveExamEntry(_entry(null, 'c1', 'Võ Sinh Bổ Sung'));
    await tester.pumpAndSettle();
    final added = repo.entryList.firstWhere((e) => e.fullName == 'Võ Sinh Bổ Sung');
    expect(added.addedLate, isTrue);
    expect(repo.entryList.firstWhere((e) => e.id == 'x1').addedLate, isFalse);
    await tester.scrollUntilVisible(find.byKey(ValueKey('exam-entry-late:${added.id}')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.byTooltip('Xóa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('weeks before the exam, a club adds candidates to a list confirmed empty', (tester) async {
    final day = _today().add(const Duration(days: 20));
    final repo = _repo(day);
    repo.entryList.clear();
    final state = await _pump(tester, repo);
    state.openExam('own');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-late-note')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('tới hết ngày thi (${formatDate(day)})'), findsOneWidget);
    await tester.ensureVisible(find.text('Chọn nhanh từ hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn nhanh từ hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bulk-add-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm 1 thí sinh'));
    await tester.pumpAndSettle();
    expect([for (final e in repo.entryList) (e.athleteId, e.addedLate)], [('a1', true)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the day after the exam, the confirmed list is closed to the club', (tester) async {
    final state = await _pump(tester, _repo(_today().subtract(const Duration(days: 1))));
    state.openExam('own');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('Danh sách dự thi đã chốt'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Chọn nhanh từ hồ sơ'), findsNothing);
    expect(find.byKey(const ValueKey('exam-late-note')), findsNothing);
  });
}
