import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/tournament_admin.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// The fake's t1 runs 12-13/03/2099: its results are kept from all but masters from 21/03/2099.
FakeRepository _repo() {
  final repo = FakeRepository();
  repo.resultList.add(const TournamentResult(
    id: 'r1',
    tournamentId: 't1',
    category: 'Kata cá nhân nam',
    place: 1,
    fullName: 'Nguyễn Văn Vàng',
    clubName: 'CLB Mẫu',
  ));
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, DateTime now, {String? login}) async {
  tester.view.physicalSize = const Size(1440, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo, clock: () => now);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  if (login != null) await state.signIn(login, FakeRepository.password);
  state.go(AppPage.tournaments);
  await tester.pumpAndSettle();
  return state;
}

void main() {
  test('results are archived from the 8th day after the tournament ended', () {
    final t = Tournament(name: 'x', startDate: DateTime(2026, 12, 20), days: 1, categories: const []);
    expect(t.resultsArchivedFrom, DateTime(2026, 12, 28));
    expect(t.resultsArchivedAt(DateTime(2026, 12, 27, 23, 59)), isFalse);
    expect(t.resultsArchivedAt(DateTime(2026, 12, 28)), isTrue);
    final two = Tournament(name: 'x', startDate: DateTime(2026, 12, 30), days: 2, categories: const []);
    expect(two.resultsArchivedFrom, DateTime(2027, 1, 8), reason: 'counted from the last day, across the new year');
  });

  testWidgets('within 7 days visitors still see the results', (tester) async {
    final state = await _pump(tester, _repo(), DateTime(2099, 3, 20));
    expect(state.resultsOf('t1'), hasLength(1));
    expect(find.byKey(const ValueKey('medal-tally')), findsOneWidget);
  });

  testWidgets('afterwards visitors see neither the standings nor the button, masters see them with a note', (tester) async {
    final repo = _repo();
    final visitor = await _pump(tester, repo, DateTime(2099, 3, 21));
    expect(visitor.resultsOf('t1'), isEmpty);
    expect(find.byKey(const ValueKey('medal-tally')), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Kết quả'), findsNothing);

    final master = await _pump(tester, repo, DateTime(2099, 3, 21), login: FakeRepository.masterEmail);
    expect(master.resultsOf('t1'), hasLength(1));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('results-archived')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('21/03/2099'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tournament staff are told to ask a master instead of editing results again', (tester) async {
    final repo = _repo();
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, 't1');
    final state = await _pump(tester, repo, DateTime(2099, 3, 25), login: 'tk.giai');
    expect(state.resultsArchived(state.tournamentById('t1')!), isTrue);
    showDialog(context: tester.element(find.byType(Scaffold).first), builder: (_) => const ResultsEditorDialog(tournamentId: 't1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('results-archived-admin')), findsOneWidget);
    expect(find.text('Nhập kết quả từ SET'), findsNothing);
  });
}
