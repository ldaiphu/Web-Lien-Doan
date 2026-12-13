import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart' show showAthleteDetail;
import 'package:presentation/screen/exams/exam_grading.dart' show showExamGradingDialog;
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

/// e1 with a Thủ khoa linked to profile a1, a pass linked to a2 and a failure.
FakeRepository _graded() {
  final repo = FakeRepository();
  repo.athleteList[0] = Athlete.fromJson({...repo.athleteList[0].toJson(), 'id': 'a1', 'belt_rank': 'Đai xanh dương'});
  repo.athleteList[1] = Athlete.fromJson({...repo.athleteList[1].toJson(), 'id': 'a2', 'belt_rank': 'Đai vàng'});
  repo.entryList.addAll(const [
    BeltExamEntry(id: 'g1', examId: 'e1', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2010,
        currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.top),
    BeltExamEntry(id: 'g2', examId: 'e1', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012,
        currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.passed),
    BeltExamEntry(id: 'g3', examId: 'e1', clubId: 'c2', fullName: 'Phan Thị Diệu', birthYear: 2011,
        currentBelt: 'Đai trắng', targetBelt: 'Đai vàng', result: ExamResult.failed),
  ]);
  return repo;
}

void main() {
  test('each certificate scan keeps its belt, number, date and decision; older profiles keep their single number', () {
    final a = Athlete.fromJson({
      'id': 'x',
      'club_id': 'c1',
      'full_name': 'A',
      'birth_year': 2010,
      'certificate_paths': ['c1/1.jpg', 'c1/2.jpg'],
      'certificate_details': [
        {'belt': 'Đai cam', 'no': '12/LĐK', 'date': '2026-05-02', 'decision': null},
        {'belt': 'Đai vàng', 'no': 'NT-1', 'date': null, 'decision': 'c1/qd.jpg'},
      ],
    });
    expect(a.certificateDetail(0).number, '12/LĐK');
    expect(a.certificateDetail(0).date, DateTime(2026, 5, 2));
    expect(a.certificateDetail(1).decisionPath, 'c1/qd.jpg');
    expect(a.certificateDetail(2).number, isNull);
    expect(a.imagePaths, contains('c1/qd.jpg'));
    expect(Athlete.fromJson({...a.toJson(), 'id': 'x'}).certificateDetails.map((d) => d.number), ['12/LĐK', 'NT-1']);

    // saved before the per-scan details: the old number belongs to the first scan
    final old = Athlete.fromJson(
        {'id': 'y', 'club_id': 'c1', 'full_name': 'B', 'birth_year': 2011, 'belt_rank': 'Đai cam', 'belt_certificate_no': 'CN-01'});
    expect(old.certificateDetail(0).number, 'CN-01');
    expect(old.certificateDetail(0).belt, 'Đai cam');
  });

  testWidgets('"Hủy cập nhật vào hồ sơ" puts the belts back, withdraws the certificates and opens the exam again',
      (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await state.publishExamResults('e1');
    expect(state.athleteById('a1')!.beltRank, 'Đai đỏ');
    expect(state.certificates.where((c) => c.forBelt), hasLength(2));

    // the profile shows the honour and the certificate issued on the web
    showAthleteDetail(tester.element(find.byType(Scaffold).first), state.athleteById('a1')!);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('belt-certificates')), findsOneWidget);
    expect(find.byKey(const ValueKey('issued-cert:MAU0000000G1')), findsOneWidget);
    expect(find.text('Thủ khoa Đai đỏ'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    expect(await state.unpublishExamResults('e1'), 2);
    expect(state.athleteById('a1')!.beltRank, 'Đai xanh dương');
    expect(state.athleteById('a2')!.beltRank, 'Đai vàng');
    expect(state.certificates.where((c) => c.forBelt), isEmpty);
    expect(state.examById('e1')!.status, ExamStatus.confirmed);

    // nothing left to undo
    await expectLater(state.unpublishExamResults('e1'), throwsA(anything));
  });

  testWidgets('a belt changed by hand since the exam stays as it is', (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await state.publishExamResults('e1');
    repo.athleteList[0] = Athlete.fromJson({...repo.athleteList[0].toJson(), 'id': 'a1', 'belt_rank': 'Đai nâu cấp 1'});
    expect(await state.unpublishExamResults('e1'), 1);
    expect(state.athleteById('a1')!.beltRank, 'Đai nâu cấp 1');
    expect(state.athleteById('a2')!.beltRank, 'Đai vàng');
  });

  testWidgets('the undo follows the certificates: results set back to pending after the update still get the belts back',
      (tester) async {
    final repo = _graded();
    repo.athleteList[2] = Athlete.fromJson({...repo.athleteList[2].toJson(), 'id': 'a3', 'belt_rank': 'Đai đỏ'});
    repo.entryList.add(const BeltExamEntry(id: 'g4', examId: 'e1', clubId: 'c1', athleteId: 'a3', fullName: 'Lê Kiểm Tra',
        birthYear: 2011, currentBelt: 'Đai đỏ', targetBelt: 'Kiểm tra đai nâu lần 2', result: ExamResult.passed));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await state.publishExamResults('e1');
    // a check level gives neither a belt nor a certificate
    expect(state.athleteById('a3')!.beltRank, 'Đai đỏ');
    expect(state.certificates.where((c) => c.forBelt), hasLength(2));

    // what happened on the live exam "test": every result back to pending, the belts still new
    for (final (i, e) in repo.entryList.indexed.toList()) {
      if (e.examId == 'e1') repo.entryList[i] = e.copyWith(result: ExamResult.pending);
    }
    await state.refresh();
    expect(state.athleteById('a1')!.beltRank, 'Đai đỏ');

    // the confirm counts the two certificates, not the (now pending) passes
    showExamGradingDialog(tester.element(find.byType(Scaffold).first), state.examById('e1')!);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('grade-unpublish')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cấp đai của 2 võ sinh'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Hủy cập nhật'));
    await tester.pumpAndSettle();

    expect(state.athleteById('a1')!.beltRank, 'Đai xanh dương');
    expect(state.athleteById('a2')!.beltRank, 'Đai vàng');
    expect(state.athleteById('a3')!.beltRank, 'Đai đỏ');
    expect(state.certificates.where((c) => c.forBelt), isEmpty);
    expect(state.examById('e1')!.status, ExamStatus.confirmed);
  });
}
