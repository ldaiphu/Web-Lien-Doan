import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    clubId: 'c1',
    status: ExamStatus.confirmed,
    resultsDue: DateTime(2099, 3, 22),
    judges: const [ExamJudge(name: 'Nguyễn Văn Một', role: 'Trưởng ban'), ExamJudge(salutation: 'Bà', name: 'Trần Thị Hai')],
  ));
  for (final (i, name) in const ['Võ Sinh Một', 'Võ Sinh Hai'].indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: 'c1',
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

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

ExamJudgeLink _link(String token, int judge) =>
    ExamJudgeLink(examId: 'e2', judge: judge, judgeName: 'GK $judge', token: token, expiresAt: DateTime.now().add(const Duration(hours: 5)));

void main() {
  for (final size in const [Size(390, 1600), Size(1440, 1600)]) {
    testWidgets('the club opens a link per judge and takes their average into the sheet (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _repo();
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      await tester.pumpAndSettle();
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, _k('exam-marks'));

      await _tap(tester, _k('mark-judge-links'));
      expect(_k('judge-links-dialog'), findsOneWidget);
      expect(_k('judge-count:2'), findsOneWidget);
      await _tap(tester, _k('judge-links-open'));
      expect([for (final l in repo.judgeLinkList) l.judgeName], ['Ông Nguyễn Văn Một', 'Bà Trần Thị Hai']);
      expect(find.text('Giám khảo 1 · Ông Nguyễn Văn Một'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // the two judges mark on their phones
      final [one, two] = repo.judgeLinkList;
      await repo.saveExamJudgeMarks(one.token, 'm0', {ExamPart.kata: const ExamMark.score(7), ExamPart.kumite: const ExamMark.verdict(true)});
      await repo.saveExamJudgeMarks(two.token, 'm0', {ExamPart.kata: const ExamMark.score(8), ExamPart.kumite: const ExamMark.verdict(true)},
          verdict: true);
      await repo.saveExamJudgeMarks(one.token, 'm1', const {}, verdict: false);
      await repo.saveExamJudgeMarks(two.token, 'm1', const {}, verdict: false);
      await _tap(tester, find.text('Đóng').last);

      await _tap(tester, _k('mark-judge-pull'));
      await _tap(tester, find.text('Lấy điểm'));
      expect(tester.widget<TextField>(_k('mark:m0|kata')).controller!.text, '7,5');
      await _tap(tester, _k('mark-save'));
      expect(repo.markRows['m0']!.marks, {ExamPart.kata: const ExamMark.score(7.5), ExamPart.kumite: const ExamMark.verdict(true)});
      expect(repo.markRows['m0']!.chosen, ExamResult.passed, reason: 'one judge said Đạt, none Không đạt');
      expect(repo.markRows['m1']!.chosen, ExamResult.failed);
    });
  }

  for (final size in const [Size(390, 900), Size(1440, 900)]) {
    testWidgets('a judge marks on the link page and each candidate saves by itself (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _repo()..judgeLinkList.add(_link('tok1', 1));
      final state = AppState(repo);
      await state.init();
      await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.test/cham-thi/tok1')));
      await tester.pumpAndSettle();
      expect(find.text('Giám khảo 1 · GK 1'), findsOneWidget);
      expect(find.text('0/2'), findsOneWidget);

      for (final p in ExamPart.values) {
        await _tap(tester, _k('judge-mark:m0|${p.name}'));
        await _tap(tester, _k('judge-score:6,5'));
      }
      expect(find.text('6,5'), findsNWidgets(5));
      expect(find.text('0/2'), findsOneWidget, reason: 'done once the verdict is given too');
      await _tap(tester, _k('judge-verdict:m0:false'));
      // a score picked again can be cleared
      await _tap(tester, _k('judge-mark:m1|kata'));
      await _tap(tester, _k('judge-score:4'));
      await _tap(tester, _k('judge-mark:m1|kata'));
      await _tap(tester, _k('judge-score-clear'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(repo.judgeMarkRows['m0']![1], {for (final p in ExamPart.values) p: const ExamMark.score(6.5)});
      expect(repo.judgeMarkRows['m1']?[1], isNull);
      expect(repo.judgeVerdictRows['m0'], {1: false});
      expect(find.text('1/2'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // a part marked only Đạt / Không đạt
      await _tap(tester, _k('judge-mode:kihon'));
      await _tap(tester, _k('judge-mark:m1|kihon'));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.judgeMarkRows['m1']![1], {ExamPart.kihon: const ExamMark.verdict(true)});
    });
  }

  testWidgets('a closed or unknown link says so', (tester) async {
    final state = AppState(_repo());
    await state.init();
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.test/cham-thi/nope')));
    await tester.pumpAndSettle();
    expect(_k('judge-page-closed'), findsOneWidget);
  });

  testWidgets('once the club sent its sheet, the judge only sees the marks', (tester) async {
    final repo = _repo()..judgeLinkList.add(_link('tok1', 1));
    repo.marksSentAt['e2'] = DateTime.now();
    final state = AppState(repo);
    await state.init();
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.test/cham-thi/tok1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('chỉ xem được điểm'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget); // only the search box
    await tester.tap(find.text('–').first);
    await tester.pumpAndSettle();
    expect(_k('judge-score:5'), findsNothing);
    await expectLater(repo.saveExamJudgeMarks('tok1', 'm0', {ExamPart.kata: const ExamMark.score(7)}), throwsA(isA<AppException>()));
  });
}
