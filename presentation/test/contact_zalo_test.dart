import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  test('the office Zalo is read, saved and kept on a copy', () {
    final info = FederationInfo.fromJson({'zalo': '0123456789', 'zalo_office': ' 0123456780 '});
    expect(info.zaloOffice, '0123456780');
    expect(info.copyWith(heroAutoplay: false).toJson()['zalo_office'], '0123456780');
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('"Liên hệ" opens the two Zalo lines at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository()..federation = const FederationInfo(zalo: '0123456789', zaloOffice: '0123456780');
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      state.go(AppPage.contact);
      await tester.pumpAndSettle();
      expect(find.text('Zalo admin'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('contact-zalo')));
      await tester.tap(find.byKey(const ValueKey('contact-zalo')));
      await tester.pumpAndSettle();
      expect(find.text('Zalo admin'), findsOneWidget);
      expect(find.text('Zalo văn phòng'), findsOneWidget);
    });
  }
}
