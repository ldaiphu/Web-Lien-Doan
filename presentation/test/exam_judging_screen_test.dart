import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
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
    judgeLinks: true,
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
      expect(find.text('1/2'), findsOneWidget, reason: 'every part marked: the verdict fills itself in');
      // the judge may still overrule the verdict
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

      // one "Cách ghi" for every part: Đạt / Không đạt, then a tap cycles Đạt, Không đạt
      expect(_k('judge-mode:kihon'), findsNothing);
      await _tap(tester, _k('judge-mode:verdict'));
      await _tap(tester, _k('judge-mark:m1|kihon'));
      await _tap(tester, _k('judge-mark:m1|kata'));
      await _tap(tester, _k('judge-mark:m1|kata'));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.judgeMarkRows['m1']![1], {ExamPart.kihon: const ExamMark.verdict(true), ExamPart.kata: const ExamMark.verdict(false)});
      // and back to scores
      await _tap(tester, _k('judge-mode:score'));
      await _tap(tester, _k('judge-mark:m1|waza'));
      expect(_k('judge-score:7,5'), findsOneWidget);
    });
  }

  for (final size in const [Size(390, 1600), Size(1440, 1600)]) {
    testWidgets('the club gives each judge their parts, and changes them on an open link (${size.width.toInt()} px)', (tester) async {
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

      // judge 1 marks Kata and Waza, judge 2 Kumite and Kihon: nobody has Thể lực
      for (final p in const ['kumite', 'kihon', 'fitness']) {
        await _tap(tester, _k('judge-part:1:$p'));
      }
      for (final p in const ['kata', 'waza', 'fitness']) {
        await _tap(tester, _k('judge-part:2:$p'));
      }
      expect(_k('judge-parts-unmarked'), findsOneWidget);
      expect(find.textContaining('Chưa có giám khảo chấm Thể lực'), findsOneWidget);
      await _tap(tester, _k('judge-links-open'));
      final [one, two] = repo.judgeLinkList;
      expect(one.parts, {ExamPart.kata, ExamPart.waza});
      expect(two.parts, {ExamPart.kumite, ExamPart.kihon});
      await expectLater(repo.saveExamJudgeMarks(one.token, 'm0', {ExamPart.kumite: const ExamMark.score(7)}), throwsA(isA<AppException>()));

      // on the open link: give judge 2 Thể lực too, and take Waza from judge 1 after a mark
      await repo.saveExamJudgeMarks(one.token, 'm0', {ExamPart.kata: const ExamMark.score(7), ExamPart.waza: const ExamMark.score(6)});
      await _tap(tester, _k('judge-part:2:fitness'));
      expect(repo.judgeLinkList[1].parts, contains(ExamPart.fitness));
      expect(_k('judge-parts-unmarked'), findsNothing);
      await _tap(tester, _k('judge-part:1:waza'));
      await _tap(tester, find.text('Bỏ phần này'));
      expect(repo.judgeLinkList[0].parts, {ExamPart.kata});
      expect(repo.judgeMarkRows['m0']![1], {ExamPart.kata: const ExamMark.score(7)});
      // the last part of a judge stays
      await _tap(tester, _k('judge-part:1:kata'));
      expect(repo.judgeLinkList[0].parts, {ExamPart.kata});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a judge sees and marks only the parts given to them', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo()..judgeLinkList.add(_link('tok1', 1).copyWith(parts: {ExamPart.kata, ExamPart.kumite}));
    final state = AppState(repo);
    await state.init();
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.test/cham-thi/tok1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bạn chấm Kata, Kumite'), findsOneWidget);
    expect(_k('judge-mark:m0|waza'), findsNothing);
    expect(_k('judge-mode:verdict'), findsOneWidget);
    for (final p in const ['kata', 'kumite']) {
      await _tap(tester, _k('judge-mark:m0|$p'));
      await _tap(tester, _k('judge-score:8'));
    }
    // a part below 5 makes the verdict Không đạt by itself
    await _tap(tester, _k('judge-mark:m1|kata'));
    await _tap(tester, _k('judge-score:4'));
    await _tap(tester, _k('judge-mark:m1|kumite'));
    await _tap(tester, _k('judge-score:8'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget, reason: 'done with the two parts given: the verdict follows the marks');
    expect(repo.judgeVerdictRows['m0'], {1: true});
    expect(repo.judgeVerdictRows['m1'], {1: false});
    expect(repo.judgeMarkRows['m0']![1], {ExamPart.kata: const ExamMark.score(8), ExamPart.kumite: const ExamMark.score(8)});
    expect(tester.takeException(), isNull);
  });

  testWidgets('only a master allows judges\' links for an exam; off, the club types its marks and the links stop', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo()..judgeLinkList.add(_link('tok1', 1));
    repo.examList.last = repo.examList.last.copyWith(judgeLinks: false);
    expect(await repo.examJudgeSheet('tok1'), isNull, reason: 'a link works only while the exam is allowed');
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();

    // the club sees no judges' buttons yet, and cannot open links itself
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.openExam('e2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-marks'));
    expect(_k('mark-judge-links'), findsNothing);
    expect(_k('mark-judge-pull'), findsNothing);
    await expectLater(repo.openExamJudgeLinks('e2', ['A'], 1), throwsA(isA<AppException>()));
    await expectLater(repo.setExamJudgeLinksAllowed('e2', true), throwsA(isA<AppException>()));
    await _tap(tester, find.text('Đóng').last);
    await state.signOut();
    await tester.pumpAndSettle();

    // the master allows it from the exam's menu
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await _tap(tester, _k('admin-tab:$kAdminTabExams'));
    await tester.scrollUntilVisible(_k('exam-menu:e2'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-menu:e2'));
    await _tap(tester, _k('menu:Cho phép link giám khảo'));
    expect(repo.examList.last.judgeLinks, isTrue);
    expect(_k('exam-judge-links-on:e2'), findsOneWidget);
    expect(await repo.examJudgeSheet('tok1'), isNotNull);

    // and turns it off again, after a question
    await _tap(tester, _k('exam-menu:e2'));
    await _tap(tester, _k('menu:Tắt link giám khảo'));
    await _tap(tester, find.text('Tắt'));
    expect(repo.examList.last.judgeLinks, isFalse);
    expect(await repo.examJudgeSheet('tok1'), isNull);
    expect(tester.takeException(), isNull);
  });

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
