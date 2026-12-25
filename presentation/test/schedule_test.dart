import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('the tournament staff make the schedule by mat, and everyone sees it once published', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    // made-up entries: four men in kata, three women in kumite
    repo.registrationList.addAll([
      for (var i = 0; i < 4; i++)
        Registration(id: 'k$i', tournamentId: 't1', clubId: i.isEven ? 'c1' : 'c2', fullName: 'Nam Mẫu $i', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'),
      for (var i = 0; i < 3; i++)
        Registration(id: 'f$i', tournamentId: 't1', clubId: i.isEven ? 'c1' : 'c2', fullName: 'Nữ Mẫu $i', birthYear: 2010, gender: 'Nữ', category: 'Kumite cá nhân nữ'),
    ]);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    state.pickAdminTab('Giải đấu');
    await tester.pumpAndSettle();

    final open = find.byKey(const ValueKey('tournament-schedule:t1'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('schedule-dialog')), findsOneWidget);
    // a new schedule starts spread over two mats, kata first
    expect(find.byKey(const ValueKey('schedule-mat-panel:1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('schedule-mat-panel:1')), matching: find.byKey(const ValueKey('schedule-item:Kata cá nhân nam'))), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('schedule-mat-panel:2')), matching: find.byKey(const ValueKey('schedule-item:Kumite cá nhân nữ'))), findsOneWidget);
    // 4 entries: 3 bouts plus the repechage and bronze bout on each side, 4.5 minutes each; the
    // tournament runs two days, so the day is named
    expect(find.text('Ngày 1 · 08:00–08:23'), findsOneWidget);
    // the ceremony after the day's last category; nothing ended before the mid-morning one
    expect(find.byKey(const ValueKey('schedule-award:1:end')), findsOneWidget);
    expect(find.text('Ngày 1 · 08:23–08:43 · Trao huy chương cuối ngày'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-award:1:morning')), findsNothing);
    expect(find.byKey(const ValueKey('schedule-overrun')), findsNothing);

    // one mat only: both on mat 1, kumite after kata
    await tester.tap(find.byKey(const ValueKey('schedule-mats')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 thảm').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('schedule-mat-panel:2')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('schedule-publish')));
    await tester.pumpAndSettle();
    expect(repo.schedules['t1']!.published, isTrue);
    expect(repo.schedules['t1']!.slots.every((x) => x.start != null), isTrue, reason: 'saved with its times');
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    // a visitor sees the saved schedule on "Giải đấu"
    await state.signOut();
    await state.refresh();
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    final section = find.byKey(const ValueKey('schedule-section'));
    await tester.ensureVisible(section);
    expect(find.byKey(const ValueKey('schedule-row:Kata cá nhân nam')), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-row:Kumite cá nhân nữ')), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-edit')), findsNothing);
    // no entry or bout counts, only the times
    expect(find.descendant(of: find.byKey(const ValueKey('schedule-section')), matching: find.textContaining('trận')), findsNothing);
    expect(find.descendant(of: find.byKey(const ValueKey('schedule-section')), matching: find.textContaining('VĐV')), findsNothing);
    expect(find.byKey(const ValueKey('schedule-unpublished')), findsNothing);
    expect(find.descendant(of: section, matching: find.byKey(const ValueKey('schedule-award:1:end'))), findsOneWidget);
  });
}
