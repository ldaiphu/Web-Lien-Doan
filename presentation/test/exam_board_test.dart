import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    examTime: '08:30',
    commune: 'Xã Mẫu Một',
    location: 'Nhà văn hóa mẫu',
    clubId: 'c1',
    guestClubIds: const ['c2'],
  ));
  repo.documentList.add(ClubDocument(
    id: 'd1',
    clubId: 'c1',
    toFederation: true,
    kind: DocumentKind.examApplication,
    examId: 'e2',
    title: 'Tờ trình tổ chức thi lên đai (bản tự tạo, 3 võ sinh) – Kỳ thi thăng đai CLB mẫu',
    filePath: 'x.pdf',
    fileName: 'x.pdf',
    createdAt: DateTime(2099, 3, 2, 9),
  ));
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, Size size, String email) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(email, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

void main() {
  for (final size in const [Size(390, 2400), Size(1440, 2400)]) {
    testWidgets('a club proposes a board apart from its note, and the office takes it (${size.width.toInt()} px)', (tester) async {
      final repo = _repo();
      final state = await _pump(tester, repo, size, FakeRepository.coachEmail);
      state.go(AppPage.exams);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sửa kỳ thi').first);
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('exam-propose-add'));
      for (final (i, name) in ['Đề Xuất Một', 'Đề Xuất Hai'].indexed) {
        await tester.ensureVisible(add);
        await tester.tap(add);
        await tester.pumpAndSettle();
        await tester.enterText(_field('exam-propose-name:$i'), name);
      }
      await tester.enterText(_field('exam-note'), 'Mặc võ phục trắng');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      final saved = repo.examList.firstWhere((e) => e.id == 'e2');
      expect(saved.note, 'Mặc võ phục trắng');
      expect([for (final j in saved.proposedJudges) (j.name, j.role)], [('Đề Xuất Một', 'Trưởng ban'), ('Đề Xuất Hai', 'Phó ban')]);
      expect(saved.toJson().toString(), isNot(contains('Đề Xuất')));
      expect(find.textContaining('Đề Xuất Một'), findsWidgets);

      await state.signOut();
      await tester.pumpAndSettle();
      state.go(AppPage.exams);
      await tester.pumpAndSettle();
      expect(find.textContaining('Đề Xuất Một'), findsNothing);

      state.go(AppPage.home);
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      await tester.pumpAndSettle();
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-board-open')), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(const ValueKey('exam-board-open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('exam-board-take-proposal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('exam-board-save')));
      await tester.pumpAndSettle();
      expect([for (final j in repo.examList.firstWhere((e) => e.id == 'e2').judges) j.name], ['Đề Xuất Một', 'Đề Xuất Hai']);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(390, 2400), Size(1440, 2400)]) {
    testWidgets('the kế toán enters the judging board and the decision is made from it (${size.width.toInt()} px)', (tester) async {
      final repo = _repo();
      final state = await _pump(tester, repo, size, FakeRepository.masterEmail);
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-board-open')), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(const ValueKey('exam-board-open')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exam-board-dialog')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // five rows to start: Trưởng ban, Phó ban and three Ủy viên
      for (final (i, role) in ExamJudge.standardBoard.indexed) {
        expect(find.descendant(of: find.byKey(ValueKey('exam-board-role:$i')), matching: find.text(role)), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('exam-board-role:5')), findsNothing);
      await tester.enterText(_field('exam-board-number'), '105');
      await tester.enterText(_field('exam-board-name:0'), 'Giám Khảo Một');
      await tester.enterText(_field('exam-board-position:0'), 'Phó Chủ tịch Liên đoàn');
      await tester.tap(find.byKey(const ValueKey('exam-board-pick')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(repo.boardList.first.fullName).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('exam-board-remove:2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('exam-board-add')));
      await tester.tap(find.byKey(const ValueKey('exam-board-add')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const ValueKey('exam-board-role:4')), matching: find.text('Ủy viên')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('exam-board-save')));
      await tester.tap(find.byKey(const ValueKey('exam-board-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exam-board-dialog')), findsNothing);
      expect(tester.takeException(), isNull);

      final saved = repo.examList.firstWhere((e) => e.id == 'e2');
      expect(saved.decisionNo, '105');
      expect(saved.judges, [
        const ExamJudge(name: 'Giám Khảo Một', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban'),
        ExamJudge(name: repo.boardList.first.fullName, position: repo.boardList.first.title ?? '', role: 'Phó ban'),
      ]);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-board-summary')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Trưởng ban Giám Khảo Một'), findsOneWidget);

      // reopened: the day of the decision is today, the request date that of the request sent
      await tester.tap(find.byKey(const ValueKey('exam-board-open')));
      await tester.pumpAndSettle();
      String text(String key) => tester.widget<EditableText>(_field(key)).controller.text;
      final now = DateTime.now();
      expect(text('exam-board-date'), '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}');
      expect(text('exam-board-request-date'), '02/03/2099');
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();

      final decision = examBoardDecision(state, state.examById('e2')!);
      expect(decision.numberLine, 'Số: 105/QĐ-LĐKRT');
      expect(decision.grounds[1], startsWith('Căn cứ Tờ trình số 1/TTr-CLB ngày 02/03/2099 của Câu lạc bộ Karate'));
      expect(decision.clubs, [state.clubName('c1'), state.clubName('c2')], reason: 'the invited club too');
      expect(decision.timeLine, '1. Thời gian: 08h30 ngày 15/03/2099 (Chủ nhật)');
    });
  }

  testWidgets('a board with a nameless row is refused and closing asks first', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo, const Size(1440, 2400), FakeRepository.masterEmail);
    state.openExam('e2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-board-open')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('exam-board-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('exam-board-save')));
    await tester.pumpAndSettle();
    expect(find.text('Nhập ít nhất một thành viên Ban giám khảo.'), findsOneWidget);
    await tester.enterText(_field('exam-board-position:1'), 'HLV Karate');
    await tester.tap(find.byKey(const ValueKey('exam-board-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Điền họ và tên cho mỗi thành viên'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ các thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-board-dialog')), findsNothing);
    expect(repo.examList.firstWhere((e) => e.id == 'e2').judges, isEmpty);
  });

  testWidgets('the admin exam row opens the board too', (tester) async {
    final state = await _pump(tester, _repo(), const Size(1440, 2400), FakeRepository.masterEmail);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:$kAdminTabExams')));
    await tester.pumpAndSettle();
    // the red button while the exam is confirmed and has candidates, else in the "⋯" menu
    await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-menu:e2')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('exam-menu:e2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu:QĐ Ban giám khảo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-board-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clubs do not see the board button', (tester) async {
    final state = await _pump(tester, _repo(), const Size(1440, 2400), FakeRepository.coachEmail);
    state.openExam('e2');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-board-open')), findsNothing);
  });
}
