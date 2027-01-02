import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart';
import 'package:presentation/screen/scoreboard/scoreboard_display.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

String _text(WidgetTester tester, String key) => switch (tester.widget(find.byKey(ValueKey(key)))) {
      SteadyTime t => t.text,
      Text t => t.data!,
      final w => throw StateError('no text in $w'),
    };

void main() {
  test('the scoreboard has its own addresses: the control window and the big screens', () {
    final control = homeFor(Uri.parse('https://x.dev/bang-diem?giai=t1'));
    expect(control, isA<ScoreboardControl>());
    expect((control as ScoreboardControl).tournamentId, 't1');
    expect((homeFor(Uri.parse('https://x.dev/bang-diem/man-hinh')) as ScoreboardDisplay).swap, isFalse);
    expect((homeFor(Uri.parse('https://x.dev/bang-diem/man-hinh?doi-ben=1')) as ScoreboardDisplay).swap, isTrue);
  });

  testWidgets('the control window picks the entries, scores a kumite bout, runs the clock and decides', (tester) async {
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
    var now = DateTime(2026, 12, 20, 9);
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(home: ScoreboardControl(tournamentId: 't1', clock: () => now)),
    ));
    await tester.pumpAndSettle();

    // the category's entries fill the corners
    await tester.tap(find.byKey(const ValueKey('sb-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kumite cá nhân nữ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-pick:aka')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Trần Thị Mai').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-pick:ao')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Lê Thu Hà').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Trần Thị Mai'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Karate Center'), findsOneWidget);

    // the first score brings SENSHU; warnings light up
    await tester.tap(find.byKey(const ValueKey('sb-score:aka:2')));
    await tester.tap(find.byKey(const ValueKey('sb-score:ao:3')));
    await tester.tap(find.byKey(const ValueKey('sb-pen:ao:1')));
    await tester.pump();
    expect((_text(tester, 'sb-points:aka'), _text(tester, 'sb-points:ao')), ('2', '3'));
    expect(find.byKey(const ValueKey('sb-senshu-badge:aka')), findsOneWidget);

    // the space bar starts the clock; it stops by itself at 0:00
    expect(_text(tester, 'sb-time'), '2:00');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    now = now.add(const Duration(seconds: 61));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_text(tester, 'sb-time'), '0:59');
    now = now.add(const Duration(seconds: 70));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_text(tester, 'sb-time'), '0:00');
    expect(find.text('Hết giờ'), findsOneWidget);

    // time up: AO has more points; an undo takes the decision back
    await tester.tap(find.byKey(const ValueKey('sb-timeup')));
    await tester.pump();
    expect(find.textContaining('AO · Lê Thu Hà thắng: Thắng điểm'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sb-undo')));
    await tester.pump();
    expect(find.byKey(const ValueKey('sb-outcome')), findsNothing);

    // the next bout keeps the category and clears the rest
    await tester.tap(find.byKey(const ValueKey('sb-new')));
    await tester.pump();
    expect((_text(tester, 'sb-points:aka'), _text(tester, 'sb-points:ao'), _text(tester, 'sb-time')), ('0', '0', '2:00'));
    expect(find.widgetWithText(TextField, 'Trần Thị Mai'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('"Bảng này" puts AO on the left of the control window at $width px, and back', (tester) async {
      tester.view.physicalSize = Size(width, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(FakeRepository());
      await state.init();
      await tester.pumpWidget(AppScope(state: state, child: const MaterialApp(home: ScoreboardControl())));
      await tester.pumpAndSettle();
      double x(String side) => tester.getCenter(find.byKey(ValueKey('sb-score:$side:1'))).dx;
      expect(x('aka'), lessThan(x('ao')));
      final flip = find.byKey(const ValueKey('sb-flip'));
      expect(find.text('Bảng này: AKA bên trái'), findsOneWidget);
      await tester.tap(flip);
      await tester.pumpAndSettle();
      expect(x('ao'), lessThan(x('aka')));
      expect(find.text('Bảng này: AO bên trái'), findsOneWidget);
      await tester.tap(flip);
      await tester.pumpAndSettle();
      expect(x('aka'), lessThan(x('ao')));
      // screen 2 opens with AO on the left; the control turns it back, kept in the browser for the next bouts
      expect(find.text('Màn hình 2: AO bên trái'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sb-screen2-side')));
      await tester.tap(flip);
      await tester.pumpAndSettle();
      expect(find.text('Màn hình 2: AKA bên trái'), findsOneWidget);
      expect(x('ao'), lessThan(x('aka')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the time is typed straight into the clock while it is stopped, with hundredths', (tester) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await state.init();
    await tester.pumpWidget(AppScope(state: state, child: const MaterialApp(home: ScoreboardControl())));
    await tester.pumpAndSettle();
    expect((_text(tester, 'sb-time'), _text(tester, 'sb-time-ms')), ('2:00', '.00'));
    await tester.tap(find.byKey(const ValueKey('sb-time-tap')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('sb-time-edit')), '1:75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Gõ dạng 1:23 hoặc 1:23.45'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('sb-time-edit')), '0:14,5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-time-edit')), findsNothing);
    expect((_text(tester, 'sb-time'), _text(tester, 'sb-time-ms')), ('0:14', '.50'));
    // running: the clock is not a field
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.byKey(const ValueKey('sb-time-tap')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a kata bout goes on the big screens only once both kata are named', (tester) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await state.init();
    await tester.pumpWidget(AppScope(state: state, child: const MaterialApp(home: ScoreboardControl())));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-waiting')), findsNothing, reason: 'kumite needs no kata');
    await tester.tap(find.text('Kata (cờ)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-waiting')), findsOneWidget);
    // the preview shows the kata board, not the last kumite one
    expect(find.text('WARNING'), findsNothing);
    Finder field(String side) => find.descendant(of: find.byKey(ValueKey('sb-kata:$side')), matching: find.byType(TextField));
    await tester.enterText(field('aka'), kWkfKataLabels.first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-waiting')), findsOneWidget, reason: 'AO has no kata yet');
    expect(find.text('Kata: ${kWkfKataLabels.first}'), findsNothing, reason: 'no kata name on screen before both are named');
    await tester.enterText(field('ao'), 'Bài tự chọn');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-waiting')), findsOneWidget, reason: 'still typing a name not on the list');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-waiting')), findsNothing);
    expect(find.text('Kata: ${kWkfKataLabels.first}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('kata by flags: the majority wins once announced', (tester) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await state.init();
    await tester.pumpWidget(AppScope(state: state, child: const MaterialApp(home: ScoreboardControl())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kata (cờ)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-flags:5')), findsOneWidget);
    expect(find.byKey(const ValueKey('sb-flags:0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sb-flags:2')));
    await tester.pump();
    expect(find.textContaining('AO thắng 3–2 · chưa công bố'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sb-announce')));
    await tester.pump();
    expect(find.textContaining('AO thắng 3–2 · đã công bố'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('the control starts the 35 s kata call and a break, pauses and ends them at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(FakeRepository());
      await state.init();
      await tester.pumpWidget(AppScope(state: state, child: MaterialApp(home: ScoreboardControl(clock: () => DateTime(2026, 12, 20)))));
      await tester.pumpAndSettle();
      // the kata call is for kata only
      expect(find.byKey(const ValueKey('sb-kata-call')), findsNothing);
      await tester.tap(find.text('Kata (cờ)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('sb-kata-call')));
      await tester.tap(find.byKey(const ValueKey('sb-kata-call')));
      await tester.pump();
      expect(_text(tester, 'sb-countdown-left'), '35 giây');
      await tester.tap(find.byKey(const ValueKey('sb-countdown-pause')));
      await tester.pump();
      expect(find.text('Chạy tiếp'), findsOneWidget);
      // the team medal bout: kata and Bunkai, 5 minutes in all
      await tester.tap(find.byKey(const ValueKey('sb-kata-team')));
      await tester.pump();
      expect(_text(tester, 'sb-countdown-left'), '5:00');
      expect(find.text('Kata và Bunkai đồng đội (5 phút)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sb-countdown-off')));
      await tester.pump();
      expect(find.byKey(const ValueKey('sb-countdown-left')), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('sb-break')));
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('sb-break-minutes')), matching: find.byType(TextField)), '3');
      await tester.tap(find.byKey(const ValueKey('sb-break')));
      await tester.pump();
      expect(_text(tester, 'sb-countdown-left'), '3:00');
      // the preview shows the break as the hall sees it
      expect(find.byKey(const ValueKey('scoreboard-break')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a team match records each bout and decides the winner by bouts, then points', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await state.init();
    await tester.pumpWidget(AppScope(state: state, child: MaterialApp(home: ScoreboardControl(clock: () => DateTime(2026, 12, 20)))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-team-bouts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 trận (đội nữ, WKF)').last);
    await tester.pumpAndSettle();
    expect(_text(tester, 'sb-team-status'), 'Đang đánh trận 1/3.');

    Future<void> bout(String member, List<String> scores) async {
      await tester.enterText(find.byKey(const ValueKey('sb-member:aka')), member);
      for (final s in scores) {
        await tester.tap(find.byKey(ValueKey(s)));
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('sb-timeup')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sb-team-record')));
      await tester.pumpAndSettle();
    }

    await bout('Mai', ['sb-score:aka:3']);
    await bout('Lan', ['sb-score:ao:2']);
    expect(_text(tester, 'sb-team-total:aka'), 'AKA: thắng 1 · 3 điểm');
    expect(find.widgetWithText(TextField, 'Lan'), findsNothing); // the next bout starts without a member
    // a team bout without scores is a draw (HIKIWAKE); bouts 1–1, so the points decide
    await bout('Hà', []);
    expect(_text(tester, 'sb-team-status'), 'AKA thắng chung cuộc: Bằng 1–1 trận, hơn điểm 3–2.');
    expect(find.byKey(const ValueKey('sb-score:aka:1')), findsNothing, reason: 'the match is over: no more scoring');

    // the last bout taken back: the match is open again
    await tester.tap(find.byKey(const ValueKey('sb-team-drop')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'sb-team-status'), 'Đang đánh trận 3/3.');
    await tester.tap(find.byKey(const ValueKey('sb-new')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'sb-team-status'), 'Đang đánh trận 1/3.');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('kata: the WKF list to pick from, and a warning when a kata breaks the repeat rule', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await state.init();
    await tester.pumpWidget(AppScope(state: state, child: MaterialApp(home: ScoreboardControl(clock: () => DateTime(2026, 12, 20)))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kata (cờ)'));
    await tester.pumpAndSettle();
    Future<void> perform(String round, String kata) async {
      await tester.enterText(find.byKey(const ValueKey('sb-round')), round);
      await tester.enterText(find.byKey(const ValueKey('sb-name:aka')), 'Đỗ Minh Trí');
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('sb-kata:aka')), matching: find.byType(TextField)));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('sb-kata:aka')), matching: find.byType(TextField)), kata);
      await tester.pumpAndSettle();
    }

    await perform('Vòng loại', 'uns');
    // the list filters as one types; a pick puts the WKF number with the name (DropdownMenu also
    // lays out every entry unseen, to measure its width: only the menu's own can be tapped)
    expect(find.text('099 Unsu'), findsWidgets);
    await tester.tap(find.text('099 Unsu').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-flags:3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sb-announce')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-new')));
    await tester.pumpAndSettle();

    // the same athlete, the same kata in the next round: WKF wants a new kata for 5 rounds
    await perform('Tứ kết', '099 Unsu');
    expect(find.byKey(const ValueKey('sb-kata-done:aka:0')), findsOneWidget);
    expect(find.textContaining('mỗi vòng phải diễn một bài khác'), findsOneWidget);

    // this tournament allows repeats: no warning
    await tester.tap(find.byKey(const ValueKey('sb-kata-rule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sb-kata-repeat:free')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sb-kata-rule-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sb-kata-problem:aka')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a big screen shows SET's kumite layout: the bands, SENSHU, warnings, the mat, the clock and the winner", (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bout = const KumiteBout().score(Side.aka, 1).score(Side.ao, 2).penalize(Side.aka, 2).timeUp();
    final frame = ScoreboardFrame(
      title: 'Giải mẫu',
      category: 'Kumite nữ -50kg',
      round: 'Chung kết',
      aka: const BoardCompetitor(name: 'Trần Thị Mai', unit: 'CLB A'),
      ao: const BoardCompetitor(name: 'Lê Thu Hà', unit: 'CLB B'),
      kumite: bout,
      clock: const BoutClock(durationMs: 90000, remainingMs: 0),
      mat: 2,
    );
    await tester.pumpWidget(MaterialApp(home: ScoreboardDisplay(initialFrame: frame, swap: true)));
    await tester.pump();
    expect(find.text('TRẦN THỊ MAI'), findsOneWidget);
    expect(find.text('Kumite nữ -50kg'), findsOneWidget);
    expect(find.text('Chung kết'), findsOneWidget);
    expect(_text(tester, 'scoreboard-mat'), '2');
    expect(find.text('WARNING'), findsNWidgets(2));
    expect(_text(tester, 'scoreboard-points-ao'), '2');
    expect(find.text('SENSHU'), findsOneWidget);
    expect(find.text('THẮNG'), findsOneWidget);
    expect(find.text('Thắng điểm'), findsOneWidget);
    expect(_text(tester, 'scoreboard-clock'), '0:00');
    // the second screen puts AO on top
    expect(tester.getCenter(find.text('LÊ THU HÀ')).dy, lessThan(tester.getCenter(find.text('TRẦN THỊ MAI')).dy));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the 35 s kata call and a break show on the big screen, and the kata winner has no "Thắng cờ"', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kata = ScoreboardFrame(
      kata: true,
      aka: const BoardCompetitor(name: 'An', kata: 'Unsu'),
      ao: const BoardCompetitor(name: 'Bình', kata: 'Empi'),
      kataBout: const KataBout().setFlags(4).announce(),
      countdown: const BoardCountdown(pause: false, clock: BoutClock(durationMs: 35000, remainingMs: 20000)),
    );
    await tester.pumpWidget(MaterialApp(home: ScoreboardDisplay(initialFrame: kata)));
    await tester.pump();
    expect(find.byKey(const ValueKey('scoreboard-kata-call')), findsOneWidget);
    expect(_text(tester, 'scoreboard-countdown'), '0:20');
    expect(find.text('THẮNG'), findsOneWidget);
    expect(find.text('Thắng cờ'), findsNothing);
    final pause = kata.copyWith(kata: false, countdown: const BoardCountdown(pause: true, clock: BoutClock(durationMs: 300000)));
    await tester.pumpWidget(MaterialApp(home: ScoreboardDisplay(key: UniqueKey(), initialFrame: pause)));
    await tester.pump();
    expect(find.byKey(const ValueKey('scoreboard-break')), findsOneWidget);
    expect(_text(tester, 'scoreboard-countdown'), '5:00');
    // the frame carries both through the channel
    final back = ScoreboardFrame.fromJson(jsonDecode(jsonEncode(pause.copyWith(mat: 3).toJson(DateTime(2027)))) as Map<String, dynamic>);
    expect(back.countdown?.pause, isTrue);
    expect(back.countdown?.clock.durationMs, 300000);
    expect(back.mat, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a big screen makes its text smaller or larger, within 80–130 %', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ScoreboardDisplay(initialFrame: const ScoreboardFrame(aka: BoardCompetitor(name: 'An')))));
    await tester.pump();
    expect(_text(tester, 'scoreboard-text-size'), '100%');
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const ValueKey('scoreboard-text-larger')));
      await tester.pump();
    }
    expect(_text(tester, 'scoreboard-text-size'), '130%', reason: 'no larger than 130 %');
    final view = find.byKey(const ValueKey('scoreboard-view'));
    expect(MediaQuery.of(tester.element(view)).textScaler, const TextScaler.linear(1.3));
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.byKey(const ValueKey('scoreboard-text-smaller')));
      await tester.pump();
    }
    expect(_text(tester, 'scoreboard-text-size'), '80%', reason: 'no smaller than 80 %');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('"Bảng điểm thi đấu" on "Giải đấu" is for those who run the tournament', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scoreboard-launcher')), findsNothing);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scoreboard-launcher')), findsOneWidget);
  });
}
