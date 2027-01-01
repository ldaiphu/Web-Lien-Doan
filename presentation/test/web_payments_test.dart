import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/web_payments.dart';

import 'club_photos_demo.dart';
import 'fake_repository.dart';

const _account = PaymentAccount(bankBin: '970436', accountNo: '0123456789', accountName: 'NGUYEN VAN MAU');

void main() {
  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<(FakeRepository, AppState)> open(WidgetTester tester, String login, {double width = 1440, void Function(FakeRepository)? setUp}) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pick = WebPayView.pickBill;
    WebPayView.pickBill = (_) async => drawnPhoto(1, width: 300, height: 500);
    addTearDown(() => WebPayView.pickBill = pick);
    final repo = clubPhotosDemo(photos: 0)..webAccount = _account;
    setUp?.call(repo);
    final state = AppState(repo);
    await state.init();
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.signIn(login, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    return (repo, state);
  }

  test('transfer notes fit a VietQR note', () {
    expect(vipTransferContent(VipPlan.album, 6, 'Câu lạc bộ Karate Quang Trung'), startsWith('VIP G2 6T '));
    final r = TournamentRequest(clubId: 'c1', name: 'Giải', startDate: DateTime(2027, 3, 5), location: 'x');
    expect(webFeeTransferContent(r, 'Câu lạc bộ có một cái tên rất là dài'), startsWith('WEB GIAI 0503 '));
    for (final p in VipPlan.values) {
      for (final m in kVipMonths) {
        expect(vipTransferContent(p, m, 'Câu lạc bộ có một cái tên rất là dài').length, lessThanOrEqualTo(25));
      }
    }
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('a club picks a plan, sees its QR code, sends the bill; a master confirms (${width.toInt()} px)', (tester) async {
      final (repo, state) = await open(tester, photosExpiredLogin, width: width);
      await tap(tester, find.text('Quản lý · VIP'));
      expect(key('web-bill-send'), findsNothing);
      await tap(tester, key('vip-plan:2'));
      await tap(tester, key('vip-months:6'));
      final qr = _account.vietQr(amount: 774000, content: vipTransferContent(VipPlan.album, 6, state.clubName('c2')));
      expect(key('fee-qr:$qr'), findsOneWidget);
      await tap(tester, key('web-bill-pick'));
      await tap(tester, key('web-bill-send'));
      expect(key('vip-bill-waiting'), findsOneWidget);
      expect(state.clubIsVip, isFalse);
      await tap(tester, find.text('Đóng').last);

      await state.signOut();
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      expect(adminTodos(state).map((t) => t.key), contains('web-bills'));
      state.openAdminTab(kAdminTabWebFees);
      await tester.pumpAndSettle();
      final id = repo.webPaymentList.single.id;
      await tap(tester, key('web-bill:$id'));
      expect(key('web-bill-dialog'), findsOneWidget);
      await tap(tester, find.text('Đóng').last);
      await tap(tester, key('web-confirm:$id'));
      await tap(tester, find.text('Đã nhận tiền').last);
      final head = 'u-${loginToEmail(photosExpiredLogin)}';
      expect(state.vipOf(head)?.plan, VipPlan.album);
      expect(key('web-sales:${DateTime.now().month}'), findsOneWidget);
      expect(webFeesExport(state, DateTime.now().year).rows.single[5], 774000);
    });
  }

  testWidgets('a running VIP renews its own plan only', (tester) async {
    await open(tester, photosHeadLogin);
    await tap(tester, find.text('Quản lý'));
    await tap(tester, key('vip-renew'));
    expect(key('vip-plan:1'), findsNothing);
    await tap(tester, key('vip-months:1'));
    expect(find.text('139.000 đ'), findsOneWidget);
  });

  testWidgets('no account entered: no QR code, no bill', (tester) async {
    await open(tester, photosExpiredLogin, setUp: (r) => r.webAccount = null);
    await tap(tester, find.text('Quản lý · VIP'));
    await tap(tester, key('vip-plan:1'));
    await tap(tester, key('vip-months:1'));
    expect(find.textContaining('chưa nhập số tài khoản'), findsOneWidget);
    expect(key('web-bill-pick'), findsNothing);
  });

  testWidgets('a refused bill says why and can be sent again', (tester) async {
    final (repo, state) = await open(tester, photosExpiredLogin);
    await state.sendWebPayment(WebPaymentKind.vip, bill: PickedFile(drawnPhoto(1).bytes, 'b.jpg', 'image/jpeg'), amount: 119000, plan: VipPlan.basic, months: 1);
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.openAdminTab(kAdminTabWebFees);
    await tester.pumpAndSettle();
    await tap(tester, key('web-refuse:${repo.webPaymentList.single.id}'));
    await tester.enterText(find.descendant(of: key('web-refuse-reason'), matching: find.byType(EditableText)), 'Chưa thấy tiền');
    await tap(tester, key('web-refuse-confirm'));
    await state.signOut();
    await state.signIn(photosExpiredLogin, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Quản lý · VIP'));
    expect(find.textContaining('Chưa thấy tiền'), findsOneWidget);
    expect(key('vip-plan:1'), findsOneWidget);
  });

  test('a tournament pays by its expected athletes; the prices survive the trip to the database', () {
    const p = WebPrices.standard;
    expect([for (final n in [1, 100, 101, 300, 301]) p.tournamentFee(n)], [200000, 200000, 500000, 500000, 1000000]);
    expect(WebPrices.fromJson(p.toJson()).toJson(), p.toJson());
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('a master changes the prices: new requests follow, those sent keep their fee (${width.toInt()} px)', (tester) async {
      final (repo, state) = await open(tester, photosHeadLogin, width: width);
      TournamentRequest request(String name, int n) => TournamentRequest(
          clubId: 'c1', name: name, startDate: DateTime(2099, 3, 5), location: 'x', expectedAthletes: n, useWeb: true);
      await state.saveTournamentRequest(request('Giải trước', 150));
      await state.signOut();
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      state.openAdminTab(kAdminTabWebFees);
      await tester.pumpAndSettle();
      await tap(tester, key('web-prices-edit'));
      Future<void> type(String k, String text) =>
          tester.enterText(find.descendant(of: key(k), matching: find.byType(EditableText)), text);
      await type('price-limit:1', '300');
      await tap(tester, key('web-prices-save'));
      expect(find.text('Phải lớn hơn mức 1.'), findsOneWidget);
      await type('price-limit:1', '120');
      await type('price-fee:2', '600.000');
      await type('price-vip:2:12', '1.500.000');
      await tap(tester, key('web-prices-save'));
      expect(key('web-prices-dialog'), findsNothing);
      expect(repo.webPriceList.vipPrice(VipPlan.album, 12), 1500000);
      await state.signOut();
      await state.signIn(photosHeadLogin, FakeRepository.password);
      await state.saveTournamentRequest(request('Giải sau', 150));
      await state.saveTournamentRequest(request('Giải nhỏ', 120));
      expect({for (final r in state.tournamentRequests) r.name: r.webFee}, {'Giải trước': 500000, 'Giải sau': 600000, 'Giải nhỏ': 200000});
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('a master turns buying VIP and the tournament fee on and off (${width.toInt()} px)', (tester) async {
      final (repo, state) = await open(tester, photosExpiredLogin, width: width, setUp: (r) => r.webPriceList = WebPrices.standard);
      Future<void> as(String login, AppPage page) async {
        await state.signOut();
        await state.signIn(login, FakeRepository.password);
        page == AppPage.admin ? state.openAdminTab(kAdminTabWebFees) : state.go(page);
        await tester.pumpAndSettle();
      }

      // off: no price, no plan to pick, no question about the website
      await tap(tester, find.text('Quản lý · VIP'));
      expect(key('vip-closed'), findsOneWidget);
      expect(key('vip-prices'), findsNothing);
      await tap(tester, find.text('Đóng').last);
      state.go(AppPage.tournaments);
      await tester.pumpAndSettle();
      await tap(tester, key('treq-new'));
      expect(key('treq-web:true'), findsNothing);
      expect(find.textContaining('200.000 đ'), findsNothing);
      await tap(tester, find.text('Hủy').last);

      await as(FakeRepository.masterEmail, AppPage.admin);
      await tap(tester, key('web-open:vip'));
      expect((repo.webPriceList.vipOpen, repo.webPriceList.tournamentOpen), (true, false));
      await tap(tester, key('web-open:tournament'));
      expect((repo.webPriceList.vipOpen, repo.webPriceList.tournamentOpen), (true, true));

      await as(photosExpiredLogin, AppPage.athletes);
      await tap(tester, find.text('Quản lý · VIP'));
      expect(key('vip-plan:1'), findsOneWidget);
      await tap(tester, find.text('Đóng').last);
      state.go(AppPage.tournaments);
      await tester.pumpAndSettle();
      await tap(tester, key('treq-new'));
      expect(key('treq-web:true'), findsOneWidget);
    });
  }

  testWidgets("a tournament's website fee: bill from the request, seen by the master", (tester) async {
    final (repo, state) = await open(tester, photosHeadLogin);
    await state.saveTournamentRequest(TournamentRequest(
        clubId: 'c1', name: 'Giải mẫu', startDate: DateTime.now().add(const Duration(days: 60)), location: 'Nhà thi đấu', expectedAthletes: 100, useWeb: true));
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    final id = state.tournamentRequests.single.id;
    await tap(tester, key('treq-pay:$id'));
    await tap(tester, key('web-bill-pick'));
    await tap(tester, key('web-bill-send'));
    expect(repo.webPaymentList.single.amount, 200000);
    await tap(tester, find.text('Đóng').last);
    expect(key('treq-pay:$id'), findsNothing);
    expect(find.text('Phí web: đã gửi bill, chờ admin xác nhận'), findsOneWidget);
  });
}
