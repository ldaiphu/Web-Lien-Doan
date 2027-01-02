import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/management_export.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'tuition_qr_demo.dart';

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _field(String k) => find.descendant(of: _key(k), matching: find.byType(EditableText));

const _account = PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');

/// The VIP club with a past exam, the next one (three of its candidates and one of an invited club) and a
/// later one.
FakeRepository _demo() {
  final repo = tuitionQrDemo(account: _account);
  BeltExam exam(String id, DateTime day) => BeltExam(
      id: id, name: 'Kỳ thi $id', examDate: day, clubId: 'c1', guestClubIds: const ['c2'], status: ExamStatus.confirmed, entryFee: 50000);
  repo.examList.addAll([exam('x-past', DateTime(2020, 1, 5)), exam('x-next', DateTime(2099, 3, 15)), exam('x-later', DateTime(2099, 6, 15))]);
  void add(String id, String exam, String club, String name) => repo.entryList.add(BeltExamEntry(
      id: id, examId: exam, clubId: club, fullName: name, birthYear: 2014, currentBelt: 'Đai trắng', targetBelt: 'Đai vàng'));
  add('p1', 'x-past', 'c1', 'Nguyễn Văn Cũ');
  add('n1', 'x-next', 'c1', 'Nguyễn Văn An');
  add('n2', 'x-next', 'c1', 'Trần Thị Bình');
  add('n3', 'x-next', 'c1', 'Võ Minh Mẫu');
  add('g1', 'x-next', 'c2', 'Khách Mời');
  return repo;
}

void main() {
  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('a VIP club keeps the fees of its belt exam candidates (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      final repo = _demo();
      final state = AppState(repo);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      String label(String entry) => tester.widget<AppOutlineButton>(_key('club-exam-fee:$entry')).label;

      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(tuitionHeadLogin, FakeRepository.password);
      state.go(AppPage.athletes);
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
      await tap(find.text('Lệ phí thi đai'));

      // opens on the next exam to come, with the club's own candidates only and no fee yet
      expect(find.textContaining('Kỳ thi x-next'), findsOneWidget);
      expect(find.text('Chưa đặt lệ phí thi'), findsOneWidget);
      expect(find.text('Nguyễn Văn An (2014)'), findsOneWidget);
      expect(find.text('Khách Mời (2014)'), findsNothing);
      expect(_key('club-exam-fee:n1'), findsNothing);

      // the club's fee, not the one it pays the federation
      await tap(_key('club-exam-fee-set'));
      await tester.enterText(_field('club-exam-fee-amount'), '150.000');
      await tester.pump();
      await tap(_key('club-exam-fee-save'));
      expect(repo.clubExamFeeRows, {('c1', 'x-next'): 150000});
      expect(find.text('Lệ phí thi: 150.000 đ mỗi em'), findsOneWidget);
      expect([label('n1'), label('n2'), label('n3')], List.filled(3, 'Chưa đóng 150.000 đ'));
      expect([find.text('0/3'), find.text('450.000 đ')], everyElement(findsOneWidget));

      // one pays by the QR code to the club's own account
      await tap(_key('club-exam-fee:n1'));
      final note = examFeeTransferContent('Nguyễn Văn An');
      expect(_key('fee-qr:${_account.vietQr(amount: 150000, content: note)}'), findsOneWidget);
      await tap(_key('fee-qr-message'));
      expect(copied, allOf(contains('Nguyễn Văn An'), contains('150.000 đ'), contains('0000000000'), contains(note)));
      expect(repo.clubExamPaymentRows, isEmpty); // a code records nothing
      await tap(_key('club-exam-paid'));
      expect(label('n1'), 'Đã đóng 150.000 đ');
      expect(repo.clubExamPaymentRows['n1']!.paidOn, dayOf(DateTime.now()));

      // one is reduced (the code follows), one is free
      await tap(_key('club-exam-fee:n2'));
      await tester.enterText(_field('club-exam-pay-amount'), '75000');
      await tester.pump();
      expect(_key('fee-qr:${_account.vietQr(amount: 75000, content: examFeeTransferContent('Trần Thị Bình'))}'), findsOneWidget);
      await tap(_key('club-exam-pay-save'));
      await tap(_key('club-exam-fee:n3'));
      await tester.enterText(_field('club-exam-pay-amount'), '');
      await tester.pump();
      expect(tester.widget<AppOutlineButton>(_key('club-exam-pay-save')).onPressed, isNull); // an emptied field is not "free"
      await tester.enterText(_field('club-exam-pay-amount'), '0');
      await tester.pump();
      expect(tester.widget<AppButton>(_key('club-exam-paid')).onPressed, isNull);
      await tap(_key('club-exam-pay-save'));
      expect([label('n2'), label('n3')], ['Chưa đóng 75.000 đ', 'Miễn lệ phí']);
      expect([find.text('1/2'), find.text('150.000 đ'), find.text('75.000 đ')], everyElement(findsOneWidget));

      // who still owes
      await tap(_key('club-exam-filter:owing'));
      expect([_key('club-exam-fee:n1'), _key('club-exam-fee:n3')], everyElement(findsNothing));
      expect(_key('club-exam-fee:n2'), findsOneWidget);
      await tap(_key('club-exam-filter:all'));

      // the printed list
      final table = clubExamFeeExport(state, await state.loadClubBook('c1'), state.examById('x-next')!,
          [for (final e in state.examEntries) if (e.examId == 'x-next' && e.clubId == 'c1') e]);
      expect([for (final r in table.rows) (r[5], r[6])], [(150000, formatDate(DateTime.now())), (75000, 'Chưa đóng'), (0, 'Miễn')]);
      expect(table.totalRow, ['', 'Tổng lệ phí', '', '', '', 225000, '']);
      expect(table.subtitle, contains('Đã thu 150.000 đ, còn thiếu 75.000 đ'));

      // taken back: nothing is kept; a new fee reaches only those without an amount of their own
      await tap(_key('club-exam-fee:n1'));
      await tap(_key('club-exam-pay-undo'));
      expect(repo.clubExamPaymentRows.keys, unorderedEquals(['n2', 'n3']));
      await tap(_key('club-exam-fee-set'));
      await tester.enterText(_field('club-exam-fee-amount'), '200000');
      await tester.pump();
      await tap(_key('club-exam-fee-save'));
      expect([label('n1'), label('n2'), label('n3')], ['Chưa đóng 200.000 đ', 'Chưa đóng 75.000 đ', 'Miễn lệ phí']);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('the tuition is added to the exam fee: one code, both recorded, both taken back (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      // a1 owes three months, a2 this month only; a paid-up student and one typed by hand
      final repo = _demo();
      final month = monthOf(DateTime.now());
      final months = [for (var i = -2; i <= 1; i++) addMonths(month, i)];
      repo.clubExamFeeRows[('c1', 'x-next')] = 150000;
      repo.entryList.removeWhere((e) => e.examId == 'x-next' && e.clubId == 'c1');
      repo.athleteList.add(const Athlete(id: 'a9', clubId: 'c1', fullName: 'Đỗ Đủ Mẫu', birthYear: 2013));
      repo.paymentRows.add(TuitionPayment(
          id: 'old', clubId: 'c1', athleteId: 'a9', fromMonth: months.first, months: 3, amount: 900000, paidOn: DateTime.now()));
      for (final (id, athlete, name) in const [
        ('n1', 'a1', 'Nguyễn Văn An'),
        ('n2', 'a2', 'Trần Thị Bình'),
        ('n3', 'a9', 'Đỗ Đủ Mẫu'),
        ('n4', null, 'Võ Nhập Tay'),
      ]) {
        repo.entryList.add(BeltExamEntry(
            id: id, examId: 'x-next', clubId: 'c1', athleteId: athlete, fullName: name, birthYear: 2012, targetBelt: 'Đai vàng'));
      }
      final state = AppState(repo);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Finder code(int amount, String note) => _key('fee-qr:${_account.vietQr(amount: amount, content: note)}');
      Finder monthChip(DateTime m) => _key('club-exam-tuition:${toSqlDate(m)}');
      bool picked(DateTime m) => tester.widget<FilterChip>(monthChip(m)).selected;
      bool ticked() => tester.widget<CheckboxListTile>(_key('club-exam-with-tuition')).value!;
      AppButton paidButton() => tester.widget<AppButton>(_key('club-exam-paid'));

      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(tuitionHeadLogin, FakeRepository.password);
      state.go(AppPage.athletes);
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
      await tap(find.text('Lệ phí thi đai'));
      expect([find.text('Còn nợ học phí: 900.000 đ'), find.text('Còn nợ học phí: 300.000 đ')], everyElement(findsOneWidget));

      // the fee alone, as before, until the tuition is ticked
      await tap(_key('club-exam-fee:n1'));
      expect(ticked(), isFalse);
      expect(code(150000, examFeeTransferContent('Nguyễn Văn An')), findsOneWidget);
      expect(paidButton().label, 'Đã đóng');
      await tap(_key('club-exam-with-tuition'));
      expect([for (final m in months) picked(m)], [true, true, true, false]); // next month only on request
      expect(find.text('Tổng cộng: 1.050.000 đ'), findsOneWidget);
      expect(code(1050000, 'THI DAI HP 3T N VAN AN'), findsOneWidget);

      // without the oldest month, and reduced
      await tap(monthChip(months[0]));
      final note = examFeeTransferContent('Nguyễn Văn An', tuition: [months[1], months[2]]);
      expect(code(750000, note), findsOneWidget);
      await tester.enterText(_field('club-exam-tuition-amount'), '');
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('fee-qr:')), findsNothing);
      expect(paidButton().onPressed, isNull);
      await tester.enterText(_field('club-exam-tuition-amount'), '500.001');
      await tester.pumpAndSettle();
      expect(code(650001, note), findsOneWidget);
      await tap(_key('fee-qr-message'));
      expect(
          copied,
          allOf([
            contains('- Lệ phí thi thăng đai ngày 15/03/2099: 150.000 đ'),
            contains('- Học phí tháng ${monthLabel(months[1])}, ${monthLabel(months[2])}: 500.001 đ'),
            contains('Tổng cộng: 650.001 đ'),
            contains('Nội dung: $note'),
          ]));
      expect(repo.paymentRows, hasLength(1)); // a code records nothing
      expect(paidButton().label, 'Đã đóng cả hai');
      await tap(_key('club-exam-paid'));
      expect(repo.clubExamPaymentRows['n1']!.amount, 150000);
      List<TuitionPayment> of(String athlete) => [for (final p in repo.paymentRows) if (p.athleteId == athlete) p];
      expect([for (final p in of('a1')) (p.fromMonth, p.months, p.amount, p.note)], [
        (months[1], 1, 250000, 'Đóng cùng lệ phí thi thăng đai 15/03/2099'),
        (months[2], 1, 250001, 'Đóng cùng lệ phí thi thăng đai 15/03/2099'),
      ]);
      expect(find.text('Còn nợ học phí: 900.000 đ'), findsNothing);
      expect(find.text('Còn nợ học phí: 300.000 đ'), findsNWidgets(2)); // a1's oldest month, a2

      // the next candidate opens with the tuition already added; unticked, only the fee is recorded
      await tap(_key('club-exam-fee:n2'));
      expect(ticked(), isTrue);
      expect(code(450000, examFeeTransferContent('Trần Thị Bình', tuition: [month])), findsOneWidget);
      await tap(monthChip(month)); // the last month off: the tuition is off
      expect(ticked(), isFalse);
      expect(monthChip(month), findsNothing);
      await tap(_key('club-exam-paid'));
      expect(repo.clubExamPaymentRows['n2']!.amount, 150000);
      expect(of('a2'), isEmpty);

      // nothing owed: next month can be paid ahead, when asked for
      await tap(_key('club-exam-fee:n3'));
      expect(ticked(), isFalse);
      await tap(_key('club-exam-with-tuition'));
      expect(picked(months[3]), isTrue);
      await tap(find.byTooltip('Đóng').last);

      // no profile, no tuition
      await tap(_key('club-exam-fee:n4'));
      expect(_key('club-exam-with-tuition'), findsNothing);
      expect(find.textContaining('không lấy từ hồ sơ võ sinh'), findsOneWidget);
      await tap(find.byTooltip('Đóng').last);

      // taken back: the tuition goes with the fee, other payments stay
      await tap(_key('club-exam-fee:n1'));
      expect(find.textContaining('đã đóng lệ phí thi 150.000 đ và học phí tháng ${monthLabel(months[1])}, ${monthLabel(months[2])}: 500.001 đ'), findsOneWidget);
      await tap(_key('club-exam-pay-undo'));
      expect(repo.clubExamPaymentRows.keys, ['n2']);
      expect([for (final p in repo.paymentRows) p.id], ['old']);
      expect(find.text('Còn nợ học phí: 900.000 đ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the same month of tuition is never recorded twice', () async {
    final repo = _demo();
    final state = AppState(repo);
    await state.init();
    await state.signIn(tuitionHeadLogin, FakeRepository.password);
    final entry = repo.entryList.firstWhere((e) => e.id == 'n1');
    final book = await state.loadClubBook('c1'); // read before the first press, and not read again
    final tuition = book.monthlyPayments('a1', book.dueMonths('a1'), 900000, note: kPaidWithExamNote);
    Future<void> press() => state.saveClubExamPayment(book, entry, amount: 150000, paid: true, tuition: tuition);
    await press();
    await expectLater(press(), throwsA(isA<AppException>().having((e) => e.message, 'message', contains('đã được ghi nhận rồi'))));
    expect(repo.paymentRows, hasLength(3));
  });

  testWidgets('a coach of the VIP club has no exam fee tab', (tester) async {
    final state = AppState(_demo());
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tester.pumpAndSettle();
    expect(find.text('Quản lý câu lạc bộ'), findsOneWidget);
    expect(find.text('Lệ phí thi đai'), findsNothing);
  });

  test('only those who keep the club\'s tuition reach its exam fees, for its own candidates', () async {
    final repo = _demo();
    repo.clubExamFeeRows[('c1', 'x-next')] = 150000;
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    expect((await state.loadClubBook('c1')).examFees, isEmpty);
    await expectLater(repo.clubExamFees('c1'), throwsA(isA<AppException>()));
    await state.signOut();
    await state.signIn(tuitionHeadLogin, FakeRepository.password);
    await expectLater(repo.saveClubExamPayment(const ClubExamPayment(entryId: 'g1', clubId: 'c1', amount: 0)), throwsA(isA<AppException>()));
    await expectLater(repo.saveClubExamFee('c2', 'x-next', 1), throwsA(isA<AppException>()));
  });
}
