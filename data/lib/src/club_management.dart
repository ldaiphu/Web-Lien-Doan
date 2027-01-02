/// "Quản lý" of a VIP club (brief "điều chỉnh lần 3", 2026-12-09): attendance by the training
/// schedule and tuition by month or by training day. Rows come from the server as they are;
/// every count and amount is computed here by [ClubBook].
library;

import 'package:data/src/contact_models.dart';
import 'package:data/src/export.dart';
import 'package:data/src/federation_models.dart';
import 'package:data/src/models.dart';
import 'package:data/src/payment.dart';

DateTime _day(Object? v) {
  final d = DateTime.parse(v as String);
  return DateTime(d.year, d.month, d.day);
}

DateTime? _dayOrNull(Object? v) => v == null ? null : _day(v);

/// Midnight of [d] (local).
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// First day of [d]'s month.
DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

/// First day of the month [n] months after [month] (negative: before).
DateTime addMonths(DateTime month, int n) => DateTime(month.year, month.month + n);

/// Whole months from [a] to [b] (both first days of a month).
int monthsBetween(DateTime a, DateTime b) => (b.year - a.year) * 12 + b.month - a.month;

/// "12/2026".
String monthLabel(DateTime month) => '${month.month.toString().padLeft(2, '0')}/${month.year}';

/// VIP plans, sold for the months of [kVipMonths] at the prices of `WebPrices`.
/// Only [album] may add photos to "Kho ảnh" (SQL can_add_club_photo).
enum VipPlan {
  basic(1, 'Gói 1', 'Điểm danh, học phí, lệ phí thi đai'),
  album(2, 'Gói 2', 'Mọi tính năng, có cả kho ảnh');

  /// `club_vip.plan`.
  final int id;
  final String label;
  final String includes;

  const VipPlan(this.id, this.label, this.includes);

  static VipPlan of(Object? id) => id == album.id ? album : basic;
}

/// Months a VIP plan is sold for.
const kVipMonths = [1, 6, 12];

/// Plan and end of a Trưởng CLB account's VIP period, granted by a master.
class ClubVip {
  final String userId;
  final DateTime expiresAt;
  final VipPlan plan;

  const ClubVip({required this.userId, required this.expiresAt, this.plan = VipPlan.basic});

  factory ClubVip.fromJson(Map<String, dynamic> j) =>
      ClubVip(userId: j['user_id'] as String, expiresAt: DateTime.parse(j['expires_at'] as String), plan: VipPlan.of(j['plan']));

  bool get active => expiresAt.isAfter(DateTime.now());
}

/// Mark of one student on one training day; no mark means absent without leave.
enum AttendanceMark {
  present('v', 'Có mặt'),
  excused('x', 'Vắng có phép');

  final String code;
  final String label;

  const AttendanceMark(this.code, this.label);

  static AttendanceMark? parse(Object? v) {
    for (final m in values) {
      if (m.code == v) return m;
    }
    return null;
  }

  /// Next mark when a cell is tapped: blank → v → x → blank.
  static AttendanceMark? next(AttendanceMark? m) => switch (m) {
        null => present,
        present => excused,
        excused => null,
      };
}

class AttendanceEntry {
  final String clubId;
  final String athleteId;
  final DateTime day;
  final AttendanceMark mark;

  const AttendanceEntry({required this.clubId, required this.athleteId, required this.day, required this.mark});

  factory AttendanceEntry.fromJson(Map<String, dynamic> j) => AttendanceEntry(
        clubId: j['club_id'] as String,
        athleteId: j['athlete_id'] as String,
        day: _day(j['day']),
        mark: AttendanceMark.parse(j['mark']) ?? AttendanceMark.present,
      );

  Map<String, dynamic> toJson() => {'club_id': clubId, 'athlete_id': athleteId, 'day': toSqlDate(day), 'mark': mark.code};
}

/// How a club charges tuition.
enum TuitionMode {
  month('month', 'Theo tháng', 'đ/tháng'),
  day('day', 'Theo buổi tập', 'đ/buổi');

  final String value;
  final String label;
  final String unit;

  const TuitionMode(this.value, this.label, this.unit);

  static TuitionMode parse(Object? v) => v == 'day' ? day : month;
}

/// Tuition of a club from [fromMonth] on (until the next rate).
class TuitionRate {
  final String clubId;
  final DateTime fromMonth;
  final TuitionMode mode;
  final int amount;

  TuitionRate({required this.clubId, required DateTime fromMonth, required this.mode, required this.amount})
      : fromMonth = monthOf(fromMonth);

  factory TuitionRate.fromJson(Map<String, dynamic> j) => TuitionRate(
        clubId: j['club_id'] as String,
        fromMonth: _day(j['from_month']),
        mode: TuitionMode.parse(j['mode']),
        amount: (j['amount'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {'club_id': clubId, 'from_month': toSqlDate(fromMonth), 'mode': mode.value, 'amount': amount};

  /// "300.000 đ/tháng".
  String get label => '${groupThousands(amount)} ${mode.unit}';
}

/// Months a student trains in, set by the Trưởng CLB. Null [startMonth]: from the first
/// attendance mark; null [stopMonth]: still training.
class StudentTerm {
  final String athleteId;
  final String clubId;
  final DateTime? startMonth;

  /// Last month of training (inclusive).
  final DateTime? stopMonth;

  const StudentTerm({required this.athleteId, required this.clubId, this.startMonth, this.stopMonth});

  factory StudentTerm.fromJson(Map<String, dynamic> j) => StudentTerm(
        athleteId: j['athlete_id'] as String,
        clubId: j['club_id'] as String,
        startMonth: _dayOrNull(j['start_month']),
        stopMonth: _dayOrNull(j['stop_month']),
      );

  Map<String, dynamic> toJson() => {
        'athlete_id': athleteId,
        'club_id': clubId,
        'start_month': startMonth == null ? null : toSqlDate(monthOf(startMonth!)),
        'stop_month': stopMonth == null ? null : toSqlDate(monthOf(stopMonth!)),
      };

  bool get isEmpty => startMonth == null && stopMonth == null;
}

/// Payments cover 1, 3 or 6 months.
const List<int> kTuitionPaymentMonths = [1, 3, 6];

/// Money received for [months] months from [fromMonth]: the amount actually paid (a discount
/// for 3 or 6 months is already in it).
class TuitionPayment {
  final String? id;
  final String clubId;
  final String athleteId;
  final DateTime fromMonth;
  final int months;
  final int amount;
  final DateTime paidOn;
  final String? note;

  TuitionPayment({
    this.id,
    required this.clubId,
    required this.athleteId,
    required DateTime fromMonth,
    required this.months,
    required this.amount,
    required DateTime paidOn,
    this.note,
  })  : fromMonth = monthOf(fromMonth),
        paidOn = dayOf(paidOn);

  factory TuitionPayment.fromJson(Map<String, dynamic> j) => TuitionPayment(
        id: j['id'] as String?,
        clubId: j['club_id'] as String,
        athleteId: j['athlete_id'] as String,
        fromMonth: _day(j['from_month']),
        months: (j['months'] as num).toInt(),
        amount: (j['amount'] as num).toInt(),
        paidOn: _day(j['paid_on']),
        note: j['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': ?id,
        'club_id': clubId,
        'athlete_id': athleteId,
        'from_month': toSqlDate(fromMonth),
        'months': months,
        'amount': amount,
        'paid_on': toSqlDate(paidOn),
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
      };

  /// Last month covered.
  DateTime get toMonth => addMonths(fromMonth, months - 1);

  bool covers(DateTime month) {
    final m = monthOf(month);
    return !m.isBefore(fromMonth) && !m.isAfter(toMonth);
  }

  /// "12/2026" or "12/2026 – 02/2027".
  String get periodLabel => months == 1 ? monthLabel(fromMonth) : '${monthLabel(fromMonth)} – ${monthLabel(toMonth)}';
}

/// Starts the note of a tuition payment that came in the same transfer as a belt exam fee.
const kPaidWithExamNote = 'Đóng cùng lệ phí thi thăng đai';

/// A belt exam candidate who owes their club another amount than its fee for the exam (reduced, 0: free),
/// or has paid: [amount] is then what was received.
class ClubExamPayment {
  final String entryId;
  final String clubId;
  final int amount;
  final DateTime? paidOn;

  const ClubExamPayment({required this.entryId, required this.clubId, required this.amount, this.paidOn});

  factory ClubExamPayment.fromJson(Map<String, dynamic> j) => ClubExamPayment(
        entryId: j['entry_id'] as String,
        clubId: j['club_id'] as String,
        amount: (j['amount'] as num).toInt(),
        paidOn: _dayOrNull(j['paid_on']),
      );

  Map<String, dynamic> toJson() => {
        'entry_id': entryId,
        'club_id': clubId,
        'amount': amount,
        'paid_on': paidOn == null ? null : toSqlDate(paidOn!),
      };
}

/// Attendance of one student in one month (days up to today that count for them).
class AttendanceSummary {
  final int sessions;
  final int present;
  final int excused;

  const AttendanceSummary({required this.sessions, required this.present, required this.excused});

  /// Training days with no mark: absent without leave.
  int get unexcused => sessions - present - excused;

  /// Days charged by a per-day tuition: present and absent without leave.
  int get charged => present + unexcused;
}

/// What a cell of the tuition year table shows.
enum TuitionMonthState {
  /// Outside the student's months or before the club's first rate.
  none,

  /// Charged, not covered by a payment, and not in the future.
  owed,

  /// Covered by a payment.
  paid,

  /// Future month not paid yet.
  upcoming,
}

/// Everything "Quản lý" shows for one club, computed from its rows. [today] is the club's date
/// (tests pass a fixed one).
class ClubBook {
  final String clubId;
  final List<TrainingSlot> slots;
  final List<AttendanceEntry> marks;
  final Set<DateTime> offDays;
  final Map<String, StudentTerm> terms;

  /// Oldest first.
  final List<TuitionRate> rates;
  final List<TuitionPayment> payments;

  /// Where tuition is transferred to, null until the club gives it.
  final PaymentAccount? account;

  /// What the club collects from each of its candidates, by belt exam id (the fee it pays the federation is
  /// [BeltExam.entryFee]), and by entry id those with another amount or a payment.
  final Map<String, int> examFees;
  final Map<String, ClubExamPayment> examPayments;
  final DateTime today;

  final Map<String, Map<DateTime, AttendanceMark>> _byAthlete = {};
  final Map<String, DateTime> _firstMark = {};
  final Set<DateTime> _markedDays = {};

  ClubBook({
    required this.clubId,
    this.slots = const [],
    this.marks = const [],
    Iterable<DateTime> offDays = const [],
    Iterable<StudentTerm> terms = const [],
    Iterable<TuitionRate> rates = const [],
    this.payments = const [],
    this.account,
    this.examFees = const {},
    Iterable<ClubExamPayment> examPayments = const [],
    DateTime? today,
  })  : offDays = {for (final d in offDays) dayOf(d)},
        examPayments = {for (final p in examPayments) p.entryId: p},
        terms = {for (final t in terms) t.athleteId: t},
        rates = [...rates]..sort((a, b) => a.fromMonth.compareTo(b.fromMonth)),
        today = dayOf(today ?? DateTime.now()) {
    for (final m in marks) {
      _byAthlete.putIfAbsent(m.athleteId, () => {})[m.day] = m.mark;
      _markedDays.add(m.day);
      final first = _firstMark[m.athleteId];
      if (first == null || m.day.isBefore(first)) _firstMark[m.athleteId] = m.day;
    }
  }

  DateTime get currentMonth => monthOf(today);

  /// Copy with other rows (after a change), keeping the date.
  ClubBook copyWith({
    List<TrainingSlot>? slots,
    List<AttendanceEntry>? marks,
    Iterable<DateTime>? offDays,
    Iterable<StudentTerm>? terms,
    Iterable<TuitionRate>? rates,
    List<TuitionPayment>? payments,
  }) =>
      ClubBook(
        clubId: clubId,
        slots: slots ?? this.slots,
        marks: marks ?? this.marks,
        offDays: offDays ?? this.offDays,
        terms: terms ?? this.terms.values,
        rates: rates ?? this.rates,
        payments: payments ?? this.payments,
        account: account,
        examFees: examFees,
        examPayments: examPayments.values,
        today: today,
      );

  /// What [e] pays the club: 0 when free, and while the club has set no fee for the exam.
  int examFeeOf(BeltExamEntry e) => examPayments[e.id]?.amount ?? examFees[e.examId] ?? 0;
  DateTime? examPaidOn(BeltExamEntry e) => examPayments[e.id]?.paidOn;
  bool owesExamFee(BeltExamEntry e) => examFeeOf(e) > 0 && examPaidOn(e) == null;

  /// The tuition recorded together with the fee of [e], oldest month first.
  List<TuitionPayment> paidWithExam(BeltExamEntry e) {
    final day = examPaidOn(e);
    if (day == null || e.athleteId == null) return const [];
    return [
      for (final p in paymentsOf(e.athleteId!).reversed)
        if (p.paidOn == day && (p.note?.startsWith(kPaidWithExamNote) ?? false)) p,
    ];
  }

  /// Copy with the marks of [athleteIds] on [day] set ([mark] null: removed).
  ClubBook withMarks(Iterable<String> athleteIds, DateTime day, AttendanceMark? mark) {
    final d = dayOf(day);
    final ids = athleteIds.toSet();
    return copyWith(marks: [
      for (final m in marks)
        if (!(ids.contains(m.athleteId) && m.day == d)) m,
      if (mark != null)
        for (final id in ids) AttendanceEntry(clubId: clubId, athleteId: id, day: d, mark: mark),
    ]);
  }

  ClubBook withMark(String athleteId, DateTime day, AttendanceMark? mark) => withMarks([athleteId], day, mark);

  /// Copy with [day] marked as a club off day or not.
  ClubBook withOffDay(DateTime day, bool off) {
    final d = dayOf(day);
    return copyWith(offDays: off ? {...offDays, d} : {...offDays}..remove(d));
  }

  // ------------------------------------------------------------ attendance

  /// Weekdays of the training schedule (ISO, 1 = Monday).
  Set<int> get trainingWeekdays => {for (final s in slots) ...s.days};

  /// Columns of the attendance sheet for [month]: scheduled weekdays plus any day with a mark,
  /// plus [extra] days added by hand. Off days are kept (shown greyed).
  List<DateTime> sheetDays(DateTime month, {Iterable<DateTime> extra = const []}) {
    final m = monthOf(month);
    final weekdays = trainingWeekdays;
    final days = <DateTime>{
      for (var d = m; d.month == m.month; d = DateTime(d.year, d.month, d.day + 1))
        if (weekdays.contains(d.weekday)) d,
      for (final d in _markedDays)
        if (d.year == m.year && d.month == m.month) d,
      for (final d in extra)
        if (d.year == m.year && d.month == m.month) dayOf(d),
    };
    return days.toList()..sort();
  }

  bool isOff(DateTime day) => offDays.contains(dayOf(day));

  AttendanceMark? markOf(String athleteId, DateTime day) => _byAthlete[athleteId]?[dayOf(day)];

  /// First day that counts for a student: their start month, else their first mark.
  DateTime? startOf(String athleteId) => terms[athleteId]?.startMonth ?? _firstMark[athleteId];

  /// Last day that counts (end of the stop month), null while still training.
  DateTime? endOf(String athleteId) {
    final stop = terms[athleteId]?.stopMonth;
    return stop == null ? null : DateTime(stop.year, stop.month + 1, 0);
  }

  /// Whether [day] is one of [athleteId]'s months (the sheet shows the cell greyed otherwise).
  bool enrolledOn(String athleteId, DateTime day) {
    final d = dayOf(day);
    final start = startOf(athleteId), end = endOf(athleteId);
    if (start != null && d.isBefore(start)) return false;
    return end == null || !d.isAfter(end);
  }

  /// Whether [day] counts for [athleteId]: past or today, not a club off day, within their months.
  /// Before any mark or start month nothing counts (the student has not started yet).
  bool counts(String athleteId, DateTime day) {
    final d = dayOf(day);
    if (d.isAfter(today) || isOff(d) || startOf(athleteId) == null) return false;
    return enrolledOn(athleteId, d);
  }

  /// Whether a mark may be written for [day] (not in the future, not an off day).
  bool canMark(DateTime day) => !dayOf(day).isAfter(today) && !isOff(day);

  /// Whether [athleteId]'s cell on [day] may be changed: [canMark], and within the months set
  /// for the student. Before the first mark the cells stay open: that mark starts the student.
  bool canMarkFor(String athleteId, DateTime day) {
    if (!canMark(day)) return false;
    final d = dayOf(day);
    final start = terms[athleteId]?.startMonth;
    if (start != null && d.isBefore(start)) return false;
    final end = endOf(athleteId);
    return end == null || !d.isAfter(end);
  }

  AttendanceSummary summary(String athleteId, DateTime month) {
    var sessions = 0, present = 0, excused = 0;
    for (final d in sheetDays(month)) {
      if (!counts(athleteId, d)) continue;
      sessions++;
      switch (markOf(athleteId, d)) {
        case AttendanceMark.present:
          present++;
        case AttendanceMark.excused:
          excused++;
        case null:
          break;
      }
    }
    return AttendanceSummary(sessions: sessions, present: present, excused: excused);
  }

  // ------------------------------------------------------------ tuition

  /// Rate in force in [month], null before the first one.
  TuitionRate? rateFor(DateTime month) {
    final m = monthOf(month);
    TuitionRate? found;
    for (final r in rates) {
      if (r.fromMonth.isAfter(m)) break;
      found = r;
    }
    return found;
  }

  TuitionRate? get currentRate => rateFor(currentMonth);

  /// First month charged: the start month, else the month of the first mark, else the first rate.
  DateTime? chargeStart(String athleteId) {
    final start = terms[athleteId]?.startMonth ?? _firstMark[athleteId];
    if (start != null) return monthOf(start);
    return rates.isEmpty ? null : rates.first.fromMonth;
  }

  bool _inTerm(String athleteId, DateTime month) {
    final start = chargeStart(athleteId);
    if (start == null || month.isBefore(start)) return false;
    final stop = terms[athleteId]?.stopMonth;
    return stop == null || !month.isAfter(monthOf(stop));
  }

  /// Tuition of [athleteId] for [month] by the rate: a monthly rate, or the per-day rate times
  /// the days present or absent without leave (up to today). Null when not charged.
  int? chargeOf(String athleteId, DateTime month) {
    final m = monthOf(month);
    final rate = rateFor(m);
    if (rate == null || !_inTerm(athleteId, m)) return null;
    return switch (rate.mode) {
      TuitionMode.month => rate.amount,
      TuitionMode.day => m.isAfter(currentMonth) ? null : rate.amount * summary(athleteId, m).charged,
    };
  }

  List<TuitionPayment> paymentsOf(String athleteId) =>
      [for (final p in payments) if (p.athleteId == athleteId) p]..sort((a, b) => b.fromMonth.compareTo(a.fromMonth));

  bool paid(String athleteId, DateTime month) => payments.any((p) => p.athleteId == athleteId && p.covers(month));

  TuitionMonthState stateOf(String athleteId, DateTime month) {
    final m = monthOf(month);
    if (paid(athleteId, m)) return TuitionMonthState.paid;
    if (rateFor(m) == null || !_inTerm(athleteId, m)) return TuitionMonthState.none;
    if (m.isAfter(currentMonth)) return TuitionMonthState.upcoming;
    return (chargeOf(athleteId, m) ?? 0) > 0 ? TuitionMonthState.owed : TuitionMonthState.none;
  }

  /// Months up to now charged and not covered by a payment, oldest first.
  List<DateTime> owedMonths(String athleteId) {
    final start = chargeStart(athleteId);
    if (start == null) return const [];
    return [
      for (var m = start; !m.isAfter(currentMonth); m = addMonths(m, 1))
        if (stateOf(athleteId, m) == TuitionMonthState.owed) m,
    ];
  }

  /// What [months] cost together by the rate.
  int chargesOf(String athleteId, Iterable<DateTime> months) => months.fold(0, (s, m) => s + (chargeOf(athleteId, m) ?? 0));

  /// Unpaid tuition up to this month. A month covered by a payment is settled by it.
  int debtOf(String athleteId) => chargesOf(athleteId, owedMonths(athleteId));

  /// Months of tuition to collect along with another fee: those owed, without the running month of a per-day
  /// rate, whose price is known once it is over.
  List<DateTime> dueMonths(String athleteId) => [
        for (final m in owedMonths(athleteId))
          if (m.isBefore(currentMonth) || rateFor(m)!.mode == TuitionMode.month) m,
      ];

  /// Next month, when it can be paid ahead: a monthly rate, not paid yet.
  DateTime? payableAhead(String athleteId) {
    final next = addMonths(currentMonth, 1);
    return !paid(athleteId, next) && (chargeOf(athleteId, next) ?? 0) > 0 ? next : null;
  }

  /// [amount] received today for [months] of tuition, as one payment a month: shared by what each month costs
  /// (a discount lowers them all), the last one taking what the rounding leaves.
  List<TuitionPayment> monthlyPayments(String athleteId, List<DateTime> months, int amount, {String? note}) {
    final total = chargesOf(athleteId, months);
    final payments = <TuitionPayment>[];
    var left = amount;
    for (final m in months) {
      final part = m == months.last ? left : amount * (chargeOf(athleteId, m) ?? 0) ~/ total;
      left -= part;
      payments.add(TuitionPayment(clubId: clubId, athleteId: athleteId, fromMonth: m, months: 1, amount: part, paidOn: today, note: note));
    }
    return payments;
  }

  int paidTotal(String athleteId) => paymentsOf(athleteId).fold(0, (s, p) => s + p.amount);

  /// What the student has to pay so far: what was paid (for the months it covers) plus the
  /// unpaid months. "Còn nợ" = this − [paidTotal] = [debtOf].
  int dueTotal(String athleteId) => paidTotal(athleteId) + debtOf(athleteId);

  /// First month from now on (or an earlier unpaid one) not covered yet: the default of a new payment.
  DateTime nextUnpaidMonth(String athleteId) {
    final owed = owedMonths(athleteId);
    if (owed.isNotEmpty) return owed.first;
    var m = currentMonth;
    while (paid(athleteId, m)) {
      m = addMonths(m, 1);
    }
    return m;
  }

  /// Suggested amount for [months] months from [from]: the charges known by the rate.
  int? suggestedAmount(String athleteId, DateTime from, int months) {
    var total = 0;
    var known = false;
    for (var i = 0; i < months; i++) {
      final m = addMonths(monthOf(from), i);
      final rate = rateFor(m) ?? currentRate;
      if (rate == null) continue;
      if (rate.mode == TuitionMode.month) {
        total += rate.amount;
        known = true;
      } else if (!m.isAfter(currentMonth)) {
        total += chargeOf(athleteId, m) ?? 0;
        known = true;
      }
    }
    return known ? total : null;
  }
}
