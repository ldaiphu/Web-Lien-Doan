import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

void main() {
  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('a visitor reads the privacy policy from the menu (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(FakeRepository());
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await tester.pumpAndSettle();
      if (width < 900) {
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
      }
      final link = find.byKey(const ValueKey('privacy-policy-footer'));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('Chính sách bảo mật'), findsWidgets);
      expect(find.textContaining('Người quản trị web và cán bộ liên đoàn'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Đã hiểu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
