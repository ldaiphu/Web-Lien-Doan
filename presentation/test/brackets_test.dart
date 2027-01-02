import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('the tournament staff draw, record a bout and publish; a unit sees the draws, a visitor does not', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    // made-up entries: five men in kata from two clubs
    repo.registrationList.addAll([
      for (var i = 0; i < 5; i++)
        Registration(id: 'k$i', tournamentId: 't1', clubId: i.isEven ? 'c1' : 'c2', fullName: 'Nam Mẫu $i', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
    ]);
    // a tournament without SET draws on the site
    final i1 = repo.tournamentList.indexWhere((t) => t.id == 't1');
    repo.tournamentList[i1] = repo.tournamentList[i1].copyWith(drawsInSet: false);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    state.pickAdminTab('Giải đấu');
    await tester.pumpAndSettle();

    final open = find.byKey(const ValueKey('tournament-brackets:t1'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('brackets-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('brackets-draw-all')));
    await tester.pumpAndSettle();
    final b = repo.bracketList.single;
    expect(b.category, 'Kata cá nhân nam');
    expect(b.entrants, hasLength(5));
    expect(b.mode, BracketMode.bronzePair, reason: 'two bronzes without repechage by default');
    expect(b.size, 8);

    // the first bout that is fought: AKA wins
    await tester.tap(find.byKey(const ValueKey('bracket-bouts:Kata cá nhân nam')));
    await tester.pumpAndSettle();
    final first = b.play.bouts.first;
    await tester.tap(find.byKey(ValueKey('bracket-win:${first.key}:aka')));
    await tester.pumpAndSettle();
    expect(repo.bracketList.single.results[first.key]?.winner, first.a);
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();

    expect(repo.bracketList.single.publishedAt, isNull);
    await tester.tap(find.byKey(const ValueKey('brackets-publish')));
    await tester.pumpAndSettle();
    expect(repo.bracketList.single.publishedAt, isNotNull);
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();

    // a unit with entries sees the draws on "Giải đấu"
    await state.signOut();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await state.refresh();
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(state.hasBrackets('t1'), isTrue);

    // a visitor does not
    await state.signOut();
    await state.refresh();
    await tester.pumpAndSettle();
    expect(state.hasBrackets('t1'), isFalse);
    expect(find.byKey(const ValueKey('brackets-section')), findsNothing);
  });

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('"Sơ đồ điều khiển": a tap on a bout records the winner and clears it (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository();
      repo.registrationList.addAll([
        for (var i = 0; i < 6; i++)
          Registration(id: 'k$i', tournamentId: 't1', clubId: i.isEven ? 'c1' : 'c2', fullName: 'Nam Mẫu $i', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
      ]);
      final i1 = repo.tournamentList.indexWhere((t) => t.id == 't1');
      repo.tournamentList[i1] = repo.tournamentList[i1].copyWith(drawsInSet: false);
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      state.go(AppPage.admin);
      state.pickAdminTab('Giải đấu');
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('tournament-brackets:t1'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('brackets-draw-all')));
      await tester.pumpAndSettle();

      final board = find.byKey(const ValueKey('bracket-board-open:Kata cá nhân nam'));
      await tester.ensureVisible(board);
      await tester.tap(board);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bracket-board')), findsOneWidget);
      final first = repo.bracketList.single.play.bouts.first;
      expect(find.byKey(const ValueKey('bracket-board-next')), findsOneWidget);
      expect(find.textContaining('KẾ TIẾP'), findsOneWidget);

      final card = find.byKey(ValueKey('bracket-board:${first.key}'));
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bracket-board-scoreboard')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bracket-board-win:ao')));
      await tester.pumpAndSettle();
      expect(repo.bracketList.single.results[first.key]?.winner, first.b);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // a mistake is taken back
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bracket-board-clear')));
      await tester.pumpAndSettle();
      expect(repo.bracketList.single.results[first.key], isNull);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('bracket-board-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bracket-board')), findsNothing);
    });
  }

  testWidgets('a tournament drawn in SET offers the SET import, not the draw on the site', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    repo.registrationList.addAll([
      for (var i = 0; i < 3; i++)
        Registration(id: 'k$i', tournamentId: 't1', clubId: 'c1', fullName: 'Nam Mẫu $i', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
    ]);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    state.pickAdminTab('Giải đấu');
    await tester.pumpAndSettle();
    expect(repo.tournamentList.firstWhere((t) => t.id == 't1').drawsInSet, isTrue, reason: 'SET by default');
    final open = find.byKey(const ValueKey('tournament-brackets:t1'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('brackets-set-import')), findsOneWidget);
    expect(find.byKey(const ValueKey('brackets-draw-all')), findsNothing);
    expect(find.byKey(const ValueKey('bracket-draw:Kata cá nhân nam')), findsNothing);
  });
}
