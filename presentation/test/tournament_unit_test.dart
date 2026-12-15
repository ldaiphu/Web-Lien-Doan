import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('the thư ký giải adds a unit that sent its list by hand, and picks existing ones instead of copies',
      (tester) async {
    final repo = FakeRepository();
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final state = await _pump(tester, repo);
    final add = find.byKey(const ValueKey('tournament-unit-add'));
    final name = find.descendant(of: find.byKey(const ValueKey('tournament-unit-name')), matching: find.byType(TextFormField));
    final save = find.byKey(const ValueKey('tournament-unit-save'));
    bool saveEnabled() => tester.widget<AppButton>(save).onPressed != null;
    Future<void> openPage() async {
      state.go(AppPage.tournaments);
      await tester.pumpAndSettle();
    }

    Future<void> openDialog() async {
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Thêm đơn vị tham gia giải'), findsWidgets);
    }

    // Staff without rights on the tournament get no button.
    await state.signIn('ketoan', FakeRepository.password);
    await openPage();
    expect(add, findsNothing);
    await state.signOut();

    await state.signIn('tk.giai', FakeRepository.password);
    await openPage();
    expect(add, findsOneWidget);
    expect(find.text('Chỉ xem'), findsNothing); // the bar is not read-only next to the button

    // A federation club typed without accents or in another case is offered, not copied.
    await openDialog();
    await tester.enterText(name, 'quang trung  KARATE');
    await tester.pumpAndSettle();
    expect(find.text('Đơn vị này đã có: hãy chọn thay vì thêm mới.'), findsOneWidget);
    expect(find.text('Câu lạc bộ của liên đoàn'), findsOneWidget);
    expect(saveEnabled(), isFalse);
    await tester.tap(find.byKey(const ValueKey('tournament-unit-pick:c1')));
    await tester.pumpAndSettle();
    expect(state.adminClubId, 'c1');
    expect(save, findsNothing);

    // A new unit: a guest unit of this tournament, picked at once for its entries.
    await openDialog();
    await tester.enterText(name, '  CLB Karate   Gửi Tay ');
    await tester.pumpAndSettle();
    expect(find.textContaining('đã có'), findsNothing);
    expect(saveEnabled(), isTrue);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final unit = repo.clubList.last;
    expect(unit.name, 'CLB Karate Gửi Tay');
    expect(unit.guest, isTrue);
    expect(unit.guestTournamentId, 't1');
    expect(state.adminClubId, unit.id);
    expect(find.text('CLB Karate Gửi Tay (ngoài LĐ)'), findsWidgets); // the club bar
    expect(find.text('CLB Karate Gửi Tay'), findsWidgets); // the form's unit field

    // Typed again, it is found among the units of this tournament.
    await openDialog();
    await tester.enterText(name, 'clb karate gui tay');
    await tester.pumpAndSettle();
    expect(find.text('Đơn vị đã có trong giải này'), findsOneWidget);
    expect(saveEnabled(), isFalse);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
    await tester.pumpAndSettle();

    // The server refuses copies the same way, naming what to pick.
    await expectLater(
      repo.createTournamentUnit('t1', 'Karate-Center'),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('câu lạc bộ "Karate Center" của liên đoàn'))),
    );
    await expectLater(
      repo.createTournamentUnit('t1', 'CLB KARATE GỬI TAY'),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Giải đã có đơn vị "CLB Karate Gửi Tay"'))),
    );
    // another tournament may have a unit of the same name
    expect(await repo.createTournamentUnit('t0', 'CLB Karate Gửi Tay'), isNotEmpty);
    await state.signOut();

    // A club account gets no button.
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await openPage();
    expect(add, findsNothing);
  });
}
