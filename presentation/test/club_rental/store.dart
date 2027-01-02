import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:presentation/screen/verify/certificate_page.dart' show VerifyingUnit;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart' show compareVi;

import '../club_photos_demo.dart';
import '../fake_repository.dart';
import 'tournaments_demo.dart';

const kProductName = 'Võ Đường Số';
const kOwnerLogin = 'chu.clb';
const kSampleCertificate = 'VDS2026A';
const kSampleRevoked = 'VDS2026B';

/// Made-up codes to try the look-up with; the cards are of the tournaments in [demoRepository].
const kSampleCodes = [
  ('Giấy hợp lệ', kSampleCertificate),
  ('Giấy đã thu hồi', kSampleRevoked),
  ('Thẻ hợp lệ', 'TD1001'),
  ('Thẻ chưa đóng lệ phí', 'HLV2001'),
];
const kDemoAccount = PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');

/// Plans by number of students. The prices to start from are only examples; the operator changes them ([RentalPrices]).
enum Plan {
  small('Gói Nhỏ', 'NHO', 50, 99000),
  medium('Gói Vừa', 'VUA', 150, 199000),
  large('Gói Lớn', 'LON', null, 349000);

  final String label;
  final String code;
  final int? maxStudents;
  final int monthly;

  const Plan(this.label, this.code, this.maxStudents, this.monthly);

  String get limit => maxStudents == null ? 'Không giới hạn võ sinh' : 'Đến $maxStudents võ sinh';

  bool holds(int students) => maxStudents == null || students <= maxStudents!;

  /// The smallest plan with room for [students].
  static Plan fitting(int students) => values.firstWhere((p) => p.holds(students));
}

const kTerms = [1, 6, 12];

/// The operator's price list: the plans, and what running one tournament costs by its number of athletes.
class RentalPrices {
  /// Whether clubs may buy by themselves.
  final bool plansOpen;
  final bool tournamentsOpen;
  final Map<Plan, int> monthly;

  /// Percent off for paying 6 or 12 months at once.
  final Map<int, int> discounts;

  /// The first fee up to the first limit, the second up to the second one, the third above it.
  final List<int> limits;
  final List<int> fees;

  const RentalPrices({this.plansOpen = true, this.tournamentsOpen = true, required this.monthly, required this.discounts, required this.limits, required this.fees});

  static final standard = RentalPrices(
    monthly: {for (final p in Plan.values) p: p.monthly},
    discounts: const {6: 10, 12: 20},
    limits: const [100, 300],
    fees: const [200000, 500000, 1000000],
  );

  RentalPrices copyWith({bool? plansOpen, bool? tournamentsOpen}) => RentalPrices(
        plansOpen: plansOpen ?? this.plansOpen,
        tournamentsOpen: tournamentsOpen ?? this.tournamentsOpen,
        monthly: monthly,
        discounts: discounts,
        limits: limits,
        fees: fees,
      );

  int discountOf(int months) => discounts[months] ?? 0;
  int price(Plan plan, int months) => monthly[plan]! * months * (100 - discountOf(months)) ~/ 100;
  List<String> get tiers => ['Đến ${limits[0]} VĐV', '${limits[0] + 1} đến ${limits[1]} VĐV', 'Trên ${limits[1]} VĐV'];
}

/// What is left to pay for a larger plan until the one in use ends: [next] for the new plan, less
/// [credit], the part of the old one already paid and not used. [due] = [next] - [credit].
typedef Upgrade = ({Plan plan, int next, int credit, int due});

/// What a club pays for: a plan, a larger plan for the time left ([upgrade]), or ([plan] null) one
/// tournament. It keeps the price it was sent with.
class Order {
  final Plan? plan;

  /// Months added; none for an upgrade.
  final int months;
  final String label;
  final int amount;
  final DateTime at;

  const Order.tournament(this.label, this.amount, this.at)
      : plan = null,
        months = 0;

  Order.upgrade(Upgrade u, this.at)
      : plan = u.plan,
        months = 0,
        label = 'Nâng lên ${u.plan.label}',
        amount = u.due;

  bool get upgrade => plan != null && months == 0;

  Order.plan(Plan this.plan, this.months, this.at, {RentalPrices? prices})
      : label = '${plan.label} · $months tháng',
        amount = (prices ?? RentalPrices.standard).price(plan, months);
}

/// The same day [months] later, or the last day of a shorter month, until midnight.
DateTime _monthsAfter(DateTime from, int months) {
  final last = DateTime(from.year, from.month + months + 1, 0).day;
  return DateTime(from.year, from.month + months, min(from.day, last), 23, 59);
}

/// A time paid for: what an upgrade counts with.
class PaidTerm {
  final Plan plan;
  final int months;

  /// For the whole term, in the price of [plan].
  final int paid;
  final DateTime from;
  final DateTime to;

  const PaidTerm({required this.plan, required this.months, required this.paid, required this.from, required this.to});

  PaidTerm.of(Order o, this.from)
      : plan = o.plan!,
        months = o.months,
        paid = o.amount,
        to = _monthsAfter(from, o.months);

  /// The part of the term still to come, from 0 to 1.
  double get left {
    final today = dayOf(DateTime.now()), start = dayOf(from), end = dayOf(to);
    final total = end.difference(start).inDays, rest = end.difference(today.isAfter(start) ? today : start).inDays;
    return total <= 0 ? 0 : (rest / total).clamp(0, 1).toDouble();
  }
}

/// An account that rents the service. Its plan covers all its clubs: [students] is their total.
class RentalClub {
  final String id;
  String name;
  final String owner;
  final String place;
  int students;
  Order? pending;

  /// The try-out, until the first payment.
  DateTime? trialEnds;

  /// The terms paid for, one after the other.
  final List<PaidTerm> terms;

  /// Demo switch: shows what an account expired then sees.
  DateTime? shownExpired;

  RentalClub({
    required this.id,
    required this.name,
    required this.owner,
    required this.place,
    required this.students,
    this.trialEnds,
    List<PaidTerm> terms = const [],
    this.pending,
  }) : terms = [...terms];

  bool get trial => terms.isEmpty;

  /// The plan in force today; the last one once it ended.
  Plan get plan {
    final now = DateTime.now();
    return (terms.where((t) => t.to.isAfter(now)).firstOrNull ?? terms.lastOrNull)?.plan ?? Plan.small;
  }

  DateTime get expires => shownExpired ?? terms.lastOrNull?.to ?? trialEnds!;
  bool get expired => !expires.isAfter(DateTime.now());
  int get daysLeft => dayOf(expires).difference(dayOf(DateTime.now())).inDays;

  bool get over => !plan.holds(students);

  /// From 80% of the plan's students on.
  bool get nearlyFull => !over && plan.maxStudents != null && students * 10 >= plan.maxStudents! * 8;

  /// A paid plan runs and a larger one exists. During the try-out nothing was paid that could be taken off.
  bool get canUpgrade => !trial && !expired && plan != Plan.values.last;

  /// The larger plan an upgrade starts from: the one with room for everyone, or the next one.
  Plan get nextPlan => Plan.values[max(Plan.fitting(students).index, min(plan.index + 1, Plan.values.length - 1))];

  /// What changing to [to] costs: the same months at the new plan's price, for the days left only.
  Upgrade upgradeTo(Plan to, RentalPrices prices) {
    int thousands(double v) => (v / 1000).round() * 1000;
    var next = 0.0, credit = 0.0;
    for (final t in terms.where((t) => t.plan.index < to.index)) {
      next += prices.price(to, t.months) * t.left;
      credit += t.paid * t.left;
    }
    final due = max(0, thousands(next - credit)), price = max(due, thousands(next));
    return (plan: to, next: price, credit: price - due, due: due);
  }
}

typedef Receipt = ({String club, Order order, DateTime confirmed});

/// A candidate's exam fee: [amount] only when it is not the exam's own (reduced, free, or what was paid).
typedef ExamFee = ({int? amount, DateTime? paidOn});

/// The rental side of the demo: clubs, plans and payments, in memory only.
class RentalStore extends ChangeNotifier {
  late final List<RentalClub> clubs;
  final receipts = <Receipt>[];

  RentalStore() {
    DateTime d(int days) => dayOf(DateTime.now()).add(Duration(days: days, hours: 23, minutes: 59));
    List<PaidTerm> paid(Plan plan, int months, int day) => [PaidTerm.of(Order.plan(plan, months, d(day)), dayOf(d(day)))];
    clubs = [
      RentalClub(id: 'c1', name: 'Võ đường Mẫu', owner: 'Trần Văn Mẫu', place: 'Tỉnh A', students: 0, terms: paid(Plan.small, 6, -91)),
      RentalClub(id: 'r2', name: 'CLB Karate Mẫu Hai', owner: 'Lê Thị Mẫu', place: 'Tỉnh B', students: 96, terms: paid(Plan.medium, 6, -38)),
      RentalClub(id: 'r3', name: 'CLB Karate Mẫu Ba', owner: 'Phạm Văn Mẫu', place: 'Tỉnh C', students: 41, terms: paid(Plan.small, 1, -25),
          pending: Order.plan(Plan.small, 6, DateTime.now().subtract(const Duration(hours: 3)))),
      RentalClub(id: 'r4', name: 'CLB Karate Mẫu Bốn', owner: 'Hoàng Thị Mẫu', place: 'Tỉnh A', students: 212, terms: paid(Plan.large, 12, -64)),
      RentalClub(id: 'r5', name: 'CLB Karate Mẫu Năm', owner: 'Võ Văn Mẫu', place: 'Tỉnh D', students: 28, trialEnds: d(-4)),
    ];
    receipts.addAll([
      (club: 'CLB Karate Mẫu Bốn', order: Order.plan(Plan.large, 12, d(-65)), confirmed: d(-64)),
      (club: 'CLB Karate Mẫu Hai', order: Order.plan(Plan.medium, 6, d(-38)), confirmed: d(-38)),
    ]);
    // the exams of [_addDemoExams]: the past one all paid, today's with a free and a reduced fee
    for (var i = 0; i < 5; i++) {
      examFees['x0-$i'] = (amount: 150000, paidOn: d(-41));
    }
    for (final i in const [0, 2, 3, 6]) {
      examFees['x1-$i'] = (amount: 150000, paidOn: d(-2));
    }
    examFees['x1-4'] = (amount: 0, paidOn: null);
    examFees['x1-5'] = (amount: 75000, paidOn: null);
  }

  /// Who stands behind the club's certificates and the cards of its tournaments.
  VerifyingUnit unit = const VerifyingUnit(
    name: 'Võ đường Mẫu',
    representative: 'Trần Văn Mẫu',
    title: 'Chủ nhiệm',
    phone: '0900 000 000',
    address: 'Số 1 đường Mẫu, Tỉnh A',
    checked: true,
  );

  void saveUnit(VerifyingUnit u) {
    unit = u;
    notifyListeners();
  }

  /// By exam entry id.
  final examFees = <String, ExamFee>{};

  RentalClub get mine => clubs.first;
  int get waiting => clubs.where((c) => c.pending != null).length;

  RentalPrices prices = RentalPrices.standard;

  void savePrices(RentalPrices p) {
    prices = p;
    notifyListeners();
  }

  void order(Order o) {
    mine.pending = o;
    notifyListeners();
  }

  void cancelOrder(RentalClub c) {
    c.pending = null;
    notifyListeners();
  }

  /// The money arrived: a plan's new term starts when the current one ends, or today; an upgrade
  /// changes the terms not over yet and adds no time.
  void confirm(RentalClub c) {
    final o = c.pending;
    if (o == null) return;
    final now = DateTime.now();
    receipts.insert(0, (club: c.name, order: o, confirmed: now));
    c.pending = null;
    final plan = o.plan;
    if (plan == null) return notifyListeners();
    if (o.upgrade) {
      for (final (i, t) in c.terms.indexed) {
        if (!t.to.isAfter(now) || t.plan.index >= plan.index) continue;
        c.terms[i] = PaidTerm(plan: plan, months: t.months, paid: prices.price(plan, t.months), from: t.from, to: t.to);
      }
    } else {
      final from = c.expired ? now : c.expires;
      if (c.shownExpired != null) c.terms.clear();
      c
        ..shownExpired = null
        ..terms.add(PaidTerm.of(o, from));
    }
    notifyListeners();
  }

  /// Demo switch: shows what an expired club sees.
  void setMineExpired(bool expired) {
    mine.shownExpired = expired ? DateTime.now().subtract(const Duration(minutes: 1)) : null;
    notifyListeners();
  }

  /// Students just added went over the plan: the page on screen says so once.
  VoidCallback? onOver;
}

/// The club's own pages: read-only once the rental has ended.
class RentalState extends AppState {
  final RentalStore store;

  RentalState(super.repo, this.store, {super.history});

  /// The browser's own Back button moves between the demo's pages (see RentalHome).
  @override
  bool get canGoBack => false;

  @override
  bool get canEdit => super.canEdit && !store.mine.expired;

  // ------------------------------------------------------------ the account's clubs

  /// The clubs of the account, whoever is signed in, with their students.
  List<({String id, String name, int students})> get ownClubs => [
        for (final h in _demo.headLinks)
          if (h.userId == loginToEmail(kOwnerLogin))
            (
              id: h.clubId!,
              name: h.clubName,
              students: _demo.athleteList.where((a) => a.clubId == h.clubId && a.position == MemberPosition.student).length,
            ),
      ]..sort((a, b) => a.id.compareTo(b.id));

  /// A new club of the account; its pages open at once.
  Future<void> addClub(String name) async {
    final id = 'own${_demo.headLinks.length + 1}';
    _demo
      ..clubList.add(Club(id: id, name: name))
      ..contactList.add(ClubContact(id: id, name: name))
      ..addClubHead(kOwnerLogin, id, store.mine.owner);
    await switchHeadClub(id);
  }

  /// The students as last counted; none before the first time.
  int? _counted;

  @override
  Future<void> refresh({bool quiet = false}) async {
    await super.refresh(quiet: quiet);
    final before = _counted, mine = store.mine;
    final now = _counted = mine.students = ownClubs.fold(0, (sum, c) => sum + c.students);
    if (before == null || now == before) return;
    notifyListeners();
    if (now > before && mine.over) store.onOver?.call();
  }

  // the federation's own papers and guides are not part of the rental
  @override
  bool get canRequestTournament => false;
  @override
  bool get canViewTournamentRequests => false;
  @override
  bool get canViewDecisionBook => false;
  @override
  bool get canManageGuideVideos => false;

  FakeRepository get _demo => repo as FakeRepository;

  // ------------------------------------------------------------ belt exams

  List<BeltExam> get clubExams => [for (final e in beltExams) if (e.clubId == activeClubId) e]..sort((a, b) => b.examDate.compareTo(a.examDate));
  List<BeltExamEntry> candidatesOf(BeltExam exam) => [for (final e in examEntries) if (e.examId == exam.id) e]
    ..sort((a, b) {
      final belt = beltIndex(a.targetBelt).compareTo(beltIndex(b.targetBelt));
      return belt != 0 ? belt : compareVi(a.fullName, b.fullName);
    });

  ExamMarks marksOf(BeltExamEntry e) => _demo.markRows[e.id] ?? ExamMarks(entryId: e.id!, examId: e.examId);
  ExamGrouping groupsOf(BeltExam exam) => (_demo.groupings[exam.id] ?? const ExamGrouping()).synced(candidatesOf(exam));
  int feeOf(BeltExam exam, BeltExamEntry e) => store.examFees[e.id]?.amount ?? exam.entryFee;
  DateTime? paidOn(BeltExamEntry e) => store.examFees[e.id]?.paidOn;
  bool owesFee(BeltExam exam, BeltExamEntry e) => feeOf(exam, e) > 0 && paidOn(e) == null;
  Certificate? certificateOf(BeltExamEntry e) => certificates.where((c) => c.sourceId == e.id && !c.revoked).firstOrNull;

  void _mustEdit() {
    if (!canEdit) throw const AppException('Gói dịch vụ đã hết hạn: gia hạn để sửa kỳ thi.');
  }

  /// Nothing of an exam changes once its results are closed, except a fee still to be paid.
  void _mustBeOpen(String? examId) {
    _mustEdit();
    if (examById(examId)?.status == ExamStatus.completed) throw const AppException('Kỳ thi đã chốt kết quả. Bấm "Mở lại" để sửa.');
  }

  Future<String> saveExam({String? id, required String name, required DateTime day, String? place, required int fee}) async {
    _mustBeOpen(id);
    final known = {for (final e in _demo.examList) e.id};
    await repo.saveBeltExam(BeltExam(
      id: id,
      name: name,
      examDate: day,
      location: place,
      clubId: activeClubId!,
      status: ExamStatus.confirmed,
      resultsDue: DateTime(2099),
    ));
    final saved = id ?? _demo.examList.firstWhere((e) => !known.contains(e.id)).id!;
    // the club's own exam, so its own fee: no organisers' right needed as in the repository
    final i = _demo.examList.indexWhere((e) => e.id == saved);
    _demo.examList[i] = _demo.examList[i].copyWith(entryFee: fee);
    await refresh();
    return saved;
  }

  Future<void> removeExam(BeltExam exam) async {
    _mustBeOpen(exam.id);
    for (final e in candidatesOf(exam)) {
      await repo.deleteBeltExamEntry(e.id!);
    }
    await deleteBeltExam(exam.id!);
  }

  Future<void> addCandidates(BeltExam exam, Map<Athlete, String> targets) async {
    _mustBeOpen(exam.id);
    for (final MapEntry(key: a, value: belt) in targets.entries) {
      await repo.saveBeltExamEntry(BeltExamEntry(
        examId: exam.id!,
        clubId: a.clubId,
        athleteId: a.id,
        fullName: a.fullName,
        birthYear: a.birthYear,
        gender: a.gender,
        currentBelt: a.beltRank,
        targetBelt: belt,
      ));
    }
    await refresh();
  }

  Future<void> removeCandidate(BeltExamEntry e) async {
    _mustBeOpen(e.examId);
    store.examFees.remove(e.id);
    _demo.markRows.remove(e.id);
    await deleteExamEntry(e.id!);
  }

  Future<void> setResult(BeltExamEntry e, ExamResult result) async {
    _mustBeOpen(e.examId);
    await setExamResult(e, result);
  }

  /// "Thủ khoa" and "Á khoa" stay while the marks still pass.
  ExamResult _keepHonor(BeltExamEntry e, ExamResult r) => r == ExamResult.passed && e.result.isHonor ? e.result : r;

  /// The parts' scores, and the result they give when there are any.
  Future<void> saveMarks(BeltExamEntry e, ExamMarks marks) async {
    _mustBeOpen(e.examId);
    await repo.saveExamMarks([marks]);
    await setExamResult(e, marks.marks.isEmpty ? e.result : _keepHonor(e, marks.computed));
  }

  /// The judges' average into the marks, and the results they give. Returns how many candidates had marks.
  Future<int> pullJudgeMarks(BeltExam exam) async {
    _mustBeOpen(exam.id);
    final judged = await repo.examJudgeMarks(exam.id!);
    final verdicts = await repo.examJudgeVerdicts(exam.id!);
    return _takeJudged(exam, judged, verdicts, {...judged.keys, ...verdicts.keys});
  }

  Future<int> _takeJudged(BeltExam exam, Map<String, Map<int, Map<ExamPart, ExamMark>>> judged, Map<String, Map<int, bool>> verdicts, Set<String> ids) async {
    final results = <BeltExamEntry, ExamResult>{};
    for (final e in candidatesOf(exam)) {
      if (!ids.contains(e.id)) continue;
      final row = ExamMarks(entryId: e.id!, examId: exam.id!, marks: averageJudgeMarks(judged[e.id]?.values ?? const []), note: marksOf(e).note);
      await repo.saveExamMarks([row]);
      results[e] = _keepHonor(e, judgesVerdict(verdicts[e.id]?.values ?? const []) ?? row.computed);
    }
    if (results.isNotEmpty) await setExamResults(results);
    return results.length;
  }

  /// Takes the candidates every judge finished and agrees on, where the club has written nothing yet.
  /// Returns those the judges still mark or are split on.
  Future<Set<String>> pullFinished(BeltExam exam) async {
    _mustBeOpen(exam.id);
    final judged = await repo.examJudgeMarks(exam.id!);
    final verdicts = await repo.examJudgeVerdicts(exam.id!);
    final links = await repo.examJudgeLinks(exam.id!);
    final finished = {
      for (final id in examJudgesFinished(judged, verdicts, links.length))
        if (judgesVerdict(verdicts[id]!.values) != null) id,
    };
    await _takeJudged(exam, judged, verdicts, {
      for (final e in candidatesOf(exam)) if (finished.contains(e.id) && e.result == ExamResult.pending && marksOf(e).marks.isEmpty) e.id!,
    });
    return {...judged.keys, ...verdicts.keys}.difference(finished);
  }

  /// A fee already paid keeps its amount, whatever the exam's own fee becomes.
  void saveFee(BeltExam exam, BeltExamEntry e, {required int amount, required bool paid}) {
    _mustEdit();
    store.examFees[e.id!] = (
      amount: paid || amount != exam.entryFee ? amount : null,
      paidOn: paid ? paidOn(e) ?? DateTime.now() : null,
    );
    notifyListeners();
  }

  /// The new belt and the certificate of those who passed; [onlyPaid] leaves out who still owes the
  /// fee, to be done one by one later with [awardPassed].
  Future<int> closeExam(BeltExam exam, {required bool onlyPaid}) async {
    _mustBeOpen(exam.id);
    await repo.closeExamJudgeLinks(exam.id!);
    var n = 0;
    for (final e in candidatesOf(exam)) {
      if (!e.result.passes || onlyPaid && owesFee(exam, e)) continue;
      _award(exam, e);
      n++;
    }
    final i = _demo.examList.indexWhere((e) => e.id == exam.id);
    _demo.examList[i] = _demo.examList[i].copyWith(status: ExamStatus.completed);
    await refresh();
    return n;
  }

  Future<void> awardPassed(BeltExam exam, BeltExamEntry e) async {
    _mustEdit();
    if (certificateOf(e) != null || !e.result.passes) return;
    _award(exam, e);
    await refresh();
  }

  void _award(BeltExam exam, BeltExamEntry e) {
    final i = _demo.athleteList.indexWhere((a) => a.id == e.athleteId);
    if (i < 0) return;
    // a higher belt given since is not taken back
    if (beltIndex(_demo.athleteList[i].beltRank) < beltIndex(e.targetBelt)) {
      _demo.athleteList[i] = _demo.athleteList[i].copyWith(beltRank: e.targetBelt);
    }
    _newCertificate(_demo.athleteList[i], belt: true, detail: ['Đạt ${e.targetBelt}', if (e.result.isHonor) e.result.label].join(' – '), event: exam.name, day: exam.examDate, sourceId: e.id);
  }

  /// Undoes [closeExam]: certificates revoked, belts back where nothing changed since.
  Future<void> reopenExam(BeltExam exam) async {
    _mustEdit();
    for (final e in candidatesOf(exam)) {
      final c = certificateOf(e);
      if (c == null) continue;
      _revoke(c.code);
      final i = _demo.athleteList.indexWhere((a) => a.id == e.athleteId && a.beltRank == e.targetBelt);
      if (i >= 0) {
        final a = _demo.athleteList[i];
        _demo.athleteList[i] = Athlete.fromJson({...a.toJson(), 'id': a.id, 'belt_rank': e.currentBelt});
      }
    }
    final i = _demo.examList.indexWhere((e) => e.id == exam.id);
    _demo.examList[i] = _demo.examList[i].copyWith(status: ExamStatus.confirmed);
    await refresh();
  }

  /// A certificate of the unit, with a code nobody can guess from another one.
  Future<Certificate> issueCertificate(Athlete a, {required bool belt, required String detail, required String event, required DateTime day}) async {
    if (!canEdit) throw const AppException('Gói dịch vụ đã hết hạn: gia hạn để cấp giấy chứng nhận.');
    final c = _newCertificate(a, belt: belt, detail: detail, event: event, day: day);
    await refresh();
    return c;
  }

  Certificate _newCertificate(Athlete a, {required bool belt, required String detail, required String event, required DateTime day, String? sourceId}) {
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final c = Certificate(
      code: [for (var i = 0; i < 12; i++) letters[random.nextInt(letters.length)]].join(),
      forBelt: belt,
      sourceId: sourceId,
      athleteId: a.id,
      clubId: a.clubId,
      fullName: a.fullName,
      gender: a.gender,
      birthYear: a.birthYear,
      clubName: clubName(a.clubId),
      eventName: event,
      eventDate: day,
      detail: detail,
      issuer: store.unit.name,
      issuedOn: sourceId == null ? day : dayOf(DateTime.now()),
      signerName: store.unit.representative,
      signerTitle: store.unit.title,
    );
    _demo.certificateList.add(c);
    return c;
  }

  Future<void> revokeCertificate(String code) async {
    if (!canEdit) throw const AppException('Gói dịch vụ đã hết hạn: gia hạn để thu hồi giấy chứng nhận.');
    _revoke(code);
    await refresh();
  }

  void _revoke(String code) {
    final i = _demo.certificateList.indexWhere((c) => c.code == code);
    _demo.certificateList[i] = Certificate.fromJson({..._demo.certificateList[i].toJson(), 'revoked': true});
  }

  // one organisers' account in the demo: nobody else to give rights to
  @override
  bool canGrantTournament(String? tournamentId) => false;
}

extension on Certificate {
  Map<String, dynamic> toJson() => {
        'code': code,
        'kind': forBelt ? 'belt' : 'result',
        'source_id': sourceId,
        'result_id': resultId,
        'athlete_id': athleteId,
        'club_id': clubId,
        'full_name': fullName,
        'gender': gender,
        'birth_year': birthYear,
        'club_name': clubName,
        'event_name': eventName,
        'event_date': eventDate?.toIso8601String(),
        'detail': detail,
        'issuer': issuer,
        'issued_on': issuedOn?.toIso8601String(),
        'signer_name': signerName,
        'signer_title': signerTitle,
        'revoked': revoked,
      };
}

/// The unit and its certificates as text, for the windows the QR codes open (see the entry file).
String packVerify(RentalStore store, FakeRepository repo) => jsonEncode({
      'unit': store.unit.toJson(),
      'certificates': [for (final c in repo.certificateList) c.toJson()],
    });

void unpackVerify(String text, RentalStore store, FakeRepository repo) {
  final j = jsonDecode(text) as Map<String, dynamic>;
  store.unit = VerifyingUnit.fromJson(j['unit'] as Map<String, dynamic>);
  repo.certificateList
    ..clear()
    ..addAll([for (final c in j['certificates'] as List) Certificate.fromJson(c as Map<String, dynamic>)]);
}

/// Made-up clubs of one owner: 24 members, attendance since last month, tuition with some months
/// unpaid; and a second one that takes the account over its plan.
FakeRepository demoRepository([FakeRepository? base]) {
  const club = 'c1';
  final repo = base ?? FakeRepository();
  final now = dayOf(DateTime.now()), month = monthOf(now);
  repo.clubList
    ..clear()
    ..add(const Club(id: club, name: 'Võ đường Mẫu'));
  repo.contactList
    ..clear()
    ..add(ClubContact(id: club, name: 'Võ đường Mẫu', scheduleSlots: [TrainingSlot(days: const [1, 3, 5], start: 17 * 60 + 30, end: 19 * 60)]));
  repo.achievementList.clear();
  repo.certificateList.clear();
  repo.postList.clear();
  repo.tournamentList.clear();
  repo.examList.clear();
  repo.athleteList.clear();
  _addSecondClub(repo, now);
  // last: the club the owner's pages open on
  repo.addClubHead(kOwnerLogin, club, 'Trần Văn Mẫu');
  repo.vips['u-${loginToEmail(kOwnerLogin)}'] = DateTime(2099);

  const names = [
    ('Nguyễn Minh Anh', 'Nữ'), ('Trần Gia Bảo', 'Nam'), ('Lê Hoàng Châu', 'Nữ'), ('Phạm Đức Duy', 'Nam'), ('Hoàng Thùy Dương', 'Nữ'),
    ('Vũ Quang Hải', 'Nam'), ('Đặng Ngọc Hân', 'Nữ'), ('Bùi Tuấn Kiệt', 'Nam'), ('Đỗ Khánh Linh', 'Nữ'), ('Ngô Bảo Long', 'Nam'),
    ('Dương Hà My', 'Nữ'), ('Lý Nhật Nam', 'Nam'), ('Phan Kim Ngân', 'Nữ'), ('Võ Trọng Nghĩa', 'Nam'), ('Hồ Bảo Ngọc', 'Nữ'),
    ('Trương Gia Phúc', 'Nam'), ('Mai Thanh Quân', 'Nam'), ('Tạ Như Quỳnh', 'Nữ'), ('Cao Thiên Sơn', 'Nam'), ('Đinh Phương Thảo', 'Nữ'),
    ('Lâm Anh Thư', 'Nữ'), ('Kiều Minh Trí', 'Nam'),
  ];
  repo.athleteList.addAll(const [
    Athlete(id: 's0', clubId: club, fullName: 'Trần Văn Mẫu', birthYear: 1984, gender: 'Nam', beltRank: 'Huyền đai Tam đẳng', position: MemberPosition.clubHead),
    Athlete(id: 's1', clubId: club, fullName: 'Lê Thị Mẫu', birthYear: 1995, gender: 'Nữ', beltRank: 'Huyền đai Nhất đẳng', position: MemberPosition.coach),
  ]);
  for (final (i, (name, gender)) in names.indexed) {
    repo.athleteList.add(Athlete(id: 'v$i', clubId: club, fullName: name, birthYear: 2009 + i * 5 % 11, gender: gender, beltRank: kBeltRanks[i * 7 % 7 == 0 ? i % 6 : 0],
        // a few without, as on any list
        parentName: i % 6 == 5 ? null : '${name.split(' ').first} ${i.isEven ? 'Văn' : 'Thị'} Mẫu', parentPhone: i % 6 == 5 ? null : '09000000${'$i'.padLeft(2, '0')}'));
  }

  // Mondays, Wednesdays and Fridays since last month; a fixed pattern of absences
  for (var d = addMonths(month, -1); !d.isAfter(now); d = DateTime(d.year, d.month, d.day + 1)) {
    if (!const {1, 3, 5}.contains(d.weekday)) continue;
    for (var i = 0; i < names.length; i++) {
      final roll = (i * 31 + d.day * 17 + d.month * 7) % 19;
      if (roll == 0 && d.day > 6) continue; // absent without leave
      repo.attendanceRows.add(AttendanceEntry(clubId: club, athleteId: 'v$i', day: d, mark: roll == 5 ? AttendanceMark.excused : AttendanceMark.present));
    }
  }

  repo.rateRows.add(TuitionRate(clubId: club, fromMonth: addMonths(month, -2), mode: TuitionMode.month, amount: 300000));
  repo.clubAccounts[club] = kDemoAccount;
  for (var i = 0; i < names.length; i++) {
    repo.termRows.add(StudentTerm(athleteId: 'v$i', clubId: club, startMonth: addMonths(month, -2)));
    // a few pay a quarter with a discount, most by the month, some are behind
    final months = i % 5 == 0 ? 3 : i % 7 == 3 ? 1 : i % 4 == 1 || i % 6 == 2 ? 2 : 3;
    if (i % 5 == 0) {
      repo.paymentRows.add(TuitionPayment(id: 'p$i', clubId: club, athleteId: 'v$i', fromMonth: addMonths(month, -2), months: 3, amount: 850000, paidOn: addMonths(month, -2)));
    } else {
      for (var m = 0; m < months; m++) {
        repo.paymentRows.add(TuitionPayment(id: 'p$i-$m', clubId: club, athleteId: 'v$i', fromMonth: addMonths(month, m - 2), months: 1, amount: 300000, paidOn: addMonths(month, m - 2)));
      }
    }
  }
  addDemoTournaments(repo, account: kDemoAccount);
  _addDemoExams(repo, now);
  // "Kho ảnh": drawn pictures, no real photos
  for (var i = 0; i < 9; i++) {
    final photo = drawnPhoto(i), at = DateTime.now().subtract(Duration(days: i * 4));
    repo.clubPhotoFiles['$club/p$i.jpg'] = (photo.bytes, at, null);
    repo.clubPhotoFiles[clubPhotoThumb('$club/p$i.jpg')] = (photo.fitted(PictureKind.thumbnail).bytes, at, null);
  }
  return repo;
}

/// "Võ đường Mẫu 2": 33 students, Tuesdays, Thursdays and Saturdays, one in six behind this month.
void _addSecondClub(FakeRepository repo, DateTime now) {
  const club = 'own2', name = 'Võ đường Mẫu 2';
  const surnames = ['Nguyễn', 'Trần', 'Lê', 'Phạm', 'Hoàng', 'Vũ', 'Đặng', 'Bùi', 'Đỗ', 'Ngô', 'Dương'];
  const given = [('Minh Khang', 'Nam'), ('Thảo Vy', 'Nữ'), ('Gia Hưng', 'Nam')];
  final month = monthOf(now);
  repo.clubList.add(const Club(id: club, name: name));
  repo.contactList.add(ClubContact(id: club, name: name, scheduleSlots: [TrainingSlot(days: const [2, 4, 6], start: 18 * 60, end: 19 * 60 + 30)]));
  repo.addClubHead(kOwnerLogin, club, 'Trần Văn Mẫu');
  repo.athleteList.add(const Athlete(id: 'w', clubId: club, fullName: 'Đỗ Văn Mẫu', birthYear: 1992, gender: 'Nam', beltRank: 'Huyền đai Nhất đẳng', position: MemberPosition.coach));
  repo.rateRows.add(TuitionRate(clubId: club, fromMonth: month, mode: TuitionMode.month, amount: 250000));
  repo.clubAccounts[club] = kDemoAccount;
  for (var i = 0; i < 33; i++) {
    final (first, gender) = given[i % 3];
    final id = 'w$i', surname = surnames[i % 11];
    repo.athleteList.add(Athlete(id: id, clubId: club, fullName: '$surname $first', birthYear: 2010 + i % 9, gender: gender, beltRank: kBeltRanks[i % 4],
        parentName: '$surname Văn Mẫu', parentPhone: '09000001${'$i'.padLeft(2, '0')}'));
    repo.termRows.add(StudentTerm(athleteId: id, clubId: club, startMonth: month));
    if (i % 6 != 1) repo.paymentRows.add(TuitionPayment(id: 'q$i', clubId: club, athleteId: id, fromMonth: month, months: 1, amount: 250000, paidOn: month));
    for (var d = month; d.isBefore(now); d = DateTime(d.year, d.month, d.day + 1)) {
      if (!const {2, 4, 6}.contains(d.weekday)) continue;
      repo.attendanceRows.add(AttendanceEntry(clubId: club, athleteId: id, day: d, mark: (i + d.day) % 11 == 0 ? AttendanceMark.excused : AttendanceMark.present));
    }
  }
}

/// One exam already closed, with the certificates to look up, and one held today.
void _addDemoExams(FakeRepository repo, DateTime now) {
  BeltExam exam(String id, String name, DateTime day, ExamStatus status, int fee) => BeltExam(
      id: id, name: name, examDate: day, location: 'Nhà thi đấu Mẫu', clubId: 'c1', status: status, resultsDue: DateTime(2099), entryFee: fee);
  BeltExamEntry entry(String id, String examId, int student, {String? from, String? to, ExamResult result = ExamResult.pending}) {
    final a = repo.athleteList.firstWhere((a) => a.id == 'v$student');
    return BeltExamEntry(
      id: id, examId: examId, clubId: 'c1', athleteId: a.id, fullName: a.fullName, birthYear: a.birthYear, gender: a.gender,
      currentBelt: from ?? a.beltRank, targetBelt: to ?? kBeltRanks[beltIndex(a.beltRank) + 1], result: result);
  }

  final past = exam('x0', 'Kỳ thi thăng đai Mẫu', DateTime(now.year, now.month, now.day - 40), ExamStatus.completed, 150000);
  repo.examList.addAll([past, exam('x1', 'Kỳ thi lên đai Mẫu hôm nay', now, ExamStatus.confirmed, 150000)]);
  final first = repo.athleteList.indexWhere((a) => a.id == 'v0');
  repo.athleteList[first] = repo.athleteList[first].copyWith(beltRank: kBeltRanks[1]);
  // (code, student, belt before, revoked)
  for (final (i, (code, student, from, revoked)) in const [
    (kSampleCertificate, 0, 0, false), (kSampleRevoked, 1, 1, true), ('VDS2026C', 7, 0, false), ('VDS2026D', 14, 1, false), ('VDS2026E', 21, 2, false), //
  ].indexed) {
    final e = entry('x0-$i', past.id!, student, from: kBeltRanks[from], to: kBeltRanks[from + 1], result: revoked ? ExamResult.failed : ExamResult.passed);
    repo.entryList.add(e);
    repo.certificateList.add(Certificate(
      code: code,
      forBelt: true,
      sourceId: e.id,
      athleteId: e.athleteId,
      clubId: 'c1',
      fullName: e.fullName,
      gender: e.gender,
      birthYear: e.birthYear,
      clubName: 'Võ đường Mẫu',
      eventName: past.name,
      eventDate: past.examDate,
      detail: 'Đạt ${e.targetBelt}',
      issuer: 'Võ đường Mẫu',
      issuedOn: past.examDate,
      signerName: 'Trần Văn Mẫu',
      signerTitle: 'Chủ nhiệm',
      revoked: revoked,
    ));
  }
  for (final (i, student) in const [2, 3, 4, 5, 6, 8, 9, 10, 0, 7].indexed) {
    repo.entryList.add(entry('x1-$i', 'x1', student, result: i < 2 ? ExamResult.passed : ExamResult.pending));
  }
  const scores = [(7.5, 8.0, 7.0), (6.0, 7.5, 6.5)];
  for (final (i, (kata, kumite, kihon)) in scores.indexed) {
    repo.markRows['x1-$i'] = ExamMarks(entryId: 'x1-$i', examId: 'x1', marks: {
      ExamPart.kata: ExamMark.score(kata), ExamPart.kumite: ExamMark.score(kumite), ExamPart.kihon: ExamMark.score(kihon), //
    });
  }
}
