import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'club_photos_demo.dart';
import 'fake_repository.dart';

void main() {
  final head = 'u-${loginToEmail(photosHeadLogin)}';

  Future<(FakeRepository, AppState)> open(WidgetTester tester, double width, String login, {void Function(FakeRepository)? setUp}) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = clubPhotosDemo(photos: 2);
    setUp?.call(repo);
    final state = AppState(repo);
    await state.init();
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.signIn(login, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    return (repo, state);
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  test('the prices: 20,000 VND a month between the plans, whole months', () {
    const prices = WebPrices.standard;
    for (final m in kVipMonths) {
      expect(prices.vipMonthly(VipPlan.album, m) - prices.vipMonthly(VipPlan.basic, m), 20000);
      for (final p in VipPlan.values) {
        expect(prices.vipMonthly(p, m) * m, prices.vipPrice(p, m));
      }
    }
    expect([for (final m in kVipMonths) prices.vipMonthly(VipPlan.basic, m)], [119000, 109000, 99000]);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('a club without VIP sees the prices (${width.toInt()} px)', (tester) async {
      await open(tester, width, photosExpiredLogin, setUp: (r) => r.clubPhotoFiles.clear());
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý · VIP'));
      await tester.pumpAndSettle();
      expect(key('vip-prices'), findsOneWidget);
      expect(find.text('99.000 đ/tháng'), findsOneWidget);
      expect(find.textContaining('1.428.000 đ'), findsOneWidget);
    });
  }

  testWidgets('Gói 1 has no photo store; photos left from Gói 2 can still be seen, not added to', (tester) async {
    final (repo, state) = await open(tester, 1440, photosHeadLogin, setUp: (r) => r.vipPlans[head] = VipPlan.basic);
    expect(state.canOpenManagement, isTrue);
    expect(state.canAddPhotos, isFalse);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kho ảnh'));
    await tester.pumpAndSettle();
    expect(key('club-photos-no-album'), findsOneWidget);
    expect(key('club-photos-upload'), findsNothing);
    repo.clubPhotoFiles.clear();
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Kho ảnh'), findsNothing);
  });
}
