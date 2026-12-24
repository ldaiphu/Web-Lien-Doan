import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  for (final (i, club) in ['c1', 'c1', 'c1', 'c2'].indexed) {
    repo.entryList.add(BeltExamEntry(id: 'x$i', examId: 'e1', clubId: club, fullName: 'Thí sinh $i', birthYear: 2012, targetBelt: 'Đai vàng'));
  }
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, Size size, String login) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(login, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _field(String k) => find.descendant(of: _key(k), matching: find.byType(EditableText));

const _account = PaymentAccount(bankBin: '970436', accountNo: '0123456789', accountName: 'LIEN DOAN MAU');

void main() {
  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('a club sees its belt exam fee and the QR code of what it owes (${width.toInt()} px)', (tester) async {
      final repo = _repo();
      final state = await _pump(tester, repo, Size(width, 3000), FakeRepository.coachEmail);
      state.openExam('e1');
      await tester.pumpAndSettle();
      expect(find.textContaining('3 thí sinh × 50.000 đ = 150.000 đ'), findsOneWidget);
      expect(find.textContaining('chưa cập nhật số tài khoản'), findsOneWidget);

      repo.accountList.add(_account);
      await state.refresh();
      await tester.pumpAndSettle();
      final qr = _account.vietQr(amount: 150000, content: 'THIDAI 2502 QUANG TRUNG KARATE');
      expect(_key('fee-qr:$qr'), findsOneWidget);
      expect(find.byKey(const ValueKey('exam-fees-open')), findsNothing);

      // confirmed for less than the list asks now: only the rest is due
      repo.feeList.add(FeeConfirmation(kind: FeeKind.exam, eventId: 'e1', clubId: 'c1', amount: 100000, confirmedAt: DateTime(2026, 11, 3)));
      await state.refresh();
      await tester.pumpAndSettle();
      expect(find.textContaining('còn thiếu 50.000 đ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the office enters the account and the fee, confirms, and keeps the book (${width.toInt()} px)', (tester) async {
      final repo = _repo();
      final state = await _pump(tester, repo, Size(width, 3000), loginToEmail('ketoan'));
      state.openExam('e1');
      await tester.pumpAndSettle();
      await tester.tap(_key('exam-fees-open'));
      await tester.pumpAndSettle();
      await tester.tap(_key('payment-account-edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: _key('payment-bank'), matching: find.byType(InkWell)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vietcombank').last);
      await tester.pumpAndSettle();
      await tester.enterText(_field('payment-no'), '0123 456 789');
      await tester.enterText(_field('payment-name'), 'Liên đoàn Mẫu');
      await tester.tap(_key('payment-save'));
      await tester.pumpAndSettle();
      final saved = repo.accountList.single;
      expect((saved.tournamentId, saved.bankBin, saved.accountNo, saved.accountName), (null, '970436', '0123456789', 'LIEN DOAN MAU'));

      await tester.tap(_key('exam-fee-edit'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('exam-fee-amount'), '60.000');
      await tester.tap(_key('exam-fee-save'));
      await tester.pumpAndSettle();
      expect(state.examById('e1')!.entryFee, 60000);
      expect(find.text('180.000 đ'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await state.confirmFee(FeeKind.exam, 'e1', 'c1', amount: 180000);
      await state.saveFinanceEntry(FinanceEntry(
          kind: FinanceKind.income, date: DateTime(2027, 2, 1), category: 'Tài trợ', description: 'Tài trợ mẫu', amount: 1000000));
      Navigator.of(tester.element(find.text('Lệ phí thi thăng đai').last)).pop();
      state.go(AppPage.admin);
      await tester.pumpAndSettle();
      await tester.tap(_key('admin-tab:Thu chi'));
      await tester.pumpAndSettle();
      await tester.tap(_key('finance-add-expense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: _key('finance-dialog'), matching: find.byType(EditableText)).first, '10/01/2027');
      await tester.enterText(_field('finance-amount'), '250.000');
      await tester.enterText(_field('finance-description'), 'In giấy chứng nhận');
      await tester.tap(_key('finance-category:Văn phòng phẩm, in ấn'));
      await tester.pumpAndSettle();
      await tester.tap(_key('finance-save'));
      await tester.pumpAndSettle();
      expect(_key('finance-dialog'), findsNothing);

      // the confirmed fee (3 January 2027 in the fake) came into the book by itself
      final r = FinanceReport.compute(const FinanceQuarter(2027, 1), state.financeLines);
      expect((r.totalIncome, r.totalExpense, r.closing), (1180000, 250000, 930000));
      expect(r.incomeByCategory.map((s) => s.category), ['Tài trợ', kExamFeeCategory]);
      final detail = financeExport(state, r, summary: false), sums = financeExport(state, r, summary: true);
      expect(detail.rows.length, 5);
      expect(sums.totalRow!.sublist(2), [3, 1180000, 250000]);
      expect(detail.toXlsx(), isNotEmpty);
      expect(sums.toDocx(), isNotEmpty);
      await tester.tap(_key('finance-view:summary'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the office controls the fees of a tournament it was granted nothing on', (tester) async {
    for (final width in const [390.0, 800.0, 1440.0]) {
      final repo = _repo();
      repo.tournamentList[0] = repo.tournamentList[0].copyWithFees(150000);
      final t = repo.tournamentList[0].id!;
      repo.registrationList.add(Registration(
          id: 'r1', tournamentId: t, clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'));
      final state = await _pump(tester, repo, Size(width, 3000), loginToEmail('ketoan'));
      state.go(AppPage.admin);
      await tester.pumpAndSettle();
      await tester.tap(_key('admin-tab:Giải đấu'));
      await tester.pumpAndSettle();
      await tester.tap(_key('tournament-fees:$t'));
      await tester.pumpAndSettle();
      expect(_key('payment-account-edit'), findsOneWidget);
      expect(find.text('Bảng tổng hợp lệ phí'), findsOneWidget);
      await state.savePaymentAccount(PaymentAccount(tournamentId: t, bankBin: '970418', accountNo: '555666777', accountName: 'LIEN DOAN MAU'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('Xác nhận đã nộp').last);
      await state.confirmFee(FeeKind.tournament, t, 'c1', amount: 150000);
      await tester.pumpAndSettle();
      expect(state.feeConfirmed(FeeKind.tournament, t, 'c1'), isTrue);
      expect(tournamentFeeSummaryExport(state, state.tournamentById(t)!).rows.single.last, 'Đã nộp đủ');
      expect(tester.takeException(), isNull, reason: '$width px');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('tournament fees: the QR code uses the account the thư ký giải gave', (tester) async {
    final repo = _repo();
    repo.tournamentList[0] = repo.tournamentList[0].copyWithFees(150000);
    repo.registrationList.add(const Registration(
        id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'));
    final state = await _pump(tester, repo, const Size(1440, 3000), loginToEmail('tk.giai'));
    await expectLater(state.savePaymentAccount(_account), throwsA(isA<AppException>()), reason: 'the office account is not theirs');
    await state.savePaymentAccount(const PaymentAccount(tournamentId: 't1', bankBin: '970418', accountNo: '555666777', accountName: 'THU KY MAU'));
    await state.signOut();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    final registered = find.textContaining('Đã đăng ký');
    if (_key('tournament-fee-qr').evaluate().isEmpty) {
      await tester.tap(registered.first);
      await tester.pumpAndSettle();
    }
    await tester.tap(_key('tournament-fee-qr'));
    await tester.pumpAndSettle();
    final dialog = _key('fee-qr-dialog');
    expect(find.descendant(of: dialog, matching: find.text('BIDV')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('150.000 đ')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('GIAI 1203 QUANG TRUNG KAR')), findsOneWidget);
  });

  testWidgets('the chủ tịch reads the book, clubs and other staff do not', (tester) async {
    final repo = _repo();
    repo.financeList.add(FinanceEntry(id: 'f', kind: FinanceKind.income, date: DateTime.now(), category: 'Tài trợ', description: 'Quà mẫu', amount: 5));
    final state = await _pump(tester, repo, const Size(1440, 2000), loginToEmail(FakeRepository.presidentLogin));
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(_key('admin-tab:Thu chi'));
    await tester.pumpAndSettle();
    expect(find.text('Quà mẫu'), findsOneWidget);
    expect(_key('finance-add-income'), findsNothing);
    expect(_key('finance-edit:f'), findsNothing);
    for (final login in [FakeRepository.viewerEmail, FakeRepository.coachEmail]) {
      await state.signOut();
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      expect(state.canViewFinance, isFalse);
      expect(state.financeEntries, isEmpty);
    }
  });
}

extension on Tournament {
  Tournament copyWithFees(int first) => Tournament.fromJson({...toJson(), 'id': id, 'fee_individual_1': first});
}
