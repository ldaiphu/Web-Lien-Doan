import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/vip_plans.dart';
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
    testWidgets('a club without VIP sees the features, and the prices once a master allows buying (${width.toInt()} px)', (tester) async {
      final (repo, state) = await open(tester, width, photosExpiredLogin, setUp: (r) => r.clubPhotoFiles.clear());
      Finder inFeatures(String text) => find.descendant(of: key('vip-features'), matching: find.text(text));
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý · VIP'));
      await tester.pumpAndSettle();
      for (final f in VipFeature.values) {
        expect(inFeatures(f.label), findsOneWidget);
      }
      // the photo store is in Gói 2 only
      expect(inFeatures('Gói 1, Gói 2'), findsNWidgets(3));
      expect(inFeatures('Gói 2'), findsOneWidget);
      expect(key('vip-prices'), findsOneWidget);
      expect(find.text('99.000 đ/tháng'), findsOneWidget);
      expect(find.textContaining('1.428.000 đ'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Đóng'));
      await tester.pumpAndSettle();

      repo.webPriceList = repo.webPriceList.copyWith(vipOpen: false);
      await state.refresh();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý · VIP'));
      await tester.pumpAndSettle();
      expect(inFeatures('Điểm danh'), findsOneWidget);
      expect(key('vip-closed'), findsOneWidget);
      expect(find.textContaining('đ/tháng'), findsNothing);
    });

    testWidgets('a VIP club sees what its own plan costs to renew, when a master allows buying (${width.toInt()} px)', (tester) async {
      final (repo, state) = await open(tester, width, photosHeadLogin);
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(key('vip-renew-prices')).data?.replaceAll('\u00a0', ' '), 'Gói 2: 1 tháng 139.000 đ · 6 tháng 774.000 đ · 12 tháng 1.428.000 đ');
      await tester.tap(key('vip-renew'));
      await tester.pumpAndSettle();
      expect(key('vip-features'), findsOneWidget);
      expect(find.text('Tiền gia hạn'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Đóng'));
      await tester.pumpAndSettle();

      repo.webPriceList = repo.webPriceList.copyWith(vipOpen: false);
      await state.refresh();
      await tester.pumpAndSettle();
      expect(key('vip-renew'), findsNothing);
      expect(key('vip-renew-prices'), findsNothing);
    });
  }

  testWidgets('VIP that ended while the page was open: the dialog says when and gives the prices to renew', (tester) async {
    final (_, state) = await open(tester, 390, photosExpiredLogin, setUp: (r) => r.clubPhotoFiles.clear());
    // on the next load the server gives no end date any more (club_vip_until)
    state.clubVipUntil = DateTime.now().subtract(const Duration(minutes: 2));
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý · VIP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('VIP của câu lạc bộ đã hết hạn lúc'), findsOneWidget);
    expect(find.text('Tiền gia hạn'), findsOneWidget);
    expect(key('vip-plan:1'), findsOneWidget);
  });

  testWidgets('VIP ended with photos left: the page gives the prices of both plans; an HLV sees none', (tester) async {
    final (_, state) = await open(tester, 390, photosExpiredLogin);
    await tester.tap(find.byKey(const ValueKey('club-photos-open')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(key('vip-renew-prices')).data?.replaceAll('\u00a0', ' '), allOf(contains('Gói 1: 1 tháng 119.000 đ'), contains('\nGói 2: 1 tháng 139.000 đ')));

    await state.signOut();
    await state.signIn(photosCoachLogin, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tester.pumpAndSettle();
    expect(find.text('Điểm danh'), findsWidgets);
    expect(key('vip-renew-prices'), findsNothing);
  });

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
