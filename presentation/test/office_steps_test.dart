import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
import 'package:presentation/screen/admin/exam_row.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/head_message.dart';

import 'fake_repository.dart';

final _now = DateTime(2026, 12, 28, 9);

BeltExam _exam(String id, DateTime day, {ExamStatus status = ExamStatus.confirmed, DateTime? due}) =>
    BeltExam(id: id, name: 'Kỳ thi $id', examDate: day, clubId: 'c1', status: status, resultsDue: due);

BeltExamEntry _entry(String id, String exam, {ExamResult result = ExamResult.pending}) => BeltExamEntry(
    id: id, examId: exam, clubId: 'c1', fullName: 'Người $id', birthYear: 2010, currentBelt: 'Đai cam', targetBelt: 'Đai đỏ', result: result);

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.examList
    ..clear()
    ..addAll([
      _exam('late', DateTime(2026, 12, 27), due: DateTime(2026, 12, 28, 23, 59)),
      _exam('over', DateTime(2026, 12, 13), due: DateTime(2026, 12, 20, 23, 59)),
      _exam('empty', DateTime(2027, 1, 10)),
      _exam('asked', DateTime(2027, 1, 20), status: ExamStatus.proposed),
    ]);
  repo.entryList
    ..clear()
    ..addAll([_entry('n1', 'late'), _entry('n2', 'over'), _entry('n3', 'asked')]);
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, {Size size = const Size(1440, 2600)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo, clock: () => _now);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn('ketoan', FakeRepository.password);
  state.go(AppPage.admin);
  await tester.pumpAndSettle();
  return state;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('what waits names overdue results, empty lists and the missing account, each opening its window', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    final keys = [for (final t in adminTodos(state)) t.key];
    expect(
        keys,
        containsAll(
            ['exam-late:late', 'exam-late:over', 'exam-empty:empty', 'exam-proposed:asked', 'payment-account', 'exam-fees:late']));
    if (_key('admin-todo-all').evaluate().isNotEmpty) await _tap(tester, 'admin-todo-all');

    // still in time: the grading window; past the deadline: the date to extend
    await _tap(tester, 'admin-todo-open:exam-late:late');
    expect(find.text('Chấm kết quả thi đai'), findsOneWidget);
    Navigator.of(tester.element(find.text('Chấm kết quả thi đai'))).pop();
    await tester.pumpAndSettle();
    await _tap(tester, 'admin-todo-open:exam-late:over');
    expect(_key('exam-confirm-save'), findsOneWidget);
    expect(_key('exam-confirm-summary'), findsNothing); // only while confirming
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    await _tap(tester, 'admin-todo-message:exam-late:late');
    expect(_key('head-message-dialog'), findsOneWidget);
    expect(find.textContaining('chưa nhận được kết quả'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    await _tap(tester, 'admin-todo-open:payment-account');
    expect(find.text('Tài khoản nhận lệ phí'), findsOneWidget);
    Navigator.of(tester.element(find.text('Tài khoản nhận lệ phí'))).pop();
    await tester.pumpAndSettle();
    await _tap(tester, 'admin-todo-open:exam-fees:late');
    expect(find.byType(ExamFeesDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(ExamFeesDialog))).pop();
    await tester.pumpAndSettle();

    // the list to fill in opens on the exam's page, its club picked
    await _tap(tester, 'admin-todo-open:exam-empty:empty');
    expect(state.page, AppPage.exams);
    expect(state.adminClubId, 'c1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirming an exam says what the club sent, and takes the number from the book', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    if (_key('admin-todo-all').evaluate().isNotEmpty) await _tap(tester, 'admin-todo-all');
    await _tap(tester, 'admin-todo-open:exam-proposed:asked');
    expect(find.text('1 võ sinh trong danh sách · chưa gửi tờ trình'), findsOneWidget);
    await _tap(tester, 'decision-issue:${DecisionKind.examBoard}');
    await _tap(tester, 'exam-confirm-save');
    final e = state.examById('asked')!;
    expect(e.status, ExamStatus.confirmed);
    expect(e.decisionNo, isNotEmpty);
    // the judging board's decision keeps that same number
    final again = await state.issueDecisionNumber(DecisionKind.examBoard, 'asked', 'x', 2026);
    expect('${again.number}', e.decisionNo);
  });

  test('the next step follows the exam', () async {
    final repo = _repo();
    final state = AppState(repo, clock: () => _now);
    await state.init();
    await state.signIn('ketoan', FakeRepository.password);
    ExamNextStep next(String id) => ExamProgress.of(state, state.examById(id)!).next;
    expect(next('asked'), ExamNextStep.confirm);
    expect(next('empty'), ExamNextStep.addEntries);
    expect(next('late'), ExamNextStep.grade);
    expect(next('over'), ExamNextStep.extend);

    // the file came in: marking comes first, whatever the deadline
    repo.documentList.add(const ClubDocument(
        id: 'd1', clubId: 'c1', toFederation: true, kind: DocumentKind.examResult, examId: 'over', title: 'Kết quả', fileName: 'a.xlsx'));
    // an exam to come: its board, then its fees, then nothing to do
    repo.examList.add(_exam('soon', DateTime(2027, 1, 5)));
    repo.entryList.add(_entry('n4', 'soon'));
    await state.refresh();
    expect(next('over'), ExamNextStep.grade);
    expect(next('soon'), ExamNextStep.board);
    await state.saveExamBoard(state.examById('soon')!, const [ExamJudge(name: 'Phạm Văn Mẫu', role: 'Trưởng ban')], '5');
    expect(next('soon'), ExamNextStep.fees);
    await state.confirmFee(FeeKind.exam, 'soon', 'c1', amount: 50000);
    expect(next('soon'), ExamNextStep.none);
  });

  test('the reminder tells the deadline, or to ask for more time once it is over', () {
    final e = _exam('late', DateTime(2026, 12, 27), due: DateTime(2026, 12, 28, 23, 59));
    expect(examReminder('Lê Văn Mẫu', e, results: true, now: _now), contains('hết ngày 28/12/2026'));
    expect(examReminder('Lê Văn Mẫu', e, results: true, now: DateTime(2026, 12, 30)), contains('gia hạn'));
    expect(examReminder('Lê Văn Mẫu', e, results: false, now: _now), contains('chưa có võ sinh nào'));
    // until the exam day is over the club may add its members itself
    final coming = BeltExam(name: 'Kỳ thi mẫu', examDate: _now, clubId: 'c1', status: ExamStatus.confirmed);
    expect(examReminder('Lê Văn Mẫu', coming, results: false, now: _now), contains('thêm võ sinh từ hồ sơ'));
    expect(examReminder('Lê Văn Mẫu', coming, results: false, now: _now.add(const Duration(days: 1))), isNot(contains('từ hồ sơ')));
  });

  testWidgets('on a phone the to-do lines and the exam rows fit', (tester) async {
    final state = await _pump(tester, _repo(), size: const Size(390, 3200));
    state.pickAdminTab(kAdminTabExams);
    await tester.pumpAndSettle();
    expect(find.byType(ExamAdminRow), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
