import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

AttendanceEntry _mark(String athlete, int day, AttendanceMark mark) =>
    AttendanceEntry(clubId: 'c1', athleteId: athlete, day: DateTime(2026, 12, day), mark: mark);

BeltExamEntry _candidate(String id, [String exam = 'e1', String? athlete]) =>
    BeltExamEntry(id: id, examId: exam, clubId: 'c1', athleteId: athlete, fullName: 'Võ sinh $id', birthYear: 2014, targetBelt: 'Đai vàng');

void main() {
  // 1 December 2026 is a Tuesday: Monday / Wednesday / Friday sessions up to the 9th are the 2nd, 4th, 7th and 9th.
  final today = DateTime(2026, 12, 9, 15);
  final slots = [TrainingSlot(days: const [1, 3, 5], start: 17 * 60 + 30, end: 19 * 60)];
  final marks = [
    _mark('a1', 2, AttendanceMark.present),
    _mark('a1', 4, AttendanceMark.excused),
    _mark('a1', 9, AttendanceMark.present),
    _mark('a2', 7, AttendanceMark.present),
  ];
  final dec = DateTime(2026, 12);

  test('belt exam fees: the club\'s own fee, a reduced one, none, and what was paid', () {
    final book = ClubBook(clubId: 'c1', today: today, examFees: const {'e1': 150000}, examPayments: [
      const ClubExamPayment(entryId: 'reduced', clubId: 'c1', amount: 75000),
      const ClubExamPayment(entryId: 'free', clubId: 'c1', amount: 0),
      ClubExamPayment.fromJson(const {'entry_id': 'paid', 'club_id': 'c1', 'amount': 120000, 'paid_on': '2026-12-08'}),
    ]);
    int fee(String id, [String exam = 'e1']) => book.examFeeOf(_candidate(id, exam));
    expect([fee('full'), fee('reduced'), fee('free'), fee('paid'), fee('full', 'no fee yet')], [150000, 75000, 0, 120000, 0]);
    bool owes(String id, [String exam = 'e1']) => book.owesExamFee(_candidate(id, exam));
    expect([owes('full'), owes('reduced'), owes('free'), owes('paid'), owes('full', 'no fee yet')], [true, true, false, false, false]);
    expect(book.examPaidOn(_candidate('paid')), DateTime(2026, 12, 8));
    expect(book.examPayments['paid']!.toJson(), {'entry_id': 'paid', 'club_id': 'c1', 'amount': 120000, 'paid_on': '2026-12-08'});
    // a mark set on the attendance sheet copies the book: the fees stay
    expect(book.withMark('a1', today, AttendanceMark.present).examFeeOf(_candidate('reduced')), 75000);
  });

  group('attendance', () {
    test('sheet days follow the schedule, plus days with marks', () {
      final book = ClubBook(clubId: 'c1', slots: slots, marks: marks, today: today);
      expect(book.sheetDays(dec).map((d) => d.day), [2, 4, 7, 9, 11, 14, 16, 18, 21, 23, 25, 28, 30]);
      final extra = book.withMark('a1', DateTime(2026, 12, 8), AttendanceMark.present);
      expect(extra.sheetDays(dec), contains(DateTime(2026, 12, 8)));
      expect(book.sheetDays(dec, extra: [DateTime(2026, 12, 13), DateTime(2027, 1, 2)]), contains(DateTime(2026, 12, 13)));
      expect(book.sheetDays(dec, extra: [DateTime(2027, 1, 2)]).length, 13);
    });

    test('blank is absent without leave; days before the first mark do not count', () {
      final book = ClubBook(clubId: 'c1', slots: slots, marks: marks, today: today);
      final a1 = book.summary('a1', dec);
      expect([a1.sessions, a1.present, a1.excused, a1.unexcused, a1.charged], [4, 2, 1, 1, 3]);
      final a2 = book.summary('a2', dec);
      expect([a2.sessions, a2.present, a2.unexcused], [2, 1, 1]);
      // never marked, no start month: not started yet
      expect(book.summary('a3', dec).sessions, 0);
      expect(book.canMark(DateTime(2026, 12, 11)), isFalse);
      expect(book.canMark(DateTime(2026, 12, 9)), isTrue);
    });

    test('off days and the student months are left out', () {
      final off = ClubBook(clubId: 'c1', slots: slots, marks: marks, offDays: [DateTime(2026, 12, 7)], today: today);
      final a1 = off.summary('a1', dec);
      expect([a1.sessions, a1.present, a1.excused, a1.unexcused], [3, 2, 1, 0]);
      expect(off.canMark(DateTime(2026, 12, 7)), isFalse);

      final term = ClubBook(
        clubId: 'c1',
        slots: slots,
        marks: marks,
        terms: [StudentTerm(athleteId: 'a3', clubId: 'c1', startMonth: dec), StudentTerm(athleteId: 'a1', clubId: 'c1', stopMonth: DateTime(2026, 11))],
        today: today,
      );
      expect(term.summary('a3', dec).unexcused, 4);
      expect(term.summary('a1', dec).sessions, 0);
      expect(term.endOf('a1'), DateTime(2026, 11, 30));
      expect(term.enrolledOn('a3', DateTime(2026, 11, 30)), isFalse);
    });

    test('a tap cycles blank → v → x → blank', () {
      expect(AttendanceMark.next(null), AttendanceMark.present);
      expect(AttendanceMark.next(AttendanceMark.present), AttendanceMark.excused);
      expect(AttendanceMark.next(AttendanceMark.excused), isNull);
      final book = ClubBook(clubId: 'c1', marks: marks, today: today).withMark('a1', DateTime(2026, 12, 2), null);
      expect(book.markOf('a1', DateTime(2026, 12, 2)), isNull);
      expect(book.markOf('a1', DateTime(2026, 12, 9)), AttendanceMark.present);
    });
  });

  group('tuition collected with a belt exam fee', () {
    final rate = TuitionRate(clubId: 'c1', fromMonth: DateTime(2026, 10), mode: TuitionMode.month, amount: 300000);
    TuitionPayment pay(DateTime from, int months, {DateTime? on, String? note}) =>
        TuitionPayment(clubId: 'c1', athleteId: 'a1', fromMonth: from, months: months, amount: 300000 * months, paidOn: on ?? today, note: note);
    ClubBook book({List<TuitionPayment> payments = const [], List<TuitionRate>? rates, List<ClubExamPayment> exam = const [], StudentTerm? term}) =>
        ClubBook(
          clubId: 'c1',
          today: today,
          slots: slots,
          marks: marks,
          rates: rates ?? [rate],
          payments: payments,
          examPayments: exam,
          terms: [term ?? StudentTerm(athleteId: 'a1', clubId: 'c1', startMonth: DateTime(2026, 10))],
        );

    test('the months owed, and next month ahead', () {
      final b = book(payments: [pay(DateTime(2026, 11), 1)]);
      expect(b.dueMonths('a1'), [DateTime(2026, 10), dec]);
      expect(b.payableAhead('a1'), DateTime(2027, 1));
      // all paid up to January: nothing left to add
      final ahead = book(payments: [pay(DateTime(2026, 10), 3), pay(DateTime(2027, 1), 1)]);
      expect(ahead.dueMonths('a1'), isEmpty);
      expect(ahead.payableAhead('a1'), isNull);
      // leaving at the end of this month, or no rate yet
      expect(book(term: StudentTerm(athleteId: 'a1', clubId: 'c1', startMonth: dec, stopMonth: dec)).payableAhead('a1'), isNull);
      expect(book(rates: const []).dueMonths('a1'), isEmpty);
      expect(book(rates: const []).payableAhead('a1'), isNull);
    });

    test('a per-day rate waits for the end of the running month', () {
      final b = book(
        rates: [TuitionRate(clubId: 'c1', fromMonth: DateTime(2026, 10), mode: TuitionMode.day, amount: 25000)],
        term: StudentTerm(athleteId: 'a1', clubId: 'c1', startMonth: dec),
      );
      expect(b.owedMonths('a1'), [dec]);
      expect(b.dueMonths('a1'), isEmpty);
      expect(b.payableAhead('a1'), isNull);
      final later = ClubBook(
          clubId: 'c1', today: DateTime(2027, 1, 2), slots: slots, marks: marks, rates: b.rates, terms: [b.terms['a1']!]);
      expect(later.dueMonths('a1'), [dec]);
    });

    test('recorded month by month; a discount is shared out and nothing is lost', () {
      final b = book();
      final months = [DateTime(2026, 10), DateTime(2026, 11), dec];
      List<int> shared(int amount) => [for (final p in b.monthlyPayments('a1', months, amount)) p.amount];
      expect(b.chargesOf('a1', months), 900000);
      expect(shared(900000), [300000, 300000, 300000]);
      expect(shared(800000), [266666, 266666, 266668]);
      final first = b.monthlyPayments('a1', months, 900000, note: 'x').first;
      expect((first.fromMonth, first.months, first.paidOn, first.note, first.clubId), (DateTime(2026, 10), 1, DateTime(2026, 12, 9), 'x', 'c1'));
      expect(first.toJson().containsKey('id'), isFalse);
    });

    test('found again by its note and day', () {
      const note = '$kPaidWithExamNote 15/12/2026';
      final day = DateTime(2026, 12, 8);
      final b = book(
        exam: [ClubExamPayment(entryId: 'x', clubId: 'c1', amount: 150000, paidOn: day)],
        payments: [
          pay(dec, 1, on: day, note: note),
          pay(DateTime(2026, 11), 1, on: day, note: note),
          pay(DateTime(2026, 10), 1, on: day),
          pay(DateTime(2027, 1), 1, note: note),
        ],
      );
      expect([for (final p in b.paidWithExam(_candidate('x', 'e1', 'a1'))) p.fromMonth], [DateTime(2026, 11), dec]);
      expect(b.paidWithExam(_candidate('x')), isEmpty); // no profile
      expect(b.paidWithExam(_candidate('not paid', 'e1', 'a1')), isEmpty);
    });
  });

  group('tuition', () {
    final monthly = TuitionRate(clubId: 'c1', fromMonth: DateTime(2026, 10), mode: TuitionMode.month, amount: 300000);

    test('monthly rate from the start month; payments settle the months they cover', () {
      final book = ClubBook(
        clubId: 'c1',
        slots: slots,
        marks: marks,
        terms: [StudentTerm(athleteId: 'a1', clubId: 'c1', startMonth: DateTime(2026, 11))],
        rates: [monthly],
        payments: [
          TuitionPayment(clubId: 'c1', athleteId: 'a1', fromMonth: DateTime(2026, 11), months: 1, amount: 300000, paidOn: today),
          // three months with a discount: still settled
          TuitionPayment(clubId: 'c1', athleteId: 'a3', fromMonth: DateTime(2026, 10), months: 3, amount: 800000, paidOn: today),
        ],
        today: today,
      );
      expect(book.chargeOf('a1', DateTime(2026, 10)), isNull);
      expect(book.stateOf('a1', DateTime(2026, 11)), TuitionMonthState.paid);
      expect(book.stateOf('a1', dec), TuitionMonthState.owed);
      expect(book.debtOf('a1'), 300000);
      expect([book.dueTotal('a1'), book.paidTotal('a1')], [600000, 300000]);
      expect(book.nextUnpaidMonth('a1'), dec);

      // no mark and no start month: charged from the first rate
      expect(book.chargeStart('a3'), DateTime(2026, 10));
      expect(book.debtOf('a3'), 0);
      expect(book.stateOf('a3', DateTime(2027, 1)), TuitionMonthState.upcoming);
      expect(book.nextUnpaidMonth('a3'), DateTime(2027, 1));
      expect(book.suggestedAmount('a3', DateTime(2027, 1), 3), 900000);

      // a2's first mark is in December
      expect(book.owedMonths('a2'), [dec]);
    });

    test('per-day rate: present and absent without leave are charged', () {
      final book = ClubBook(
        clubId: 'c1',
        slots: slots,
        marks: marks,
        rates: [monthly, TuitionRate(clubId: 'c1', fromMonth: dec, mode: TuitionMode.day, amount: 50000)],
        today: today,
      );
      expect(book.rateFor(DateTime(2026, 11))!.mode, TuitionMode.month);
      expect(book.currentRate!.label, '50.000 đ/buổi');
      expect(book.chargeOf('a1', dec), 150000);
      expect(book.chargeOf('a1', DateTime(2027, 1)), isNull);
      expect(book.suggestedAmount('a1', dec, 1), 150000);
    });

    test('stop month ends the charges', () {
      final book = ClubBook(
        clubId: 'c1',
        rates: [monthly],
        terms: [StudentTerm(athleteId: 'a3', clubId: 'c1', stopMonth: DateTime(2026, 11))],
        today: today,
      );
      expect(book.owedMonths('a3'), [DateTime(2026, 10), DateTime(2026, 11)]);
      expect(book.stateOf('a3', dec), TuitionMonthState.none);
    });

    test('rows read from the server', () {
      final p = TuitionPayment.fromJson({
        'id': 'p1',
        'club_id': 'c1',
        'athlete_id': 'a1',
        'from_month': '2026-12-01',
        'months': 6,
        'amount': 1500000,
        'paid_on': '2026-12-09',
        'note': null,
      });
      expect(p.periodLabel, '12/2026 – 05/2027');
      expect(p.covers(DateTime(2027, 5, 31)), isTrue);
      expect(p.covers(DateTime(2027, 6)), isFalse);
      expect(p.toJson()['from_month'], '2026-12-01');
      final e = AttendanceEntry.fromJson({'club_id': 'c1', 'athlete_id': 'a1', 'day': '2026-12-02', 'mark': 'x'});
      expect([e.day, e.mark], [DateTime(2026, 12, 2), AttendanceMark.excused]);
      expect(StudentTerm.fromJson({'athlete_id': 'a1', 'club_id': 'c1', 'start_month': '2026-11-01', 'stop_month': null}).toJson(),
          {'athlete_id': 'a1', 'club_id': 'c1', 'start_month': '2026-11-01', 'stop_month': null});
      expect(TuitionRate.fromJson({'club_id': 'c1', 'from_month': '2026-12-01', 'mode': 'day', 'amount': 40000}).mode, TuitionMode.day);
    });
  });
}
