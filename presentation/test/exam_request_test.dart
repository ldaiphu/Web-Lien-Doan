import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.athleteList.add(const Athlete(
    id: 'head1',
    clubId: 'c1',
    fullName: 'Nguyễn Văn Mẫu',
    birthYear: 1985,
    gender: 'Nam',
    position: MemberPosition.clubHead,
  ));
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    examTime: '07:30',
    commune: 'Phường Xuân Hương - Đà Lạt',
    location: 'Nhà tập mẫu',
    clubId: 'c1',
  ));
  repo.examList.add(BeltExam(id: 'e3', name: 'Kỳ thi chưa đủ thông tin', examDate: DateTime(2099, 6, 20), clubId: 'c1'));
  for (final (i, name) in ['Võ Sinh Một', 'Võ Sinh Hai', 'Võ Sinh Ba'].indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: 'c1',
      fullName: name,
      birthYear: 2012 + i,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: i == 0 ? 'Đai cam' : 'Đai vàng',
      createdAt: DateTime(2099, 3, 1, 8, i),
    ));
  }
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, Size size) async {
  tester.view.physicalSize = size;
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
  for (final size in const [Size(390, 2400), Size(1440, 2400)]) {
    testWidgets('a club exam offers the request built from its list (${size.width.toInt()} px)', (tester) async {
      final state = await _pump(tester, _repo(), size);
      state.openExam('e2');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-request')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const ValueKey('exam-request')), findsOneWidget);
      expect(find.textContaining('Danh sách hiện có 3 võ sinh'), findsOneWidget);
      expect(find.byKey(const ValueKey('exam-request-missing')), findsNothing);
      expect(find.text('Xem & gửi tờ trình'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final request = examRequest(state, state.beltExams.firstWhere((e) => e.id == 'e2'));
      expect(request.headName, 'Nguyễn Văn Mẫu');
      expect(request.number, 'Số: 1/TTr-CLB', reason: 'the club\'s first exam of 2099');
      expect(examRequest(state, state.beltExams.firstWhere((e) => e.id == 'e3')).number, 'Số: 2/TTr-CLB');
      expect(request.countLine, '- Số lượng: 3 võ sinh.');
      expect(request.subject, endsWith('tại phường Xuân Hương - Đà Lạt'));
      expect(request.timeLine, startsWith('- Thời gian: 07 giờ 30, ngày 15 tháng 03 năm 2099'));
      expect([for (final r in request.sortedRows) r.name], ['Võ Sinh Một', 'Võ Sinh Hai', 'Võ Sinh Ba']);
    });
  }

  testWidgets('an exam without time, commune or place says what the request will leave blank', (tester) async {
    final state = await _pump(tester, _repo(), const Size(1440, 2400));
    state.openExam('e3');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-request')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Danh sách hiện có 0 võ sinh'), findsOneWidget);
    expect(find.textContaining('Kỳ thi chưa có giờ thi, xã, phường, địa điểm'), findsOneWidget);
  });

  testWidgets('the exam form keeps the time as HH:MM and the commune', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo, const Size(1440, 2400));
    state.openExam('e3');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sửa kỳ thi').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('exam-time')), matching: find.byType(EditableText)), '7h');
    await tester.tap(find.byKey(const ValueKey('exam-commune')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kLamDongCommunes.first).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    final saved = repo.examList.firstWhere((e) => e.id == 'e3');
    expect(saved.examTime, '07:00');
    expect(saved.commune, kLamDongCommunes.first);
  });

  testWidgets('the clock button next to "Giờ thi" types or scrolls a time in 24 hours', (tester) async {
    final state = await _pump(tester, _repo(), const Size(390, 900));
    state.openExam('e3');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sửa kỳ thi').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Chọn giờ'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn 07:00'), findsOneWidget);
    // typing in the box turns the wheels
    await tester.enterText(find.byKey(const ValueKey('time-wheel-text')), '14g30');
    await tester.pump();
    expect(find.text('Chọn 14:30'), findsOneWidget);
    // scrolling a wheel writes the box
    await tester.drag(find.byKey(const ValueKey('time-wheel-hour')), const Offset(0, -88));
    await tester.pumpAndSettle();
    expect(find.text('Chọn 16:30'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('time-wheel-text'))).controller!.text, '16:30');
    await tester.tap(find.byKey(const ValueKey('time-wheel-done')));
    await tester.pumpAndSettle();
    final field = find.descendant(of: find.byKey(const ValueKey('exam-time')), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(field).controller.text, '16:30');
  });
}
