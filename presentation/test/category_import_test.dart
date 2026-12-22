import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('"Lấy nội dung từ điều lệ" adds the ticked categories with their settings; ones the tournament has stay', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('Giải vô địch các CLB năm 2099'),
      matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow'),
    );
    await tester.ensureVisible(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tournament-step:categories')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-import-open')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-import-text')),
      'IV. NỘI DUNG THI ĐẤU\n'
      '1. Nhóm 1: 11-15 tuổi\n'
      '- Kata cá nhân nam, nữ.\n'
      '- Kumite đồng đội nam.\n'
      '2. Nhóm 2: Trên 15 tuổi\n'
      '- Kumite cá nhân nữ: đến 50kg, trên 50kg.\n'
      'V. LUẬT THI ĐẤU\n',
    );
    await tester.tap(find.byKey(const ValueKey('category-import-read')));
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 5 nội dung: 5 mới.'), findsOneWidget);
    // untick one of them
    await tester.tap(find.byKey(const ValueKey('category-import:Kata cá nhân nữ 11-15 tuổi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-import-add')));
    await tester.pumpAndSettle();
    expect(find.text('Đã thêm 4 nội dung từ điều lệ.'), findsOneWidget);

    // a second read knows what the form has now
    await tester.tap(find.byKey(const ValueKey('category-import-open')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('category-import-text')), 'Nhóm 1: 11-15 tuổi\n- Kata cá nhân nam, nữ.\n');
    await tester.tap(find.byKey(const ValueKey('category-import-read')));
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 2 nội dung: 1 mới, 1 giải đã có.'), findsOneWidget);
    expect(find.text('Giải đã có: Kata cá nhân nam 11-15 tuổi'), findsOneWidget);
    await tester.tap(find.text('Hủy').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Lưu thay đổi'));
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu thay đổi'));
    await tester.pumpAndSettle();
    final saved = repo.tournamentList.singleWhere((t) => t.id == 't1');
    expect(saved.categories, containsAll(['Kata cá nhân nam', 'Kata cá nhân nam 11-15 tuổi', 'Kumite đồng đội nam 11-15 tuổi',
        'Kumite cá nhân nữ trên 15 tuổi 50kg', 'Kumite cá nhân nữ trên 15 tuổi trên 50kg']));
    expect(saved.categories, isNot(contains('Kata cá nhân nữ 11-15 tuổi')));
    expect(saved.categoryAges['Kata cá nhân nam 11-15 tuổi']?.maxAge, 15);
    expect(saved.categoryAges['Kumite cá nhân nữ trên 15 tuổi 50kg']?.minAge, 16);
    expect(saved.categoryKinds['Kumite đồng đội nam 11-15 tuổi'], CategoryKind.team7);
    expect(saved.categoryGenders['Kumite cá nhân nữ trên 15 tuổi trên 50kg'], kGenderFemale);
  });
}
