import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'tuition_qr_demo.dart';

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _field(String k) => find.descendant(of: _key(k), matching: find.byType(EditableText));

void main() {
  testWidgets('a debt of a million or more stays on one line of the table', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = tuitionQrDemo();
    final month = monthOf(DateTime.now());
    repo.rateRows
      ..clear()
      ..add(TuitionRate(clubId: 'c1', fromMonth: addMonths(month, -2), mode: TuitionMode.month, amount: 400000));
    repo.termRows.add(StudentTerm(athleteId: 'a1', clubId: 'c1', startMonth: addMonths(month, -2)));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(tuitionHeadLogin, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    for (final f in [find.widgetWithText(AppOutlineButton, 'Quản lý'), find.text('Học phí')]) {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    final debt = find.text('1.200.000');
    expect(debt, findsOneWidget);
    expect(tester.getSize(debt).height, lessThan(30));
  });

  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('tuition QR codes: the account, one payment and the debt (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      final repo = tuitionQrDemo();
      final state = AppState(repo);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(tuitionHeadLogin, FakeRepository.password);
      state.go(AppPage.athletes);
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
      await tap(find.text('Học phí'));

      // no account yet: the code says what is missing
      expect(find.textContaining('Chưa có số tài khoản nhận học phí'), findsOneWidget);
      await tap(find.byTooltip('Ghi nhận đóng học phí').first);
      await tap(_key('tuition-qr'));
      expect(find.textContaining('nhập số tài khoản nhận học phí'), findsOneWidget);
      Navigator.of(tester.element(_key('tuition-qr-dialog'))).pop();
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(AppOutlineButton, 'Hủy'));

      // the Trưởng CLB enters it once
      await tap(_key('payment-account-edit'));
      await tester.enterText(_field('payment-no'), '0000 000 000');
      await tester.enterText(_field('payment-name'), 'Tài khoản mẫu');
      await tap(find.descendant(of: _key('payment-bank'), matching: find.byType(InkWell)));
      await tester.tap(find.text('Vietcombank').last);
      await tester.pumpAndSettle();
      await tap(_key('payment-save'));
      final account = repo.clubAccounts['c1']!;
      expect([account.bankBin, account.accountNo, account.accountName], ['970436', '0000000000', 'TAI KHOAN MAU']);
      expect(find.textContaining('Tài khoản nhận học phí: Vietcombank · 0000000000'), findsOneWidget);

      // one payment: the code follows the months and the amount typed (a discount)
      final month = monthOf(DateTime.now());
      final first = addMonths(month, -2);
      await tap(find.byTooltip('Ghi nhận đóng học phí').first);
      await tap(find.text('3 tháng'));
      await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextFormField)).first, '800000');
      await tap(_key('tuition-qr'));
      final note = tuitionTransferContent([first, addMonths(month, -1), month], 'Nguyễn Văn An');
      expect(_key('fee-qr:${account.vietQr(amount: 800000, content: note)}'), findsOneWidget);
      await tap(_key('fee-qr-message'));
      expect(copied, allOf(contains('Nguyễn Văn An'), contains('800.000 đ'), contains('0000000000'), contains(note)));
      Navigator.of(tester.element(_key('tuition-qr-dialog'))).pop();
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
      expect(repo.paymentRows, isEmpty); // a code records nothing

      // the whole debt, from the student's window
      await tap(_key('tuition-student:a1'));
      await tap(_key('tuition-qr-debt'));
      expect(_key('fee-qr:${account.vietQr(amount: 900000, content: note)}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('only those who keep the tuition reach the account', () async {
    final repo = tuitionQrDemo(account: const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU'));
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    expect((await state.loadClubBook('c1')).account, isNull);
    await expectLater(repo.clubPaymentAccount('c1'), throwsA(isA<AppException>()));
  });
}
