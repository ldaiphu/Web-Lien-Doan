import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/screen/exams/exam_result_screen.dart';
import 'package:presentation/state/app_state.dart';

import 'preview_exam_groups.dart';
import 'fake_repository.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('the club divides into groups, projects them and names the honours (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = examGroupsDemo();
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      await tester.pumpAndSettle();
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, _k('exam-marks'));

      await _tap(tester, _k('mark-groups'));
      await _tap(tester, _k('exam-group-divide'));
      // 11 + 6 + 3 in sixes: 6, 5, 6, 3
      expect(_k('exam-group:4'), findsOneWidget);
      expect(_k('exam-group:5'), findsNothing);
      await _tap(tester, _k('exam-groups-save'));
      final saved = repo.groupings['e2']!;
      expect([for (final g in saved.groups) g.seats.length], [6, 5, 6, 3]);
      expect(find.text('Nhóm 1 · Đai vàng'), findsWidgets);

      await _tap(tester, _k('mark-project'));
      // the last group still waits for two results
      expect(tester.widget<OutlinedButton>(find.descendant(of: _k('result-show:4'), matching: find.byType(OutlinedButton))).onPressed, isNull);
      await _tap(tester, _k('result-show:1'));
      expect(find.textContaining('đang chiếu'), findsOneWidget);

      await _tap(tester, _k('honor-pick:top:0'));
      await _tap(tester, find.textContaining(' · Đai').last);
      expect(find.byWidgetPredicate((w) => '${w.key}'.contains('honor-remove:')), findsOneWidget);
      await _tap(tester, _k('honor-show:top'));
      expect(find.text('Mở tên thủ khoa'), findsOneWidget);
      await _tap(tester, _k('honor-show:top'));
      expect(find.text('Công bố thủ khoa'), findsOneWidget);
      await _tap(tester, find.text('Đóng').last);
      // kept with the marks until saved
      expect(repo.markRows.values.where((m) => m.chosen == ExamResult.top), isEmpty);
      await _tap(tester, _k('mark-save'));
      expect(repo.markRows.values.where((m) => m.chosen == ExamResult.top), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('groups go up by themselves once every judge finished them, and go round', (tester) async {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = examGroupsDemo();
    repo.markRows.clear();
    repo.judgeLinkList.add(ExamJudgeLink(examId: 'e2', judge: 2, token: 'gk2', expiresAt: DateTime.now().add(const Duration(days: 1))));
    final g = repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.openExam('e2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-marks'));
    await _tap(tester, _k('mark-project'));
    final p = tester.widget<ExamResultControl>(_k('result-control-root')).projector;
    Future<void> marks(int group, int judge, {bool whole = true}) async {
      for (final s in g.groups[group - 1].seats) {
        await repo.saveExamJudgeMarks('gk$judge', s.entryId, {for (final x in ExamPart.values) x: const ExamMark.score(7)},
            verdict: whole ? true : null);
      }
    }

    Future<void> turn() async {
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
    }

    await _tap(tester, _k('result-auto'));
    expect((p.current, p.frame.kind), (null, ExamScreenKind.waiting));
    // one judge of two, then a judge without a verdict yet: nothing goes up
    await marks(1, 1);
    await marks(2, 1);
    await marks(2, 2, whole: false);
    await turn();
    expect(p.current, isNull);
    await marks(1, 2);
    await turn();
    expect((p.current, p.frame.people.length, p.frame.next), (1, 6, 'Nhóm 2 · Đai vàng'));
    await turn();
    expect(p.current, 1);
    await marks(3, 1);
    await marks(3, 2);
    // an even split waits for the board
    final split = g.groups[2].seats.first.entryId;
    repo.judgeVerdictRows[split]![2] = false;
    await turn();
    expect(p.current, 1);
    repo.judgeVerdictRows[split]![2] = true;
    await turn();
    expect(p.current, 3);
    await turn();
    expect(p.current, 1);
    // the newest group first, before the round goes on
    await marks(2, 2);
    await turn();
    expect(p.current, 2);
    await turn();
    expect(p.current, 3);
    // goes on with the window closed; the honours stop it
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();
    await turn();
    expect(p.current, 1);
    p.hold(ExamScreenKind.top);
    await turn();
    expect((p.auto, p.frame.kind), (false, ExamScreenKind.top));
    // nothing was saved by itself
    expect(repo.markRows, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('judges who share the parts out: their groups go up by themselves too, and a part failed is not passed', (tester) async {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = examGroupsDemo();
    repo.markRows.clear();
    repo.judgeLinkList.clear();
    const parts = [{ExamPart.kata, ExamPart.waza}, {ExamPart.kumite}, {ExamPart.kihon, ExamPart.fitness}];
    for (final (i, p) in parts.indexed) {
      repo.judgeLinkList.add(ExamJudgeLink(
          examId: 'e2', judge: i + 1, token: 'gk${i + 1}', expiresAt: DateTime.now().add(const Duration(days: 1)), parts: p));
    }
    final g = repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.openExam('e2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-marks'));
    await _tap(tester, _k('mark-project'));
    final p = tester.widget<ExamResultControl>(_k('result-control-root')).projector;
    final seats = [for (final s in g.groups.first.seats) s.entryId];
    Future<void> marks(int judge, {String? fails}) async {
      for (final id in seats) {
        final ok = id != fails;
        await repo.saveExamJudgeMarks('gk$judge', id, {for (final x in parts[judge - 1]) x: ExamMark.score(ok ? 7 : 3)}, verdict: ok);
      }
    }

    await _tap(tester, _k('result-auto'));
    await marks(1);
    await marks(3);
    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(p.current, isNull, reason: 'the kumite judge is still marking');
    // two judges of three say Đạt, but nobody else marks kumite
    await marks(2, fails: seats.first);
    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(p.current, 1);
    expect([for (final id in seats) p.resultOf(id)], [ExamResult.failed, for (final _ in seats.skip(1)) ExamResult.passed]);
    expect(p.frame.people, hasLength(seats.length - 1), reason: 'the screen names those who passed');
    p.auto = false;
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part no judge marks is left out with a note, or waited for once the club types it', (tester) async {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = examGroupsDemo();
    repo.markRows.clear();
    repo.judgeLinkList.clear();
    const parts = {ExamPart.kata, ExamPart.waza, ExamPart.kumite, ExamPart.kihon};
    repo.judgeLinkList.add(
        ExamJudgeLink(examId: 'e2', judge: 1, token: 'gk1', expiresAt: DateTime.now().add(const Duration(days: 1)), parts: parts));
    final g = repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.openExam('e2');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
    await _tap(tester, _k('exam-marks'));
    await _tap(tester, _k('mark-project'));
    final p = tester.widget<ExamResultControl>(_k('result-control-root')).projector;
    final seats = [for (final s in g.groups.first.seats) s.entryId];
    for (final id in seats) {
      await repo.saveExamJudgeMarks('gk1', id, {for (final x in parts) x: const ExamMark.score(7)}, verdict: true);
    }
    Future<void> turn() async {
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
    }

    await _tap(tester, _k('result-auto'));
    expect((p.current, p.frame.people.length), (1, seats.length));
    expect(find.descendant(of: _k('result-left-out'), matching: find.textContaining('Chưa ai chấm Thể lực')), findsOneWidget);
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();

    // the exam has that part after all: nobody goes up before the club marked it
    await tester.enterText(_k('mark:${seats.first}|fitness'), '3');
    await turn();
    expect((p.current, p.frame.kind), (null, ExamScreenKind.waiting));
    for (final id in seats.skip(1)) {
      await tester.enterText(_k('mark:$id|fitness'), '7');
    }
    await turn();
    expect(p.current, 1);
    expect([for (final id in seats) p.resultOf(id)], [ExamResult.failed, for (final _ in seats.skip(1)) ExamResult.passed]);
    expect(p.leftOut!(), isEmpty);
    p.auto = false;
    expect(tester.takeException(), isNull);
  });

  testWidgets('the portrait switch of the control window shows once a master allowed it', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = examGroupsDemo();
    repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    Future<void> control(Matcher shown) async {
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      await tester.pumpAndSettle();
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(_k('exam-marks'), 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, _k('exam-marks'));
      await _tap(tester, _k('mark-project'));
      expect(_k('result-control'), findsOneWidget);
      expect(_k('result-show-photos'), shown);
      if (_k('result-show-photos').evaluate().isNotEmpty) {
        await _tap(tester, _k('result-show-photos'));
        expect(tester.widget<Switch>(_k('result-show-photos')).value, isTrue);
      }
      await _tap(tester, find.text('Đóng').last);
      await state.signOut();
      tester.state<NavigatorState>(find.byType(Navigator).last).popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
    }

    await control(findsNothing);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.openAdminTab(kAdminTabExams);
    await tester.pumpAndSettle();
    await _tap(tester, _k('exam-photos-allowed'));
    expect(repo.federation.examPhotos, isTrue);
    await state.signOut();
    await control(findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('portraits go to the screen only while the switch is on', (tester) async {
    final repo = examGroupsDemo();
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    repo.pictureUrls.addAll({for (final a in repo.athleteList) ?a.portraitPath: 'https://example.test/${a.id}'});
    final entries = state.examEntries.where((e) => e.examId == 'e2').toList();
    final groups = ExamGrouping.divide(entries);
    final p = ExamProjector(
      state: state,
      exam: repo.examList.firstWhere((e) => e.id == 'e2'),
      entries: () => entries,
      groups: () => groups,
      resultOf: (_) => ExamResult.passed,
      readyOf: (_) => true,
    );
    addTearDown(p.dispose);
    Iterable<String> photos() => p.frame.people.map((x) => x.photo).nonNulls;
    p.showGroup(groups.groups.first);
    await tester.pump();
    expect((p.frame.people.length, photos().length), (6, 0));
    // a master has to allow it first
    p.showPhotos = true;
    await tester.pump();
    expect(photos(), isEmpty);
    await expectLater(state.saveExamPhotos(true), throwsA(isA<AppException>()));
    state.federation = state.federation.copyWith(examPhotos: true);
    p.showPhotos = true;
    await tester.pump();
    final count = photos().length;
    expect(count, inInclusiveRange(1, 5));
    p.showPhotos = false;
    expect(photos(), isEmpty);
    p.showPhotos = true;
    expect(photos(), hasLength(count));
    final holder = entries.firstWhere((e) => e.athleteId == 'g0');
    p.hold(ExamScreenKind.top);
    expect(p.frame.people, isEmpty);
    p.hold(ExamScreenKind.top, [holder]);
    expect(photos(), ['https://example.test/g0']);
    p.showPhotos = false;
    expect((p.frame.kind, p.frame.people.single.name, photos().length), (ExamScreenKind.top, holder.fullName, 0));
  });

  testWidgets('a judge sees the group being examined and goes on to the next', (tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = examGroupsDemo();
    final g = repo.groupings['e2'] = ExamGrouping.divide(repo.entryList.where((e) => e.examId == 'e2').toList());
    await tester.pumpWidget(LienDoanApp(state: AppState(repo), location: Uri.parse('/cham-thi/gk1')));
    await tester.pumpAndSettle();
    Finder rows() => find.byWidgetPredicate((w) => '${w.key}'.contains('judge-entry:'));
    expect(rows(), findsNWidgets(6));
    expect(_k('judge-entry:${g.groups.first.seats.first.entryId}'), findsOneWidget);
    await _tap(tester, _k('judge-next-group'));
    expect(rows(), findsNWidgets(5));
    expect(_k('judge-entry:${g.groups[1].seats.first.entryId}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the big screen shows a full group and the honours without overflow', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    ExamScreenPerson p(int i, ExamResult r, {bool photo = false}) =>
        ExamScreenPerson(photo: photo && i != 2 ? 'https://example.test/$i' : null, number: i, name: 'Nguyễn Hoàng Bảo Trâm Anh $i', birthYear: 2014, club: 'CLB Karate mẫu', level: 'Đai vàng', result: r);
    for (final size in const [Size(1920, 1080), Size(1024, 768), Size(390, 844)]) {
      tester.view.physicalSize = size;
      for (final f in [
        const ExamScreenFrame(exam: 'Kỳ thi mẫu'),
        for (final n in const [0, 4, 12, 20])
          ExamScreenFrame.ofGroup(exam: 'Kỳ thi mẫu', heading: 'Nhóm 1 · Đai vàng', next: 'Nhóm 2 · Đai cam', people: [for (var i = 1; i <= n; i++) p(i, ExamResult.passed)]),
        for (final n in const [3, 6, 12, 20])
          ExamScreenFrame.ofGroup(exam: 'Kỳ thi mẫu', heading: 'Nhóm 1 · Đai vàng', next: 'Nhóm 2 · Đai cam', people: [for (var i = 1; i <= n; i++) p(i, ExamResult.passed, photo: true)]),
        ExamScreenFrame(kind: ExamScreenKind.top, exam: 'Kỳ thi mẫu', people: [for (var i = 1; i <= 3; i++) p(i, ExamResult.top, photo: true)]),
        const ExamScreenFrame(kind: ExamScreenKind.top, exam: 'Kỳ thi mẫu'),
        ExamScreenFrame(kind: ExamScreenKind.runnerUp, exam: 'Kỳ thi mẫu', people: [for (var i = 1; i <= 3; i++) p(i, ExamResult.runnerUp)]),
        ExamScreenFrame(kind: ExamScreenKind.top, exam: 'Kỳ thi mẫu', people: [p(1, ExamResult.top)]),
      ]) {
        await tester.pumpWidget(MaterialApp(home: ExamResultScreen(key: UniqueKey(), initialFrame: f)));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull, reason: '$size ${f.kind} ${f.people.length}');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}
