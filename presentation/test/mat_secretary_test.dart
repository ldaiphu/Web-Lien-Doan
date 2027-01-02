import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/mat_accounts_dialog.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

const _kata = 'Kata cá nhân nam';
const _kumite = 'Kumite cá nhân nữ';

/// t1 drawn on the site, four entrants in each category, kata on mat 1 and kumite on mat 2.
Future<(FakeRepository, AppState)> _tournament() async {
  final repo = FakeRepository();
  final i = repo.tournamentList.indexWhere((t) => t.id == 't1');
  repo.tournamentList[i] = repo.tournamentList[i].copyWith(drawsInSet: false);
  for (var n = 1; n <= 4; n++) {
    repo.registrationList
      ..add(Registration(id: 'k$n', tournamentId: 't1', clubId: 'c1', fullName: 'Nam $n', birthYear: 2010, gender: 'Nam', category: _kata))
      ..add(Registration(id: 'u$n', tournamentId: 't1', clubId: 'c2', fullName: 'Nữ $n', birthYear: 2010, gender: 'Nữ', category: _kumite));
  }
  repo.schedules['t1'] = const TournamentSchedule(tournamentId: 't1', slots: [
    ScheduleSlot(category: _kata, mat: 1, order: 0),
    ScheduleSlot(category: _kumite, mat: 2, order: 0),
  ]);
  final master = AppState(repo);
  await master.init();
  await master.signIn(FakeRepository.masterEmail, FakeRepository.password);
  final t = master.tournamentById('t1')!;
  await master.drawBracket(t, _kata, BracketMode.bronzePair);
  await master.drawBracket(t, _kumite, BracketMode.bronzePair);
  return (repo, master);
}

/// Plays every bout of [b] with AKA winning, through [state].
Future<List<int>> _playAll(AppState state, String category) async {
  var kept = <int>[];
  while (true) {
    final b = state.bracketOf('t1', category)!;
    final bout = b.play.readyBouts.firstOrNull;
    if (bout == null) return kept;
    kept = await state.setBracketBout(b, bout.key, BoutResult(winner: bout.a, loser: bout.b));
  }
}

void main() {
  test('a mat account reads and scores only the categories its mat holds, until the results go into profiles', () async {
    final (repo, master) = await _tournament();
    final login = await master.createMatAccount('t1', 1, 'matpass01');
    expect(login, 'san1-t1');
    expect(() => master.createMatAccount('t1', 1, 'matpass02'), throwsA(isA<AppException>()), reason: 'one account per mat');

    final mat = AppState(repo);
    await mat.init();
    await mat.signIn(login, 'matpass01');
    expect(mat.isMat, isTrue);
    expect(mat.hasDataAccess, isFalse, reason: 'no profiles, fees or entries');
    expect(mat.matCategories, [_kata]);
    expect(mat.brackets['t1']!.map((b) => b.category), [_kata], reason: 'the other mat stays out');
    expect(mat.canScoreBrackets('t1'), isTrue);
    expect(mat.canManageTournament('t1'), isFalse);

    // (one fake server session: each account signs in again before it acts)
    Future<void> asMaster() => master.signIn(FakeRepository.masterEmail, FakeRepository.password);
    Future<void> asMat() => mat.signIn(login, 'matpass01');

    // a hand-entered gold stays when the mat's final is decided; the master may replace it
    await asMaster();
    // (a name off the bracket, so it never matches the drawn winner)
    await master.saveResult(const TournamentResult(tournamentId: 't1', category: _kata, place: 1, clubId: 'c1', fullName: 'Nhập tay'));
    await asMat();
    final kept = await _playAll(mat, _kata);
    final gold = repo.resultList.firstWhere((r) => r.category == _kata && r.place == 1);
    final podium = mat.bracketOf('t1', _kata)!.play.podium;
    expect(kept, [1]);
    expect(gold.fullName, 'Nhập tay', reason: 'entered by hand');
    expect(repo.resultList.where((r) => r.category == _kata).length, 4, reason: 'silver and both bronzes from the bracket');
    await asMaster();
    await master.loadBrackets('t1');
    await master.forceBracketPodium(master.bracketOf('t1', _kata)!);
    final winner = master.bracketOf('t1', _kata)!.entrants[podium[1]!];
    expect(repo.resultList.firstWhere((r) => r.category == _kata && r.place == 1).fullName, winner.name);

    // the other mat's bracket is not its to score
    await asMat();
    final kumite = master.bracketOf('t1', _kumite)!;
    final bout = kumite.play.readyBouts.first;
    expect(() => repo.setBracketBout(kumite.id, bout.key, BoutResult(winner: bout.a, loser: bout.b)), throwsA(isA<AppException>()));

    // once the results are in profiles, only the managers change a bout
    await asMaster();
    await master.publishTournamentResults('t1');
    await asMat();
    final b = mat.bracketOf('t1', _kata)!;
    final last = b.play.bouts.last;
    expect(() => mat.setBracketBout(b, last.key, null), throwsA(isA<AppException>()));
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('signed in as a mat account the site shows its mat only ($width px)', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (repo, master) = await _tournament();
      final login = await master.createMatAccount('t1', 2, 'matpass01');
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(login, 'matpass01');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mat-desk')), findsOneWidget);
      expect(find.text('Thảm 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('mat-desk:$_kumite')), findsOneWidget);
      expect(find.byKey(const ValueKey('mat-desk:$_kata')), findsNothing);
      expect(find.byKey(const ValueKey('mat-desk-next:$_kumite')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mat-desk-board:$_kumite')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bracket-board')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bracket-board-close')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('mat-desk-sign-out')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mat-desk')), findsNothing);
    });
  }

  testWidgets('"Tài khoản thư ký sàn" makes an account per mat and shows its password once', (tester) async {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (repo, master) = await _tournament();
    await tester.pumpWidget(AppScope(
      state: master,
      child: MaterialApp(
        home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => showMatAccountsDialog(context, master.tournamentById('t1')!, mats: 2), child: const Text('open')))),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mat-account-create:1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mat-account-create:2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mat-account-create:2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mat-account-shown')), findsOneWidget);
    expect(find.text('san2-t1'), findsWidgets);
    final password = tester.widget<SelectableText>(find.byKey(const ValueKey('mat-account-password'))).data!;
    expect(password, hasLength(8));
    expect(repo.matPasswords.values.single, password);
    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mat-account-reset:2')), findsOneWidget);
    expect(find.byKey(const ValueKey('mat-account-create:1')), findsOneWidget);
  });
}
