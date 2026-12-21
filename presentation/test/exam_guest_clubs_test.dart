import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

BeltExamEntry _entry(String id, String exam, String club, String name) => BeltExamEntry(
      id: id,
      examId: exam,
      clubId: club,
      fullName: name,
      birthYear: 2012,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
    );

FakeRepository _repo({DateTime? deadline}) {
  final repo = FakeRepository();
  // Organized by the coach's club (c1), with Karate Center (c2) invited.
  repo.examList.add(BeltExam(id: 'own', name: 'Kỳ thi CLB mời', examDate: DateTime(2099, 3, 15), clubId: 'c1', guestClubIds: const ['c2']));
  // Organized by Karate Center, with the coach's club invited.
  repo.examList.add(BeltExam(
    id: 'guest',
    name: 'Kỳ thi được mời',
    examDate: DateTime(2099, 4, 15),
    clubId: 'c2',
    guestClubIds: const ['c1'],
    registrationDeadline: deadline,
  ));
  // Organized by Karate Center, without the coach's club.
  repo.examList.add(BeltExam(id: 'other', name: 'Kỳ thi CLB khác', examDate: DateTime(2099, 5, 15), clubId: 'c2'));
  repo.entryList
    ..add(_entry('x1', 'own', 'c1', 'Võ Sinh Nhà'))
    ..add(_entry('x2', 'own', 'c2', 'Võ Sinh Khách'))
    ..add(_entry('x3', 'guest', 'c2', 'Võ Sinh Chủ Nhà'));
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
  test('an invited club may change its entries until the list deadline, while the exam waits', () {
    final now = DateTime(2099, 3, 1);
    final e = BeltExam(name: 'x', examDate: DateTime(2099, 3, 15), clubId: 'c2', guestClubIds: const ['c1']);
    expect(e.openForAt('c2', now), isTrue);
    expect(e.openForAt('c1', now), isTrue);
    expect(e.openForAt('c9', now), isFalse);
    expect(e.openForAt(null, now), isFalse);
    final late = BeltExam(
      name: 'x',
      examDate: DateTime(2099, 3, 15),
      clubId: 'c2',
      guestClubIds: const ['c1'],
      registrationDeadline: DateTime(2099, 2, 1),
    );
    expect(late.openForAt('c1', now), isFalse);
    expect(late.openForAt('c2', now), isTrue, reason: 'the organizer keeps its list until the federation confirms');
    expect(e.copyWith(status: ExamStatus.confirmed).openForAt('c1', now), isFalse);
    expect(BeltExam.fromJson({...{'id': 'i', 'name': 'x', 'exam_date': '2099-03-15'}, 'guest_club_ids': ['c1']}).guestClubIds, ['c1']);
    expect(BeltExam(name: 'x', examDate: DateTime(2099), guestClubIds: const ['c1']).toJson()['guest_club_ids'], isEmpty,
        reason: 'a federation exam invites nobody');
  });

  testWidgets('the organizer sees and may remove the candidates of the clubs it invited', (tester) async {
    final state = await _pump(tester, _repo());
    expect({for (final e in state.visibleExams) e.id}, containsAll(['own', 'guest']));
    expect(state.visibleExams.any((e) => e.id == 'other'), isFalse);
    expect([for (final e in state.visibleExamEntries) e.id]..sort(), ['x1', 'x2']);
    expect(examRequest(state, state.beltExams.firstWhere((e) => e.id == 'own')).countLine, '- Số lượng: 2 võ sinh.');

    state.openExam('own');
    await tester.pumpAndSettle();
    expect(find.textContaining('Cùng tham gia: Karate Center'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Võ Sinh Khách'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Karate Center'), findsWidgets);
    expect(find.byTooltip('Xóa'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an invited club enters its own candidates and sees only them', (tester) async {
    final state = await _pump(tester, _repo());
    state.openExam('guest');
    await tester.pumpAndSettle();
    expect(find.textContaining('Câu lạc bộ của bạn được mời cùng tham gia'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Chọn nhanh từ hồ sơ'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Chọn nhanh từ hồ sơ'), findsOneWidget);
    expect(find.text('Võ Sinh Chủ Nhà'), findsNothing, reason: 'an invited club sees only its own candidates');
  });

  testWidgets('after the list deadline an invited club can no longer add candidates', (tester) async {
    final locked = await _pump(tester, _repo(deadline: DateTime(2000)));
    locked.openExam('guest');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('hết hạn chốt danh sách'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Chọn nhanh từ hồ sơ'), findsNothing);
  });

  testWidgets('the exam form invites clubs from the directory and saves them', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    state.openExam('own');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sửa kỳ thi').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-guest:c2')), findsOneWidget);
    await tester.tap(find.byTooltip('Bỏ mời'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-guest:c2')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('exam-guest-add')));
    await tester.tap(find.byKey(const ValueKey('exam-guest-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karate Center').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-guest:c2')), findsOneWidget);
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(repo.examList.firstWhere((e) => e.id == 'own').guestClubIds, ['c2']);
    expect(tester.takeException(), isNull);
  });
}
