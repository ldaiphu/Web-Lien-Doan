import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart';
import 'package:presentation/screen/tournaments/draw_screen.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

void main() {
  test('the draw screen has its own address', () {
    expect(homeFor(Uri.parse('https://x.dev/boc-tham/man-hinh')), isA<DrawScreen>());
  });

  testWidgets('the draw screen shuffles the names, then puts them one by one on their lines', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const show = DrawShow(id: 'x', event: 'Giải mẫu', category: 'Kata cá nhân nam', mat: 2, lines: ['Mẫu Một (A)', null, 'Mẫu Hai (B)', 'Mẫu Ba (C)']);
    await tester.pumpWidget(const MaterialApp(home: DrawScreen(stepMs: 100, initial: show)));
    await tester.pump();
    expect(find.text('BỐC THĂM · Kata cá nhân nam'), findsOneWidget);
    expect(find.text('THẢM 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('draw-screen-done')), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('draw-screen-done')), findsOneWidget);
    // a bye: the entrant goes straight into the second round, as on SET's sheets
    expect(find.descendant(of: find.byKey(const ValueKey('sheet-slot:1:0')), matching: find.text('Mẫu Một (A)')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('sheet-slot:0:2')), matching: find.text('Mẫu Hai (B)')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('sheet-slot:0:3')), matching: find.text('Mẫu Ba (C)')), findsOneWidget);
  });

  testWidgets('a list plays each draw in turn, then shows the brackets in turn with the QR code', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const a = DrawShow(id: 'a', event: 'Giải mẫu', category: 'Kata nam', tournamentId: 't1', lines: ['Mẫu Một (A)', 'Mẫu Hai (B)']);
    const b = DrawShow(id: 'b', event: 'Giải mẫu', category: 'Kata nữ', tournamentId: 't1', lines: ['Mẫu Ba (C)', null, 'Mẫu Bốn (D)', 'Mẫu Năm (E)']);
    await tester.pumpWidget(const MaterialApp(home: DrawScreen(stepMs: 100, holdSeconds: 1, initialList: [a, b])));
    await tester.pump();
    expect(find.text('BỐC THĂM · Kata nam'), findsOneWidget);
    expect(find.textContaining('Nội dung 1/2'), findsOneWidget);
    expect(find.byKey(const ValueKey('sheet-qr')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('BỐC THĂM · Kata nữ'), findsOneWidget);
    expect(find.textContaining('Nội dung 2/2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));
    // every draw played: the brackets go on, complete
    expect(find.text('SƠ ĐỒ · Kata nam'), findsOneWidget);
    expect(find.text('Mẫu Hai (B)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draw-next')));
    await tester.pumpAndSettle();
    expect(find.text('SƠ ĐỒ · Kata nữ'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('"Trận kế tiếp" writes the decided bout to the draw and loads the next one, as the control bracket marks it', (tester) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    repo.registrationList.addAll(const [
      Registration(id: 'k1', tournamentId: 't1', clubId: 'c1', fullName: 'Trần Thị Mai', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
      Registration(id: 'k2', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Thu Hà', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
      Registration(id: 'k3', tournamentId: 't1', clubId: 'c1', fullName: 'Phạm Ngọc Lan', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
      Registration(id: 'k4', tournamentId: 't1', clubId: 'c2', fullName: 'Võ Minh Thư', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
    ]);
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await state.drawBracket(state.tournamentById('t1')!, 'Kumite cá nhân nữ', BracketMode.bronzePair);
    final b = state.bracketOf('t1', 'Kumite cá nhân nữ')!;
    final firstBout = b.play.readyBouts.first;
    final second = b.play.readyBouts[1];
    final now = DateTime(2026, 12, 20, 9);
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(home: ScaffoldMessenger(child: ScoreboardControl(tournamentId: 't1', bracketId: b.id, boutKey: firstBout.key, clock: () => now))),
    ));
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('sb-next-bout'));
    expect(tester.widget<AppButton>(next).onPressed, isNull, reason: 'the bout on is not decided yet');
    await tester.tap(find.byKey(const ValueKey('sb-score:aka:3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-timeup')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ghi kết quả, sang Trận ${second.number}'), findsOneWidget);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(repo.bracketList.single.results[firstBout.key]?.winner, firstBout.a);
    expect(find.widgetWithText(TextField, b.entrants[second.a].name), findsWidgets, reason: 'the next bout is loaded');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a bout picked from the draw fills the scoreboard, and its winner goes into the draw', (tester) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    repo.registrationList.addAll(const [
      Registration(id: 'k1', tournamentId: 't1', clubId: 'c1', fullName: 'Trần Thị Mai', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
      Registration(id: 'k2', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Thu Hà', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
    ]);
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final t = state.tournamentById('t1')!;
    await state.drawBracket(t, 'Kumite cá nhân nữ', BracketMode.bronzePair);
    final b = state.bracketOf('t1', 'Kumite cá nhân nữ')!;
    final bout = b.play.readyBouts.single;
    var now = DateTime(2026, 12, 20, 9);
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(home: ScaffoldMessenger(child: ScoreboardControl(tournamentId: 't1', bracketId: b.id, boutKey: bout.key, clock: () => now))),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-bracket-panel')), findsOneWidget);
    final akaName = b.entrants[bout.a].name;
    expect(find.widgetWithText(TextField, akaName), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('sb-score:aka:3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-timeup')));
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('sb-bracket-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final saved = repo.bracketList.single.results[bout.key]!;
    expect(saved.winner, bout.a);
    expect(saved.score, '3–0');
    now = now.add(const Duration(seconds: 1));
  });
}
