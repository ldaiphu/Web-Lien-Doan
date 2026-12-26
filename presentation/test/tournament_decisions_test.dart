import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the federation\'s own tournament: its thư ký giải numbers the decisions from the book and forms the committee',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    repo.decisionSeries[DateTime.now().year] = 20;
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn('tk.giai', FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:Giải đấu')));
    await tester.pumpAndSettle();

    await _tap(tester, 'tournament-decisions:t1');
    expect(find.byKey(const ValueKey('tournament-decisions-dialog')), findsOneWidget);
    // the decision holding the tournament, then the committee's: the next numbers of the year
    await _tap(tester, 'decision-issue:${DecisionKind.tournamentPlan}');
    await _tap(tester, 'decision-issue:${DecisionKind.tournamentCommittee}');
    String text(String key) => tester.widget<EditableText>(_field(key)).controller.text;
    expect((text('tdec-plan-number'), text('tdec-committee-number')), ('20', '21'));
    // a second click keeps the number
    await _tap(tester, 'decision-issue:${DecisionKind.tournamentPlan}');
    expect(text('tdec-plan-number'), '20');
    expect(repo.decisionList.map((d) => (d.number, d.kind, d.refId)),
        [(20, DecisionKind.tournamentPlan, 't1'), (21, DecisionKind.tournamentCommittee, 't1')]);

    await tester.enterText(_field('tdec-member-name:0'), 'Người Mẫu Một');
    await tester.enterText(_field('tdec-member-position:0'), 'Phó Chủ tịch Liên đoàn');
    await _tap(tester, 'tdec-member-remove:4');
    await _tap(tester, 'tdec-save');
    final kept = repo.tournamentDecisionMap['t1']!;
    expect(kept.committeeNo, '21');
    expect(kept.committee, [const ExamJudge(name: 'Người Mẫu Một', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban')]);
    expect(state.tournamentById('t1')!.decisionNo, '20', reason: 'the plan\'s number is the tournament\'s decision number');
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tournament-decisions-dialog')), findsNothing);

    // the office manages no tournament: no button on the row
    await state.signOut();
    await state.signIn('ketoan', FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:Giải đấu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tournament-decisions:t1')), findsNothing);
  });

  testWidgets('the office keeps the fees of the federation\'s tournaments, not those a club holds', (tester) async {
    final repo = FakeRepository();
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    repo.tournamentRequestList.add(TournamentRequest(
      id: 'treq1',
      clubId: 'c1',
      name: 'Giải của CLB mẫu',
      startDate: DateTime(2099, 5, 1),
      status: TournamentRequestStatus.approved,
      tournamentId: 't1',
    ));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubTournament('t1'), isTrue);
    expect(state.canConfirmFeesOf('t1'), isFalse);
    expect(state.canConfirmFeesOf('t-federation'), isTrue);
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canConfirmFeesOf('t1'), isTrue, reason: 'masters keep every tournament\'s fees');
  });
}
