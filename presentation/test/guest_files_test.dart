import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// The fake's t1 runs 12-13/03/2099: its guest units retire from 21/03/2099.
void main() {
  Future<AppState> open(WidgetTester tester, FakeRepository repo, DateTime now, double width) async {
    tester.view.physicalSize = Size(width, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(repo, clock: () => now);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    state.pickAdminTab('Giải đấu');
    await tester.pumpAndSettle();
    return state;
  }

  FakeRepository seeded() {
    final repo = FakeRepository();
    repo.clubList.add(const Club(id: 'g1', name: 'Võ đường Mẫu', guest: true, guestTournamentId: 't1'));
    repo.guestFiles['t1'] = const [
      GuestFile('g1/a.jpg', 1048576),
      GuestFile('g1/b.jpg', 1572864),
      GuestFile('g1/winner.jpg', 1048576, kept: true),
    ].toList();
    return repo;
  }

  testWidgets('a guest unit stays in the lists for 7 days, and its pictures are left alone', (tester) async {
    final state = await open(tester, seeded(), DateTime(2099, 3, 20), 1440);
    expect(state.pickableClubs().map((c) => c.id), contains('g1'));
    expect(find.byKey(const ValueKey('tournament-guest-files:t1')), findsNothing);
  });

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('then it leaves the lists but not its tournament, and a master clears its pictures ($width)', (tester) async {
      final repo = seeded();
      final state = await open(tester, repo, DateTime(2099, 3, 21), width);
      expect(state.pickableClubs().map((c) => c.id), isNot(contains('g1')));
      expect(state.pickableClubs(tournamentId: 't1').map((c) => c.id), contains('g1'));
      expect(state.pickableClubs(keep: 'g1').map((c) => c.id), contains('g1'));
      expect(state.clubName('g1'), 'Võ đường Mẫu', reason: 'totals still name the unit');

      final button = find.byKey(const ValueKey('tournament-guest-files:t1'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Có thể xóa 2 ảnh (2,5 MB).'), findsOneWidget);
      expect(find.byKey(const ValueKey('guest-files-kept')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guest-files-delete')));
      await tester.pumpAndSettle();
      expect(repo.guestFiles['t1'], hasLength(3), reason: 'asks first');
      await tester.tap(find.text('Xóa ảnh').last);
      await tester.pumpAndSettle();
      expect(repo.guestFiles['t1']!.map((f) => f.path), ['g1/winner.jpg']);
      expect(find.text('Không còn ảnh nào cần dọn.'), findsOneWidget);
    });
  }

  test('only masters may clear pictures', () async {
    final state = AppState(seeded(), clock: () => DateTime(2099, 3, 21));
    await state.init();
    expect(state.tournaments.any(state.canClearGuestFiles), isFalse);
  });
}
