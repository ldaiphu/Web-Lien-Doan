import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('visitors find members by name but see no birth year; signed-in accounts do', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    final member = repo.athleteList.first;
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    state.go(AppPage.overview);
    await tester.pumpAndSettle();

    Future<void> search() async {
      final field = find.widgetWithText(AppTextField, 'Họ tên / câu lạc bộ');
      await tester.ensureVisible(field);
      await tester.enterText(find.descendant(of: field, matching: find.byType(EditableText)), member.fullName);
      await tester.tap(find.widgetWithText(AppButton, 'Tìm kiếm'));
      await tester.pumpAndSettle();
    }

    await search();
    expect(find.textContaining('Ảnh và năm sinh chỉ hiện khi đã đăng nhập'), findsOneWidget);
    expect(find.text(member.fullName), findsWidgets);
    expect(find.text('Năm sinh ${member.birthYear}'), findsNothing);

    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.overview);
    await tester.pumpAndSettle();
    await search();
    expect(find.textContaining('Ảnh và năm sinh chỉ hiện khi đã đăng nhập'), findsNothing);
    expect(find.text('Năm sinh ${member.birthYear}'), findsWidgets);
  });
}
