import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:presentation/screen/verify/certificate_page.dart' show VerifyingUnit;
import 'package:presentation/state/app_state.dart';

import '../club_photos_demo.dart';
import '../fake_repository.dart';
import 'tournaments_demo.dart';

const kProductName = 'Sổ Võ Đường';
const kOwnerLogin = 'chu.clb';
const kSampleCertificate = 'SVD2026A';
const kSampleRevoked = 'SVD2026B';

/// Made-up codes to try the look-up with; the cards are of the tournaments in [demoRepository].
const kSampleCodes = [
  ('Giấy hợp lệ', kSampleCertificate),
  ('Giấy đã thu hồi', kSampleRevoked),
  ('Thẻ hợp lệ', 'TD1001'),
  ('Thẻ chưa đóng lệ phí', 'HLV2001'),
];
const kDemoAccount = PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');

/// Plans by number of students. The prices are only examples: the user has not set any.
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

  int price(int months) => monthly * months * (100 - discountOf(months)) ~/ 100;
}

const kTerms = [1, 6, 12];

/// Percent off for paying several months at once.
int discountOf(int months) => switch (months) { 12 => 20, 6 => 10, _ => 0 };

class Order {
  final Plan plan;
  final int months;
  final DateTime at;

  const Order(this.plan, this.months, this.at);

  int get amount => plan.price(months);
}

class RentalClub {
  final String id;
  String name;
  final String owner;
  final String place;
  Plan plan;
  int students;
  bool trial;
  DateTime expires;
  Order? pending;

  RentalClub({
    required this.id,
    required this.name,
    required this.owner,
    required this.place,
    required this.plan,
    required this.students,
    required this.expires,
    this.trial = false,
    this.pending,
  });

  bool get expired => !expires.isAfter(DateTime.now());
  int get daysLeft => dayOf(expires).difference(dayOf(DateTime.now())).inDays;
}

typedef Receipt = ({String club, Order order, DateTime confirmed});

/// The rental side of the demo: clubs, plans and payments, in memory only.
class RentalStore extends ChangeNotifier {
  late final List<RentalClub> clubs;
  final receipts = <Receipt>[];

  RentalStore() {
    DateTime d(int days) => dayOf(DateTime.now()).add(Duration(days: days, hours: 23, minutes: 59));
    clubs = [
      RentalClub(id: 'c1', name: 'Võ đường Mẫu', owner: 'Trần Văn Mẫu', place: 'Tỉnh A', plan: Plan.small, students: 0, expires: d(12), trial: true),
      RentalClub(id: 'r2', name: 'CLB Karate Mẫu Hai', owner: 'Lê Thị Mẫu', place: 'Tỉnh B', plan: Plan.medium, students: 96, expires: d(143)),
      RentalClub(id: 'r3', name: 'CLB Karate Mẫu Ba', owner: 'Phạm Văn Mẫu', place: 'Tỉnh C', plan: Plan.small, students: 41, expires: d(5),
          pending: Order(Plan.small, 6, DateTime.now().subtract(const Duration(hours: 3)))),
      RentalClub(id: 'r4', name: 'CLB Karate Mẫu Bốn', owner: 'Hoàng Thị Mẫu', place: 'Tỉnh A', plan: Plan.large, students: 212, expires: d(301)),
      RentalClub(id: 'r5', name: 'CLB Karate Mẫu Năm', owner: 'Võ Văn Mẫu', place: 'Tỉnh D', plan: Plan.small, students: 28, expires: d(-4)),
    ];
    receipts.addAll([
      (club: 'CLB Karate Mẫu Bốn', order: Order(Plan.large, 12, d(-65)), confirmed: d(-64)),
      (club: 'CLB Karate Mẫu Hai', order: Order(Plan.medium, 6, d(-38)), confirmed: d(-38)),
    ]);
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

  RentalClub get mine => clubs.first;
  int get waiting => clubs.where((c) => c.pending != null).length;

  void order(Plan plan, int months) {
    mine.pending = Order(plan, months, DateTime.now());
    notifyListeners();
  }

  void cancelOrder(RentalClub c) {
    c.pending = null;
    notifyListeners();
  }

  /// The money arrived: the new period starts when the current one ends, or today.
  void confirm(RentalClub c) {
    final o = c.pending;
    if (o == null) return;
    final now = DateTime.now();
    final from = c.expires.isAfter(now) ? c.expires : now;
    // the last day of a shorter month, not the first days of the next one
    final last = DateTime(from.year, from.month + o.months + 1, 0).day;
    c
      ..plan = o.plan
      ..trial = false
      ..expires = DateTime(from.year, from.month + o.months, from.day > last ? last : from.day, 23, 59)
      ..pending = null;
    receipts.insert(0, (club: c.name, order: o, confirmed: now));
    notifyListeners();
  }

  /// Demo switch: shows what an expired club sees.
  void setMineExpired(bool expired) {
    mine.expires = DateTime.now().add(expired ? const Duration(minutes: -1) : const Duration(days: 12));
    notifyListeners();
  }
}

/// The club's own pages: read-only once the rental has ended.
class RentalState extends AppState {
  final RentalStore store;

  RentalState(super.repo, this.store);

  @override
  bool get canEdit => super.canEdit && !store.mine.expired;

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

  /// A certificate of the unit, with a code nobody can guess from another one.
  Future<Certificate> issueCertificate(Athlete a, {required bool belt, required String detail, required String event, required DateTime day}) async {
    if (!canEdit) throw const AppException('Gói dịch vụ đã hết hạn: gia hạn để cấp giấy chứng nhận.');
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final c = Certificate(
      code: [for (var i = 0; i < 12; i++) letters[random.nextInt(letters.length)]].join(),
      forBelt: belt,
      athleteId: a.id,
      clubId: a.clubId,
      fullName: a.fullName,
      gender: a.gender,
      birthYear: a.birthYear,
      clubName: store.mine.name,
      eventName: event,
      eventDate: day,
      detail: detail,
      issuer: store.unit.name,
      issuedOn: day,
      signerName: store.unit.representative,
      signerTitle: store.unit.title,
    );
    _demo.certificateList.add(c);
    await refresh();
    return c;
  }

  Future<void> revokeCertificate(String code) async {
    if (!canEdit) throw const AppException('Gói dịch vụ đã hết hạn: gia hạn để thu hồi giấy chứng nhận.');
    final i = _demo.certificateList.indexWhere((c) => c.code == code);
    _demo.certificateList[i] = Certificate.fromJson({..._demo.certificateList[i].toJson(), 'revoked': true});
    await refresh();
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

/// A made-up club: 24 members, attendance since last month, tuition with some months unpaid.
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
    repo.athleteList.add(Athlete(id: 'v$i', clubId: club, fullName: name, birthYear: 2009 + i * 5 % 11, gender: gender, beltRank: kBeltRanks[i * 7 % 7 == 0 ? i % 6 : 0]));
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
    final months = i % 5 == 0 ? 3 : i % 7 == 3 ? 1 : i % 4 == 1 ? 2 : 3;
    if (i % 5 == 0) {
      repo.paymentRows.add(TuitionPayment(id: 'p$i', clubId: club, athleteId: 'v$i', fromMonth: addMonths(month, -2), months: 3, amount: 850000, paidOn: addMonths(month, -2)));
    } else {
      for (var m = 0; m < months; m++) {
        repo.paymentRows.add(TuitionPayment(id: 'p$i-$m', clubId: club, athleteId: 'v$i', fromMonth: addMonths(month, m - 2), months: 1, amount: 300000, paidOn: addMonths(month, m - 2)));
      }
    }
  }
  addDemoTournaments(repo, account: kDemoAccount);
  for (final (i, (code, revoked)) in const [(kSampleCertificate, false), (kSampleRevoked, true)].indexed) {
    final a = repo.athleteList.firstWhere((a) => a.id == 'v$i');
    final day = DateTime(now.year, now.month, now.day - 40);
    repo.certificateList.add(Certificate(
      code: code,
      forBelt: true,
      athleteId: a.id,
      clubId: club,
      fullName: a.fullName,
      gender: a.gender,
      birthYear: a.birthYear,
      clubName: 'Võ đường Mẫu',
      eventName: 'Kỳ thi thăng đai Mẫu',
      eventDate: day,
      detail: 'Đạt ${kBeltRanks[1]}',
      issuer: 'Võ đường Mẫu',
      issuedOn: day,
      signerName: 'Trần Văn Mẫu',
      signerTitle: 'Chủ nhiệm',
      revoked: revoked,
    ));
  }
  // "Kho ảnh": drawn pictures, no real photos
  for (var i = 0; i < 9; i++) {
    final photo = drawnPhoto(i), at = DateTime.now().subtract(Duration(days: i * 4));
    repo.clubPhotoFiles['$club/p$i.jpg'] = (photo.bytes, at, null);
    repo.clubPhotoFiles[clubPhotoThumb('$club/p$i.jpg')] = (photo.fitted(PictureKind.thumbnail).bytes, at, null);
  }
  return repo;
}
