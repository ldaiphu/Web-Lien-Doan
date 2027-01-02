import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/shell/app_shell.dart';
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

Future<void> _openNav(WidgetTester tester, String label) async {
  await tester.pump();
  await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String name, String year) async {
  await tester.enterText(find.widgetWithText(AppTextField, 'Họ và tên *').last, name);
  await tester.enterText(find.widgetWithText(AppTextField, 'Năm sinh *').last, year);
  final gender = find.widgetWithText(AppDropdown<String>, 'Giới tính *').last;
  await tester.ensureVisible(gender);
  await tester.tap(gender);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Nam').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a unit outside the federation keeps its people in "Hồ sơ thành viên", in the short form', (tester) async {
    final repo = FakeRepository();
    final unit = await repo.registerCoach(
      username: 'vo.duong.mau',
      password: FakeRepository.password,
      fullName: 'Phan Thị Mẫu',
      phone: '0123 456 789',
      tournamentId: 't1',
      unitName: 'Võ đường Mẫu',
    );
    final state = await _pump(tester, repo);
    await state.signIn('vo.duong.mau', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(unit, 'Võ đường Mẫu');
    expect(state.isTournamentOnly, isTrue);
    expect(state.isGuestUnitAccount, isTrue);
    expect(state.canOpen(AppPage.athletes), isTrue);
    expect(state.canOpen(AppPage.exams), isFalse);

    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.byKey(const ValueKey('guest-profiles-note')), findsOneWidget);
    expect(find.text('Có chứng nhận cấp đai'), findsNothing);

    await tester.tap(find.widgetWithText(AppButton, 'Thêm hồ sơ'));
    await tester.pumpAndSettle();
    // no papers of the federation in the short form
    expect(find.textContaining('Giấy chứng nhận cấp đai'), findsNothing);
    expect(find.text('Giấy chứng nhận Liên đoàn'), findsNothing);
    expect(find.textContaining('xóa 7 ngày sau khi giải kết thúc'), findsWidgets);
    await _fill(tester, 'Lê Văn Mẫu', '2012');
    await tester.tap(find.widgetWithText(AppButton, 'Lưu hồ sơ'));
    await tester.pumpAndSettle();

    final saved = repo.athleteList.singleWhere((a) => a.fullName == 'Lê Văn Mẫu');
    final unitId = state.activeClubId;
    expect(saved.clubId, unitId);
    expect(saved.certificatePaths, isEmpty);
    expect(state.visibleAthletes.map((a) => a.fullName), contains('Lê Văn Mẫu'));
    expect(state.canEditAthletesOf(unitId), isTrue);
    // a federation club stays out of reach
    expect(state.canEditAthletesOf('c1'), isFalse);

    // the officials' picker also offers "Khác" (Trưởng đoàn, Săn sóc viên)
    await tester.tap(find.widgetWithText(AppButton, 'Thêm hồ sơ'));
    await tester.pumpAndSettle();
    await _fill(tester, 'Trần Thị Đoàn', '1985');
    await tester.tap(find.widgetWithText(AppDropdown<MemberPosition>, 'Võ sinh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khác').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(AppTextField, 'Ghi rõ chức vụ *'), 'Trưởng đoàn');
    await tester.tap(find.widgetWithText(AppButton, 'Lưu hồ sơ'));
    await tester.pumpAndSettle();
    final lead = repo.athleteList.singleWhere((a) => a.fullName == 'Trần Thị Đoàn');
    expect((lead.position, lead.positionOther), (MemberPosition.other, 'Trưởng đoàn'));
  });

  testWidgets('the thư ký giải enters the profiles of a unit it created for its tournament', (tester) async {
    final repo = FakeRepository();
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    final state = await _pump(tester, repo);
    await state.signIn('tk.giai', FakeRepository.password);
    await tester.pumpAndSettle();
    final unitId = await repo.createTournamentUnit('t1', 'Võ đường Ngoài');
    await state.refresh();
    expect(state.canEditAthletesOf(unitId), isTrue);
    expect(state.canEditAthletesOf('c1'), isFalse);

    await _openNav(tester, 'Giải đấu');
    expect(find.byKey(const ValueKey('guest-profiles-open')), findsNothing);
    state.selectAdminClub(unitId);
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('guest-profiles-open'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guest-profiles-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('guest-profile-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Giấy chứng nhận cấp đai'), findsNothing);
    await _fill(tester, 'Hồ Văn Ngoài', '2011');
    await tester.tap(find.widgetWithText(AppButton, 'Lưu hồ sơ'));
    await tester.pumpAndSettle();
    expect(repo.athleteList.singleWhere((a) => a.fullName == 'Hồ Văn Ngoài').clubId, unitId);
    expect(find.text('Hồ Văn Ngoài'), findsOneWidget);
  });
}
