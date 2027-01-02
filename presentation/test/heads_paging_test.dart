import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  for (final size in const [Size(390, 3000), Size(1440, 2400)]) {
    testWidgets('the Trưởng CLB list shows ten at a time (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository();
      for (var i = 10; i < 33; i++) {
        repo.users[loginToEmail('truong.$i')] = (null, null, 'Trưởng Mẫu $i');
        repo.positions[loginToEmail('truong.$i')] = MemberPosition.clubHead;
      }
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      state.go(AppPage.admin);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('admin-tab:CLB & tài khoản')));
      await tester.pumpAndSettle();

      Finder tile(int i) => find.byKey(ValueKey('head-tile:u-${loginToEmail('truong.$i')}'));
      expect(find.text('Trưởng CLB & câu lạc bộ (23)'), findsOneWidget);
      expect(tile(10), findsOneWidget);
      expect(tile(19), findsOneWidget);
      expect(tile(20), findsNothing);
      expect(find.text('1–10 trong 23 Trưởng CLB'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('heads-page:3')));
      await tester.tap(find.byKey(const ValueKey('heads-page:3')));
      await tester.pumpAndSettle();
      expect(tile(19), findsNothing);
      expect(tile(32), findsOneWidget);
      expect(find.text('21–23 trong 23 Trưởng CLB'), findsOneWidget);

      // a search looks in the whole list and starts on its first page
      final search = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Tìm tên Trưởng CLB, câu lạc bộ, số điện thoại');
      await tester.enterText(search, 'truong mau 1');
      await tester.pumpAndSettle();
      expect(tile(10), findsOneWidget);
      expect(find.byKey(const ValueKey('heads-page:1')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
