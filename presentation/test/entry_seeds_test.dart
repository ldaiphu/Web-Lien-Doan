import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/entry_seeds_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

// Made-up units and people only.
const _k35 = 'Kumite cá nhân nam 11-15 tuổi 35kg';
const _k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _team = 'Kata đồng đội nam';
const _teen = AgeGroup('11-15', minAge: 11, maxAge: 15);

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.tournamentList.add(Tournament(
    id: 'ts',
    name: 'Giải seed mẫu',
    startDate: DateTime(2099, 5, 1),
    days: 1,
    categories: const [_k35, _k40, _team],
    categoryAges: const {_k35: _teen, _k40: _teen},
    categoryGenders: const {_k35: 'Nam', _k40: 'Nam', _team: 'Nam'},
    categoryKinds: const {_team: CategoryKind.team4},
  ));
  Registration r(String id, String club, String name, String category, {int? team}) => Registration(
        id: id,
        tournamentId: 'ts',
        clubId: club,
        fullName: name,
        birthYear: 2086,
        gender: 'Nam',
        category: category,
        teamNo: team,
      );
  repo.registrationList.addAll([
    r('c', 'c1', 'Lê Văn Cường', _k35),
    r('a', 'c1', 'Nguyễn Văn An', _k40),
    r('b', 'c2', 'Trần Văn Bình', _k40),
    for (final (i, n) in ['Một', 'Hai', 'Ba'].indexed) r('t$i', 'c1', 'Đội Viên $n', _team, team: 1),
  ]);
  return repo;
}

Future<void> _pick(WidgetTester tester, String key, String label) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

int? _seedIn(FakeRepository repo, String id) => repo.entrySeedList.where((s) => s.registrationId == id).firstOrNull?.seed;

void main() {
  testWidgets('masters seed entries for SET: one number per category, a team shares its seed', (tester) async {
    tester.view.physicalSize = const Size(1280, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canSetSeeds, isTrue);
    final t = state.tournamentById('ts')!;

    showEntrySeedsDialog(tester.element(find.byType(Scaffold).first), t);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('seeds-dialog')), findsOneWidget);
    // the first category in the tournament's order: Kata before Kumite
    expect(find.text('1 đội, 0 có seed'), findsOneWidget);

    await _pick(tester, 'seeds-category', t.categoryLabel(_k40));
    await _pick(tester, 'seed:a', '1');
    expect(_seedIn(repo, 'a'), 1);
    expect(repo.entrySeedList.single.category, _k40);
    // the same number given to Bình: An loses it
    await _pick(tester, 'seed:b', '1');
    expect((_seedIn(repo, 'a'), _seedIn(repo, 'b')), (null, 1));
    expect(find.text('2 VĐV, 1 có seed'), findsOneWidget);

    // a team: every member carries the team's seed
    await _pick(tester, 'seeds-category', t.categoryLabel(_team));
    await _pick(tester, 'seed:${repo.registrationList.firstWhere((r) => r.id == 't0').teamKey}', '2');
    expect([for (final id in ['t0', 't1', 't2']) _seedIn(repo, id)], [2, 2, 2]);

    // the SET file carries the seeds in column 24
    final x = SetEntryExport.of(t, state.registrations, unitName: (u) => state.unitName(t.id, u), seedOf: state.seedOf);
    expect([for (final row in x.rows) if (row.length > SetEntryExport.seedColumn) '${row[4]} ${row[3]}:${row[23]}'],
        unorderedEquals(['Trần Văn Bình:1', 'Đội Viên Một:2', 'Đội Viên Hai:2', 'Đội Viên Ba:2']));

    // "Bỏ hết seed" for the team category
    await tester.tap(find.byKey(const ValueKey('seeds-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Bỏ hết seed').last);
    await tester.pumpAndSettle();
    expect(repo.entrySeedList.map((s) => s.registrationId), ['b']);

    // an entry moved to another category no longer counts its seed
    final moved = state.registrations.firstWhere((r) => r.id == 'b');
    expect(state.seedOf(moved.withCategory(_k35)), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only masters give or see seeds', (tester) async {
    final repo = _repo();
    repo.entrySeedList.add(const EntrySeed(registrationId: 'a', tournamentId: 'ts', category: _k40, seed: 1));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canSetSeeds, isFalse);
    await expectLater(
      repo.setEntrySeeds([const EntrySeed(registrationId: 'a', tournamentId: 'ts', category: _k40, seed: 1)]),
      throwsA(isA<AppException>()),
    );
    // nobody else reads them, so their SET file has none
    expect(await repo.entrySeeds('ts'), isEmpty);
    await state.loadEntrySeeds('ts');
    final a = repo.registrationList.firstWhere((r) => r.id == 'a');
    expect(state.seedOf(a), isNull);
  });
}
