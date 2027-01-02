import 'dart:async';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:presentation/utils/format.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// In-memory repository for widget tests. Accounts (password [password]):
/// master / general secretary (viewer) / board staff, and a coach of club c1.
class FakeRepository implements LienDoanRepository {
  static const validCode = 'CLB123456';
  static const password = 'secret123';
  static const masterEmail = 'master@example.com';
  static const viewerEmail = 'viewer@example.com';
  static const coachEmail = 'coach@example.com';
  static const boardLogin = 'bch01';
  static const presidentLogin = 'chutich';

  SessionInfo session = SessionInfo.none;

  /// email → (role, club id, coach name)
  final users = <String, (StaffRole?, String?, String?)>{
    masterEmail: (StaffRole.master, null, null),
    viewerEmail: (StaffRole.generalSecretary, null, null),
    loginToEmail(boardLogin): (StaffRole.board, null, null),
    loginToEmail(presidentLogin): (StaffRole.president, null, null),
    coachEmail: (null, 'c1', 'Phạm Huấn Luyện'),
  };

  final clubList = <Club>[
    Club(id: 'c1', name: 'Quang Trung Karate', accessCode: validCode, codeExpiresAt: DateTime(2099)),
    const Club(id: 'c2', name: 'Karate Center'),
  ];
  final athleteList = <Athlete>[
    const Athlete(id: 'a1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', beltRank: 'Đai xanh dương 5 Kyu'),
    const Athlete(id: 'a2', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ', beltCertificateNo: 'CN-01'),
    const Athlete(id: 'a3', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam'),
  ];
  final tournamentList = <Tournament>[
    Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ'],
      location: 'Nhà thi đấu Đà Lạt',
      decisionNo: '25/QĐ-LĐ',
    ),
    Tournament(
      id: 't0',
      name: 'Giải trẻ đã khóa',
      startDate: DateTime(2099, 1, 5),
      days: 1,
      categories: const ['Kata cá nhân nữ'],
      registrationDeadline: DateTime(2020),
    ),
  ];
  final registrationList = <Registration>[];
  final postList = <Post>[
    Post(id: 'p1', title: 'Thông báo kỳ thi thăng đai quý I', summary: 'Hạn nộp hồ sơ trước 20/02.', category: PostCategory.beltExam, pinned: true, createdAt: DateTime(2026, 12, 1)),
    Post(id: 'p2', title: 'Tập huấn trọng tài tháng 12', category: PostCategory.event, createdAt: DateTime(2026, 11, 20)),
  ];
  final examList = <BeltExam>[
    BeltExam(
      id: 'e1',
      name: 'Kỳ thi thăng đai quý I/2099',
      examDate: DateTime(2099, 2, 25),
      location: 'Đà Lạt',
      status: ExamStatus.confirmed,
    ),
  ];
  final entryList = <BeltExamEntry>[];
  final achievementList = <Achievement>[
    Achievement(id: 'x1', athleteId: 'a1', clubId: 'c1', eventName: 'Giải trẻ 2026', medal: Medal.gold, achievedOn: DateTime(2026, 5, 2), verified: true),
  ];
  final documentList = <ClubDocument>[];
  final contactList = <ClubContact>[
    const ClubContact(
      id: 'c1',
      name: 'Quang Trung Karate',
      area: 'Đà Lạt',
      address: '12 Quang Trung, phường Xuân Hương, Đà Lạt',
      phone: '0913 123 456',
      contactPerson: 'HLV Phạm Huấn Luyện',
      schedule: 'Thứ 2, 4, 6 · 17:30–19:00',
      athletes: 2,
    ),
    const ClubContact(id: 'c2', name: 'Karate Center', area: 'Bảo Lộc', athletes: 1),
    const ClubContact(id: 'c3', name: 'CLB Đang Ẩn', listed: false),
  ];
  FederationInfo federation = const FederationInfo(
    address: 'Nhà thi đấu tỉnh, Đà Lạt',
    phone: '0263 3822 222',
    workingHours: 'Thứ 2 – Thứ 6',
  );
  var _id = 100;

  String? get _club => session.club?.clubId;
  bool get _staff => session.role == SessionRole.staff;
  String _next(String prefix) => '$prefix${_id++}';

  @override
  Future<SessionInfo> restoreSession() async => session;

  /// Tables a backup could not read, to try the "Không đọc được" part.
  final backupFailures = <String>{};

  @override
  Future<List<Map<String, dynamic>>> backupRows(String table) async {
    if (backupFailures.contains(table)) throw const AppException('Không có quyền đọc bảng này.');
    return switch (table) {
      'athletes' => [for (final a in athleteList) a.toJson()],
      'tournaments' => [for (final t in tournamentList) t.toJson()],
      _ => const [],
    };
  }

  @override
  Future<ClubAccess> claimClub(String code) async {
    final club = clubList.where((c) => c.accessCode == code.trim() && c.hasActiveCode).firstOrNull;
    if (club == null) throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
    final access = ClubAccess(clubId: club.id, clubName: club.name, expiresAt: club.codeExpiresAt);
    session = SessionInfo(role: SessionRole.club, club: access);
    return access;
  }

  @override
  Future<void> releaseClub() async => session = SessionInfo.none;

  @override
  Future<SessionInfo> signIn(String login, String password) async {
    final email = loginToEmail(login);
    // a "Thư ký sàn" account (made by createMatAccount, password as given there)
    final mat = matAccountList.where((m) => loginToEmail(m.login) == email).firstOrNull;
    if (mat != null) {
      if (password != matPasswords[mat.userId]) throw const AppException('Tên đăng nhập / email hoặc mật khẩu không đúng.');
      return session = SessionInfo(role: SessionRole.mat, email: email, matTournamentId: mat.tournamentId, mat: mat.mat);
    }
    final user = users[email];
    if (user == null || password != FakeRepository.password) {
      throw const AppException('Tên đăng nhập / email hoặc mật khẩu không đúng.');
    }
    final (role, clubId, coach) = user;
    if (role != null) {
      return session = SessionInfo(role: SessionRole.staff, email: email, staffRole: role, staffTournamentId: staffTournaments[email]);
    }
    // a Trưởng CLB whose first club is not verified yet
    if (clubId == null) {
      return session = SessionInfo(role: SessionRole.club, email: email, clubless: true, memberName: coach, memberPhone: signUpPhones[email]);
    }
    final club = clubList.firstWhere((c) => c.id == clubId);
    return session = SessionInfo(
      role: SessionRole.club,
      email: email,
      memberPhone: signUpPhones[email],
      club: guestTournaments.containsKey(email)
          ? ClubAccess(clubId: club.id, clubName: club.name, coachName: coach, fullAccess: false)
          : ClubAccess(clubId: club.id, clubName: club.name, coachName: coach, position: positions[email] ?? MemberPosition.coach),
    );
  }

  /// Login → position of a full club account (default: HLV).
  final positions = <String, MemberPosition>{};

  @override
  Future<String> registerCoach({
    required String username,
    String? email,
    required String password,
    required String fullName,
    String? phone,
    bool headByName = false,
    String? clubCode,
    MemberPosition? position,
    String? tournamentId,
    String? unitName,
  }) async {
    final login = loginToEmail(username);
    if (headByName) {
      // like register-coach v8: the free record with this name and phone, under the federation's spelling
      await headSignupMatch(fullName, phone ?? '');
      final record = headInviteList.firstWhere((i) => !i.used && i.matches(fullName, phone ?? ''));
      if (users.containsKey(login)) throw const AppException('Tên tài khoản này đã có người dùng. Chọn tên khác.');
      contactEmails[login] = email;
      signUpPhones[login] = phone?.trim();
      users[login] = (null, null, record.fullName);
      positions[login] = MemberPosition.clubHead;
      _replaceInvite(record.copyWith(usedBy: 'u-$login', usedAt: DateTime.now(), usedEmail: login));
      return '';
    }
    if ((clubCode ?? '').trim().isEmpty) {
      // Guest unit for one tournament (no code).
      if (tournamentId == null || (unitName ?? '').trim().isEmpty) throw const AppException('Chọn giải đấu và nhập tên đơn vị.');
      if (users.containsKey(login)) throw const AppException('Tên tài khoản này đã có người dùng. Chọn tên khác.');
      final unit = Club(id: _next('g'), name: unitName!.trim(), guest: true, guestTournamentId: tournamentId);
      clubList.add(unit);
      users[login] = (null, unit.id, fullName);
      guestTournaments[login] = tournamentId;
      return unit.name;
    }
    // like register-coach v8: a club's tournament code, or a personal Trưởng CLB code sent before
    // (no end date now); club codes are retired
    final code = clubCode!.trim().toUpperCase();
    final invite = headInviteList.where((i) => i.code.isNotEmpty && i.code == code && !i.used).firstOrNull;
    final club = clubList.where((c) => c.tournamentCode?.toUpperCase() == code && c.hasActiveTournamentCode).firstOrNull;
    if (invite == null && club == null) {
      if (clubList.any((c) => c.accessCode?.toUpperCase() == code)) {
        throw const AppException('Mã câu lạc bộ không còn dùng để tạo tài khoản. Trưởng CLB dùng mã cá nhân do liên đoàn cấp; HLV và trợ giảng do Trưởng CLB tạo.');
      }
      throw const AppException('Mã không đúng hoặc đã hết hạn.');
    }
    if (users.containsKey(login)) throw const AppException('Tên tài khoản này đã có người dùng. Chọn tên khác.');
    contactEmails[login] = email;
    signUpPhones[login] = phone?.trim();
    if (invite != null) {
      users[login] = (null, null, fullName);
      positions[login] = MemberPosition.clubHead;
      _replaceInvite(invite.copyWith(usedBy: 'u-$login', usedAt: DateTime.now(), usedEmail: login));
      return '';
    }
    users[login] = (null, club!.id, fullName);
    guestTournaments[login] = '';
    return club.name;
  }

  /// Codes checked with [signupCodeInfo], in order.
  final checkedCodes = <String>[];

  @override
  Future<SignupCode> signupCodeInfo(String code) async {
    // like signup_code_info: personal codes in capitals, tournament codes as typed
    final typed = code.trim();
    checkedCodes.add(typed);
    if (typed.length < 6 || typed.length > 64) throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
    final invite = headInviteList.where((i) => i.code.isNotEmpty && i.code == typed.toUpperCase()).firstOrNull;
    if (invite != null) {
      if (invite.used) throw const AppException('Hồ sơ này đã được dùng để tạo tài khoản Trưởng CLB.');
      return SignupCode(head: true, fullName: invite.fullName, phone: invite.phone);
    }
    final club = clubList.where((c) => c.tournamentCode == typed && c.hasActiveTournamentCode).firstOrNull;
    if (club != null) return SignupCode(head: false, clubName: club.name, expiresAt: club.tournamentCodeExpiresAt);
    if (clubList.any((c) => c.accessCode == typed)) {
      throw const AppException('Mã câu lạc bộ không còn dùng để tạo tài khoản. Trưởng CLB dùng mã cá nhân do liên đoàn cấp; HLV và trợ giảng do Trưởng CLB tạo.');
    }
    throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
  }

  /// Names and phones checked with [headSignupMatch], in order.
  final checkedHeads = <(String, String)>[];

  @override
  Future<SignupCode> headSignupMatch(String fullName, String phone) async {
    // like head_signup_match: the same messages as errors.dart gives the server's codes
    checkedHeads.add((fullName.trim(), phone.trim()));
    final free = headInviteList.where((i) => !i.used && i.matches(fullName, phone)).firstOrNull;
    if (free != null) return SignupCode(head: true, fullName: free.fullName, phone: free.phone);
    final code = headInviteList.any((i) => i.used && i.matches(fullName, phone)) ? 'head_already_registered' : 'head_not_found';
    throw AppException.from(PostgrestException(message: code, code: 'P0001'));
  }

  final registeredPositions = <String, MemberPosition?>{};

  /// Login → tournament of a guest unit account / of a bound thư ký giải.
  final guestTournaments = <String, String>{};
  final staffTournaments = <String, String?>{};
  final staffZalo = <String, String?>{};
  final contactEmails = <String, String?>{};

  /// Login → phone given at sign-up (`club_members.phone`, which `my_member` returns).
  final signUpPhones = <String, String?>{};

  @override
  Future<void> signOut() async => session = SessionInfo.none;

  String? changedPassword;
  final _recovery = StreamController<void>.broadcast();

  @override
  Future<void> changePassword(String password) async => changedPassword = password;
  @override
  Future<void> sendPasswordReset(String email, String redirectTo) async {}
  @override
  Stream<void> get passwordRecovery => _recovery.stream;
  void openRecoveryLink() => _recovery.add(null);

  @override
  Future<OverviewStats> overviewStats() async => OverviewStats(
        athletes: athleteList.length,
        clubs: athleteList.map((a) => a.clubId).toSet().length,
        certified: athleteList.where((a) => a.isCertified).length,
      );

  @override
  Future<TournamentStats> tournamentStats(String tournamentId) async {
    final people = {for (final r in registrationList.where((r) => r.tournamentId == tournamentId)) r.personKey: r};
    return TournamentStats(
      clubs: people.values.map((r) => r.clubId).toSet().length,
      male: people.values.where((r) => !r.isCoach && r.gender == 'Nam').length,
      female: people.values.where((r) => !r.isCoach && r.gender == 'Nữ').length,
      coaches: people.values.where((r) => r.isCoach).length,
    );
  }

  @override
  Future<List<Club>> clubs() async => _staff ? [...clubList] : clubList.where((c) => c.id == _club).toList();

  @override
  Future<Club> createClub(String name) async {
    final c = Club(id: _next('c'), name: name);
    clubList.add(c);
    return c;
  }

  @override
  Future<String> createTournamentUnit(String tournamentId, String name) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) throw _notAllowed;
    final n = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = nameKey(n);
    if (n.length < 2 || n.length > 120 || key.isEmpty) {
      throw AppException.from(const PostgrestException(message: 'unit_name_invalid', code: 'P0001'));
    }
    // as SQL create_tournament_unit: a federation club or a unit of this tournament is picked instead
    final same = clubList.where((c) => (!c.guest || c.guestTournamentId == tournamentId) && nameKey(c.name) == key).firstOrNull;
    if (same != null) {
      throw AppException.from(PostgrestException(
        message: same.guest ? 'unit_in_tournament' : 'unit_is_federation_club',
        code: 'P0001',
        details: same.name,
      ));
    }
    final c = Club(id: _next('c'), name: n, guest: true, guestTournamentId: tournamentId);
    clubList.add(c);
    return c.id;
  }

  @override
  Future<void> renameClub(String id, String name) async {}
  @override
  Future<void> setClubCode(String id, String code, DateTime expiresAt) async {}
  @override
  Future<void> revokeClubCode(String id) async {}
  @override
  Future<void> deleteClub(String id) async {}
  @override
  Future<void> setTournamentCode(String id, String code, DateTime expiresAt) async {}
  @override
  Future<void> revokeTournamentCode(String id) async {}

  @override
  Future<List<Athlete>> athletes({String? clubId}) async => athleteList.where((a) => _staff || a.clubId == _club).toList();

  @override
  Future<Athlete> saveAthlete(Athlete athlete) async {
    // through JSON, like the server: every column the app writes comes back
    final saved = Athlete.fromJson({...athlete.toJson(), 'id': athlete.id ?? _next('a')});
    athleteList.removeWhere((a) => a.id == saved.id);
    athleteList.add(saved);
    return saved;
  }

  @override
  Future<void> deleteAthlete(Athlete athlete) async => athleteList.removeWhere((a) => a.id == athlete.id);

  @override
  Future<List<Tournament>> tournaments() async => [...tournamentList];
  @override
  Future<void> saveTournament(Tournament tournament, {Map<String, String> renames = const {}}) async {
    // a new tournament gets its id, as the database gives one
    if (tournament.id == null) tournament = Tournament.fromJson({...tournament.toJson(), 'id': _next('t')});
    tournamentList.removeWhere((t) => t.id == tournament.id);
    tournamentList.add(tournament);
    lastRenames = renames;
  }

  Map<String, String> lastRenames = const {};

  @override
  Future<void> deleteTournament(String id) async {}

  /// Email → tournament id → level granted by a master or thư ký giải.
  final tournamentGrants = <String, Map<String, TournamentAccessLevel>>{};

  /// Mirrors SQL tournament_owner(): masters, and the thư ký giải (bound: their tournament).
  bool _ownsTournament(String? id) {
    final role = session.staffRole;
    if (role == StaffRole.master) return true;
    if (role != StaffRole.tournamentSecretary) return false;
    final bound = staffTournaments[session.email];
    return bound == null || bound == id;
  }

  TournamentAccessLevel? _grant(String? id) => tournamentGrants[session.email]?[id];

  /// Mirrors SQL can_view_tournament().
  bool _viewsTournament(String? id) => _ownsTournament(id) || _grant(id) != null;

  @override
  Future<Map<String, TournamentAccessLevel>> myTournamentGrants() async => {...?tournamentGrants[session.email]};

  @override
  Future<List<TournamentAccess>> tournamentAccessList(String tournamentId) async {
    if (!_ownsTournament(tournamentId)) return const [];
    return [
      for (final MapEntry(key: email, value: (role, _, _)) in users.entries)
        if (role != null && role != StaffRole.master && role != StaffRole.tournamentSecretary)
          TournamentAccess(userId: 'u-$email', email: email, role: role, level: tournamentGrants[email]?[tournamentId]),
    ];
  }

  @override
  Future<void> setTournamentAccess(String tournamentId, String userId, TournamentAccessLevel? level) async {
    if (!_ownsTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final email = userId.substring(2);
    final role = users[email]?.$1;
    if (role == null) throw const AppException('Không tìm thấy tài khoản quản trị.');
    if (role == StaffRole.master || role == StaffRole.tournamentSecretary) {
      throw const AppException('Tài khoản admin Liên đoàn và thư ký giải đã có quyền với giải đấu, không cần cấp thêm.');
    }
    final grants = tournamentGrants.putIfAbsent(email, () => {});
    if (level == null) {
      grants.remove(tournamentId);
    } else {
      grants[tournamentId] = level;
    }
  }

  @override
  Future<String> uploadRegulation(PickedFile file) async => 'regulations/x.pdf';

  @override
  Future<void> saveCertificateSetup(String tournamentId, CertificatePrintLayout layout, String? formPath) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    tournamentList[i] = tournamentList[i]
        .copyWith(certificatePrint: layout, certificateFormPath: formPath, clearCertificateForm: formPath == null);
  }

  @override
  Future<void> setMedalTallyHidden(String tournamentId, bool hidden) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    tournamentList[i] = tournamentList[i].copyWith(medalTallyHidden: hidden);
  }

  /// "Lịch thi đấu" as saved, by tournament.
  final schedules = <String, TournamentSchedule>{};

  @override
  Future<TournamentSchedule?> tournamentSchedule(String tournamentId) async {
    final s = schedules[tournamentId];
    if (s == null) return null;
    // like the server: published, or read by the tournament's staff
    return s.published || _managesTournament(tournamentId) || _grant(tournamentId) != null || session.matTournamentId == tournamentId ? s : null;
  }

  @override
  Future<void> saveTournamentSchedule(TournamentSchedule schedule) async {
    if (!_managesTournament(schedule.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    schedules[schedule.tournamentId] = TournamentSchedule(
      tournamentId: schedule.tournamentId,
      settings: schedule.settings,
      slots: schedule.slots,
      publishedAt: schedules[schedule.tournamentId]?.publishedAt,
    );
  }

  @override
  Future<void> setSchedulePublished(String tournamentId, bool published) async {
    final s = schedules[tournamentId];
    if (s == null || !_managesTournament(tournamentId)) throw const AppException('Hãy lưu lịch thi đấu trước khi công bố.');
    schedules[tournamentId] = s.copyWith(publishedAt: published ? DateTime.now() : null, clearPublished: !published);
  }

  @override
  Future<String> uploadCertificateForm(String tournamentId, PickedFile file) async => 'certificate-forms/$tournamentId/${_next('form')}.jpg';

  /// The federation's forms as saved, and the next certificate number per year.
  final certificateFormMap = <CertificateFormKind, CertificateFormSetting>{};
  final certificateSeries = <int, int>{};

  // ---- the book of decision numbers and clubs' tournament requests
  final decisionList = <DecisionNumber>[];
  final decisionSeries = <int, int>{};
  final tournamentRequestList = <TournamentRequest>[];
  bool get _requestsFor => !_staff && (session.club?.fullAccess ?? false);

  @override
  Future<List<DecisionNumber>> decisionNumbers() async => _viewsExams
      ? ([...decisionList]..sort((a, b) => a.year != b.year ? b.year.compareTo(a.year) : b.number.compareTo(a.number)))
      : const [];

  @override
  Future<int?> decisionSeriesNext(int year) async => _viewsExams ? decisionSeries[year] : null;

  @override
  Future<DecisionNumber> issueDecisionNumber(String kind, String? refId, String title, int year) async {
    final own = (kind == DecisionKind.tournamentPlan || kind == DecisionKind.tournamentCommittee) && _ownsTournament(refId);
    if (!_managesExams && !own) throw _notAllowed;
    final had = refId == null ? null : decisionList.where((d) => d.kind == kind && d.refId == refId).firstOrNull;
    if (had != null) return had;
    var n = decisionSeries[year] ?? 1;
    while (decisionList.any((d) => d.year == year && d.number == n)) {
      n++;
    }
    final d = DecisionNumber(id: _next('dn'), year: year, number: n, kind: kind, refId: refId, title: title, issuedAt: DateTime.now());
    decisionList.add(d);
    decisionSeries[year] = n + 1;
    return d;
  }

  @override
  Future<void> setDecisionSeries(int year, int next) async {
    if (!_managesExams) throw _notAllowed;
    final used = decisionList.where((d) => d.year == year).fold(0, (m, d) => d.number > m ? d.number : m);
    if (next <= used) throw AppException('Số này đã được dùng trong năm (số lớn nhất đã cấp: $used): số tiếp theo phải lớn hơn.');
    decisionSeries[year] = next;
  }

  @override
  Future<DecisionNumber> renumberDecision(String id, int number) async {
    if (!_managesExams) throw _notAllowed;
    final i = decisionList.indexWhere((d) => d.id == id);
    final d = decisionList[i];
    if (decisionList.any((x) => x.id != id && x.year == d.year && x.number == number)) {
      throw const AppException('Số quyết định này đã được dùng trong năm: chọn số khác.');
    }
    final changed = DecisionNumber(id: d.id, year: d.year, number: number, kind: d.kind, refId: d.refId, title: d.title, issuedAt: d.issuedAt);
    decisionList[i] = changed;
    if ((decisionSeries[d.year] ?? 1) <= number) decisionSeries[d.year] = number + 1;
    for (final (j, r) in tournamentRequestList.indexed.toList()) {
      if (r.decisionId == id) tournamentRequestList[j] = r.copyWith(decisionNo: number);
    }
    return changed;
  }

  @override
  Future<List<TournamentRequest>> tournamentRequests() async => [
        for (final r in tournamentRequestList)
          if (_viewsExams || session.staffRole == StaffRole.tournamentSecretary || (!_staff && r.clubId == _club)) r,
      ];

  @override
  Future<void> saveTournamentRequest(TournamentRequest r) async {
    if (!_requestsFor || r.clubId != _club) throw _notAllowed;
    final fee = r.useWeb == true ? webPriceList.tournamentFee(r.expectedAthletes!) : null;
    if (r.id == null) {
      tournamentRequestList.insert(0, r.copyWith(id: _next('treq'), webFee: fee, createdAt: DateTime.now()));
      return;
    }
    final i = tournamentRequestList.indexWhere((x) => x.id == r.id);
    if (!tournamentRequestList[i].pending) throw const AppException('Tờ trình này đã được liên đoàn xử lý, không sửa được nữa.');
    final old = tournamentRequestList[i];
    tournamentRequestList[i] = r.copyWith(
        webFee: old.webFee != null && old.expectedAthletes == r.expectedAthletes ? old.webFee : fee, createdAt: old.createdAt);
  }

  @override
  Future<void> deleteTournamentRequest(String id) async {
    final r = tournamentRequestList.firstWhere((x) => x.id == id);
    if (!_requestsFor || r.clubId != _club || !r.pending) throw _notAllowed;
    tournamentRequestList.remove(r);
  }

  @override
  Future<TournamentRequest> decideTournamentRequest(String id, {required bool approve, String? reason, DateTime? date}) async {
    if (!_managesExams) throw _notAllowed;
    final i = tournamentRequestList.indexWhere((x) => x.id == id);
    final r = tournamentRequestList[i];
    if (!r.pending) throw const AppException('Tờ trình này đã được liên đoàn xử lý, không sửa được nữa.');
    final day = date ?? DateTime.now();
    final number = approve ? await issueDecisionNumber(DecisionKind.tournamentApproval, r.id, 'Cho phép tổ chức ${r.name}', day.year) : null;
    final changed = number != null
        ? r.copyWith(
            status: TournamentRequestStatus.approved,
            decisionId: number.id,
            decisionNo: number.number,
            decisionDate: DateTime(day.year, day.month, day.day),
          )
        : r.copyWith(status: TournamentRequestStatus.rejected, rejectReason: reason);
    tournamentRequestList[i] = changed;
    return changed;
  }

  final refereeList = <Referee>[];
  final tournamentRefereeMap = <String, List<TournamentReferee>>{};

  @override
  Future<List<Referee>> referees() async =>
      _viewsExams || tournamentList.any((t) => _managesTournament(t.id!)) ? [...refereeList] : const [];

  @override
  Future<void> saveReferee(Referee r) async {
    if (!_managesExams) throw _notAllowed;
    refereeList.removeWhere((x) => x.id == r.id);
    refereeList.add(Referee.fromJson({...r.toJson(), 'id': r.id ?? _next('referee')}));
  }

  @override
  Future<void> deleteReferee(String id) async {
    if (!_managesExams) throw _notAllowed;
    refereeList.removeWhere((x) => x.id == id);
  }

  @override
  Future<Map<String, List<TournamentReferee>>> tournamentReferees() async => {
        for (final e in tournamentRefereeMap.entries)
          if (_viewsExams || _viewsTournament(e.key)) e.key: [for (final p in e.value) TournamentReferee.fromJson(p.toJson())],
      };

  @override
  Future<void> saveTournamentReferees(String tournamentId, List<TournamentReferee> people) async {
    if (!_managesTournament(tournamentId)) throw _notAllowed;
    tournamentRefereeMap[tournamentId] = [...people];
  }

  final tournamentReportMap = <String, TournamentReport>{};
  final reportPhotos = <String, Uint8List>{};

  @override
  Future<List<TournamentReport>> tournamentReports() async => [
        for (final r in tournamentReportMap.values)
          if (_viewsTournament(r.tournamentId) || (r.sent != null && _viewsExams)) r,
      ];

  @override
  Future<void> saveTournamentReport(String tournamentId, ReportContent content, {bool send = false}) async {
    if (!_managesTournament(tournamentId)) throw _notAllowed;
    final old = tournamentReportMap[tournamentId];
    final copy = ReportContent.fromJson(content.toJson());
    tournamentReportMap[tournamentId] = TournamentReport(
      tournamentId: tournamentId,
      draft: copy,
      sent: send ? copy : old?.sent,
      sentAt: send ? DateTime.now() : old?.sentAt,
    );
  }

  @override
  Future<String> uploadReportPhoto(String tournamentId, PickedFile file) async {
    final path = 'tournament-reports/$tournamentId/${_next('photo')}.jpg';
    reportPhotos[path] = file.bytes;
    return path;
  }

  @override
  Future<Uint8List?> documentBytes(String path) async => reportPhotos[path];

  final tournamentDecisionMap = <String, TournamentDecisions>{};

  @override
  Future<TournamentDecisions> tournamentDecisions(String tournamentId) async {
    final t = tournamentList.firstWhere((x) => x.id == tournamentId);
    final kept = tournamentDecisionMap[tournamentId];
    return TournamentDecisions(planNo: t.decisionNo, committee: kept?.committee ?? const [], committeeNo: kept?.committeeNo);
  }

  @override
  Future<void> saveTournamentDecisions(String tournamentId, TournamentDecisions d) async {
    if (!_ownsTournament(tournamentId)) throw _notAllowed;
    tournamentDecisionMap[tournamentId] = d;
    final i = tournamentList.indexWhere((x) => x.id == tournamentId);
    final t = tournamentList[i];
    tournamentList[i] = Tournament.fromJson({...t.toJson(), 'id': t.id, 'decision_no': d.toJson()['decision_no']});
  }

  @override
  Future<void> linkTournamentRequest(String id, String tournamentId) async {
    final i = tournamentRequestList.indexWhere((x) => x.id == id);
    tournamentRequestList[i] = tournamentRequestList[i].copyWith(tournamentId: tournamentId);
  }
  bool get _managesExams => session.staffRole == StaffRole.master || session.staffRole == StaffRole.accountant;
  bool get _viewsExams => _managesExams || const {StaffRole.generalSecretary, StaffRole.president}.contains(session.staffRole);
  static const _notAllowed = AppException('Bạn không có quyền thực hiện thao tác này.');

  @override
  Future<List<CertificateFormSetting>> certificateForms() async => _viewsExams ? [...certificateFormMap.values] : const [];

  @override
  Future<void> saveCertificateForm(CertificateFormKind kind, CertificatePrintLayout layout, String? formPath) async {
    if (!_managesExams) throw _notAllowed;
    certificateFormMap[kind] = CertificateFormSetting(kind: kind, layout: layout, formPath: formPath);
  }

  @override
  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file) async =>
      '${kind.folder}/${_next('form')}.png';

  @override
  Future<int?> certificateSeriesNext(int year) async => _viewsExams ? certificateSeries[year] : null;

  /// Made-up storage use, shown to masters only.
  int? storageBytes = 241 * 1024 * 1024;
  @override
  Future<int?> storageUsedBytes() async => session.staffRole == StaffRole.master ? storageBytes : null;

  @override
  Future<void> setCertificateSeries(int year, int next) async {
    if (!_managesExams) throw _notAllowed;
    var used = 0;
    for (final c in certificateList) {
      if (c.serialYear == year && c.serialNo! > used) used = c.serialNo!;
    }
    if (next <= used) throw AppException('Số này đã được dùng trong năm (số lớn nhất đã cấp: $used): số tiếp theo phải lớn hơn.');
    certificateSeries[year] = next;
  }

  /// Like the RPC: the next numbers of [year] to the valid belt certificates without one, in order.
  @override
  Future<Map<String, int>> numberBeltCertificates(List<String> codes, int year) async {
    if (!_managesExams) throw _notAllowed;
    var n = certificateSeries[year];
    for (final code in codes) {
      final i = certificateList.indexWhere((c) => c.code == code && c.forBelt && !c.revoked && c.serialNo == null);
      if (i < 0) continue;
      if (n == null) {
        throw const AppException(
            'Chưa có số tiếp theo của sổ cấp giấy chứng nhận năm này: bấm "Đặt số tiếp theo" và nhập số kế tiếp trong sổ của liên đoàn.');
      }
      final c = certificateList[i];
      certificateList[i] = Certificate(
        code: c.code,
        forBelt: c.forBelt,
        sourceId: c.sourceId,
        athleteId: c.athleteId,
        clubId: c.clubId,
        fullName: c.fullName,
        gender: c.gender,
        birthYear: c.birthYear,
        clubName: c.clubName,
        portraitPath: c.portraitPath,
        eventName: c.eventName,
        eventDate: c.eventDate,
        detail: c.detail,
        issuer: c.issuer,
        issuedOn: c.issuedOn,
        signerName: c.signerName,
        signerTitle: c.signerTitle,
        revoked: c.revoked,
        feePending: c.feePending,
        resultId: c.resultId,
        serialNo: n,
        serialYear: year,
      );
      n++;
    }
    if (n != null) certificateSeries[year] = n;
    return {for (final c in certificateList) if (codes.contains(c.code) && c.forBelt && c.serialNo != null) c.code: c.serialNo!};
  }

  @override
  Future<void> saveExamRecognition(String examId, String? number, DateTime? date) async {
    if (!_managesExams) throw _notAllowed;
    final i = examList.indexWhere((e) => e.id == examId);
    final e = examList[i];
    examList[i] = BeltExam(
      id: e.id,
      name: e.name,
      examDate: e.examDate,
      location: e.location,
      examTime: e.examTime,
      commune: e.commune,
      decisionNo: e.decisionNo,
      registrationDeadline: e.registrationDeadline,
      note: e.note,
      clubId: e.clubId,
      guestClubIds: e.guestClubIds,
      status: e.status,
      resultsDue: e.resultsDue,
      confirmedAt: e.confirmedAt,
      adminNote: e.adminNote,
      recognitionNo: number,
      recognitionDate: date,
      judges: e.judges,
      proposedJudges: e.proposedJudges,
      entryFee: e.entryFee,
    );
  }

  @override
  Future<void> saveExamBoard(String examId, List<ExamJudge> judges, String? decisionNo) async {
    if (!_managesExams) throw _notAllowed;
    final i = examList.indexWhere((e) => e.id == examId);
    final no = decisionNo?.trim();
    final e = examList[i];
    examList[i] = BeltExam(
      id: e.id,
      name: e.name,
      examDate: e.examDate,
      location: e.location,
      examTime: e.examTime,
      commune: e.commune,
      decisionNo: no == null || no.isEmpty ? null : no,
      registrationDeadline: e.registrationDeadline,
      note: e.note,
      clubId: e.clubId,
      guestClubIds: e.guestClubIds,
      status: e.status,
      resultsDue: e.resultsDue,
      confirmedAt: e.confirmedAt,
      adminNote: e.adminNote,
      recognitionNo: e.recognitionNo,
      recognitionDate: e.recognitionDate,
      judges: judges,
      proposedJudges: e.proposedJudges,
      entryFee: e.entryFee,
    );
  }
  @override
  Future<String?> regulationUrl(String path) async => null;

  final resultList = <TournamentResult>[];
  @override
  Future<List<TournamentResult>> tournamentResults() async => [...resultList];
  @override
  Future<void> saveTournamentResult(TournamentResult r, {String? id}) async {
    // like entered_at: set on insert, kept when the row is changed
    final was = id == null ? null : resultList.where((x) => x.id == id).firstOrNull;
    if (id != null) bracketResultIds.remove(id);
    resultList.removeWhere((x) => x.id == id || (x.tournamentId == r.tournamentId && x.category == r.category && x.place == r.place));
    resultList.add(TournamentResult(
      id: id ?? _next('res'),
      tournamentId: r.tournamentId,
      category: r.category,
      place: r.place,
      registrationId: r.registrationId,
      clubId: r.clubId,
      fullName: r.fullName,
      clubName: r.clubId == null ? null : clubList.where((c) => c.id == r.clubId).firstOrNull?.name,
      enteredAt: was?.enteredAt ?? DateTime.now(),
    ));
  }

  @override
  Future<void> deleteTournamentResult(String id) async => resultList.removeWhere((r) => r.id == id);
  /// Like the RPC, simplified: one medal per profile result and one certificate per result (a team
  /// gets one, not one per member); a later run revives the same codes.
  @override
  Future<int> publishTournamentResults(String tournamentId) async {
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    if (i < 0) return 0;
    final t = tournamentList[i];
    tournamentList[i] = t.copyWith(resultsPublishedAt: DateTime.now());
    final results = resultList.where((r) => r.tournamentId == tournamentId).toList();
    for (final r in results) {
      final label = switch (r.medal) { Medal.gold => 'Huy chương Vàng', Medal.silver => 'Huy chương Bạc', _ => 'Huy chương Đồng' };
      if (r.athleteId != null && r.clubId != null) {
        achievementList
          ..removeWhere((a) => a.id == 'pub-${r.id}')
          ..add(Achievement(
            id: 'pub-${r.id}',
            athleteId: r.athleteId!,
            clubId: r.clubId!,
            tournamentId: tournamentId,
            eventName: t.name,
            category: r.category,
            medal: r.medal,
            achievedOn: t.startDate,
            verified: true,
          ));
      }
      certificateList
        ..removeWhere((c) => !c.forBelt && c.sourceId == r.id)
        ..add(Certificate(
          code: 'GIAI${r.id!.toUpperCase().padLeft(8, '0')}',
          forBelt: false,
          sourceId: r.id,
          resultId: r.id,
          athleteId: r.athleteId,
          clubId: r.clubId,
          fullName: r.fullName,
          clubName: r.clubName,
          eventName: t.name,
          eventDate: t.startDate,
          detail: '$label – ${r.category}',
          issuer: kFederationName,
          issuedOn: DateTime.now(),
        ));
    }
    return results.length;
  }

  /// Like the RPC: the medals the update wrote leave the profiles; the certificates go (the server
  /// revokes them, so their QR page says so).
  @override
  Future<int> unpublishTournamentResults(String tournamentId) async {
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    if (i < 0) throw Exception('tournament_not_found');
    if (tournamentList[i].resultsPublishedAt == null) throw Exception('results_not_published');
    tournamentList[i] = tournamentList[i].copyWith(clearResultsPublished: true);
    final ids = {for (final r in resultList) if (r.tournamentId == tournamentId) r.id};
    achievementList.removeWhere((a) => a.id != null && a.id!.startsWith('pub-') && ids.contains(a.id!.substring(4)));
    final before = certificateList.length;
    certificateList.removeWhere((c) => !c.forBelt && !c.revoked && ids.contains(c.resultId));
    return before - certificateList.length;
  }

  /// Print marks per tournament, by print key.
  final printMarks = <String, Map<String, DateTime>>{};
  @override
  Future<Map<String, DateTime>> certificatePrints(String tournamentId) async => {...?printMarks[tournamentId]};
  @override
  Future<void> markCertificatesPrinted(String tournamentId, Iterable<String> keys) async {
    final marks = printMarks.putIfAbsent(tournamentId, () => {});
    for (final k in keys) {
      marks.putIfAbsent(k, DateTime.now);
    }
  }

  @override
  Future<void> unmarkCertificatesPrinted(String tournamentId, Iterable<String> keys) async =>
      printMarks[tournamentId]?.removeWhere((k, _) => keys.contains(k));

  // brackets: mirrors SQL draw_bracket(), arrange_bracket(), set_bracket_bout()
  final bracketList = <TournamentBracket>[];

  /// Seeds for the next draws (random once these run out); previews set them for a known draw.
  final bracketSeeds = <int>[];

  /// Mirrors SQL can_manage_tournament().
  bool _managesTournament(String? id) => _ownsTournament(id) || _grant(id) == TournamentAccessLevel.edit;

  String? _unitOf(String tournamentId, String clubId) =>
      unitList.where((u) => u.tournamentId == tournamentId && u.clubId == clubId).firstOrNull?.unitName ??
      clubList.where((c) => c.id == clubId).firstOrNull?.name;

  /// Mirrors SQL bracket_entrants().
  List<BracketEntrant> bracketEntrantsOf(Tournament t, String category) {
    final regs = registrationList.where((r) => r.tournamentId == t.id && r.category == category && !r.isCoach).toList();
    if (!t.isTeam(category)) {
      return [
        for (final r in regs)
          BracketEntrant(
            registrationId: r.id,
            registrationIds: [?r.id],
            clubId: r.clubId,
            name: r.fullName,
            unit: _unitOf(t.id!, r.clubId),
            seed: _seedOf(r.id, category),
          ),
      ];
    }
    final teams = <String, List<Registration>>{};
    for (final r in regs) {
      teams.putIfAbsent(r.teamKey, () => []).add(r);
    }
    return [
      for (final members in teams.values)
        BracketEntrant(
          registrationId: members.first.id,
          registrationIds: [for (final m in members) ?m.id],
          clubId: members.first.clubId,
          name: 'Đồng đội ${_unitOf(t.id!, members.first.clubId) ?? ''}'
              '${(members.first.teamNo ?? 1) > 1 ? ' (đội ${members.first.teamNo})' : ''}',
          unit: _unitOf(t.id!, members.first.clubId),
          teamNo: members.first.teamNo ?? 1,
          members: [for (final m in members) m.fullName],
          seed: [for (final m in members) ?_seedOf(m.id, category)].fold<int?>(null, (a, b) => a == null || b < a ? b : a),
        ),
    ];
  }

  /// Like bracket_entrants: a seed counts in the category it was given in.
  int? _seedOf(String? registrationId, String category) =>
      entrySeedList.where((s) => s.registrationId == registrationId && s.category == category).firstOrNull?.seed;

  TournamentBracket _bracket(String id) =>
      bracketList.where((b) => b.id == id).firstOrNull ?? (throw const AppException('Sơ đồ không còn tồn tại. Hãy tải lại trang.'));

  void _putBracket(TournamentBracket b) {
    final i = bracketList.indexWhere((x) => x.id == b.id);
    if (i < 0) {
      bracketList.add(b);
    } else {
      bracketList[i] = b;
    }
  }

  @override
  Future<List<BracketInfo>> bracketInfos() async => [
        for (final b in bracketList)
          if (_readsBracket(b)) BracketInfo(id: b.id, tournamentId: b.tournamentId, category: b.category, publishedAt: b.publishedAt),
      ];

  @override
  Future<List<TournamentBracket>> tournamentBrackets(String tournamentId) async =>
      bracketList.where((b) => b.tournamentId == tournamentId && _readsBracket(b)).toList();

  /// Mirrors tournament_brackets_read: the tournament's viewers, or once published a club account
  /// of a unit with entries in it. Visitors never.
  bool _readsBracket(TournamentBracket b) =>
      (_staff && _viewsTournament(b.tournamentId)) ||
      _matCategories(b.tournamentId).contains(b.category) ||
      (b.publishedAt != null && _club != null && registrationList.any((r) => r.tournamentId == b.tournamentId && r.clubId == _club));

  @override
  Future<String> drawBracket(String tournamentId, String category, BracketMode mode) async {
    if (!_managesTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final t = tournamentList.firstWhere((t) => t.id == tournamentId);
    if (!t.categories.contains(category)) throw const AppException('Nội dung thi đấu không thuộc giải đấu đã chọn.');
    final entrants = bracketEntrantsOf(t, category);
    if (entrants.isEmpty) throw const AppException('Nội dung này chưa có VĐV nào đăng ký, chưa bốc thăm được.');
    final old = bracketList.where((b) => b.tournamentId == tournamentId && b.category == category).firstOrNull;
    if (old != null && session.staffRole != StaffRole.master) {
      if (old.results.isNotEmpty) throw const AppException('Sơ đồ đã có kết quả trận đấu: chỉ Master mới bốc thăm lại được.');
      Set<String> regs(List<BracketEntrant> list) => {for (final e in list) ...e.registrationIds};
      final a = regs(old.entrants);
      final b = regs(entrants);
      if (a.length == b.length && a.containsAll(b)) {
        throw const AppException('Danh sách VĐV không đổi từ lần bốc thăm trước: chỉ Master mới bốc thăm lại được.');
      }
    }
    final seed = bracketSeeds.isNotEmpty ? bracketSeeds.removeAt(0) : 1 + DateTime.now().microsecondsSinceEpoch % 2147483646;
    final b = TournamentBracket(
      id: old?.id ?? _next('br'),
      tournamentId: tournamentId,
      category: category,
      mode: mode,
      entrants: entrants,
      seed: seed,
      drawNo: (old?.drawNo ?? 0) + 1,
      drawnAt: DateTime.now(),
      updatedAt: DateTime.now(),
      publishedAt: old?.publishedAt,
    );
    _putBracket(b);
    return b.id;
  }

  @override
  Future<String> importSetBracket(String tournamentId, String category, List<String?> registrationIds) async {
    // like import_set_bracket: every entrant once, by any of its registrations
    if (!_managesTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final t = tournamentList.firstWhere((t) => t.id == tournamentId);
    final entrants = bracketEntrantsOf(t, category);
    const mismatch = AppException('Sơ đồ của SET không khớp với danh sách đăng ký trên web: sửa cho khớp, xuất lại từ SET rồi nhập lại.');
    if (entrants.isEmpty || registrationIds.length != bracketSize(entrants.length)) throw mismatch;
    final slots = <int?>[
      for (final r in registrationIds) r == null ? null : entrants.indexWhere((e) => e.registrationIds.contains(r)),
    ];
    if (slots.contains(-1) || checkSlots(slots, entrants.length) != null) throw mismatch;
    final old = bracketList.where((b) => b.tournamentId == tournamentId && b.category == category).firstOrNull;
    if (old != null && old.results.isNotEmpty && session.staffRole != StaffRole.master) {
      throw const AppException('Sơ đồ đã có kết quả trận đấu: chỉ Master mới bốc thăm lại được.');
    }
    final b = TournamentBracket(
      id: old?.id ?? _next('br'),
      tournamentId: tournamentId,
      category: category,
      mode: old?.mode ?? BracketMode.bronzePair,
      entrants: entrants,
      seed: 1,
      slots: slots,
      drawNo: (old?.drawNo ?? 0) + 1,
      drawnAt: DateTime.now(),
      updatedAt: DateTime.now(),
      publishedAt: old?.publishedAt,
      fromSet: true,
    );
    _putBracket(b);
    return b.id;
  }

  @override
  Future<void> arrangeBracket(String bracketId, List<int?>? slots) async {
    if (session.staffRole != StaffRole.master) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final b = _bracket(bracketId);
    if (slots != null && checkSlots(slots, b.entrants.length) != null) {
      throw const AppException('Sắp xếp chưa hợp lệ: mỗi VĐV đúng một vị trí và không có cặp hai vị trí miễn đấu.');
    }
    _putBracket(TournamentBracket(
      id: b.id,
      tournamentId: b.tournamentId,
      category: b.category,
      mode: b.mode,
      entrants: b.entrants,
      seed: b.seed,
      slots: slots,
      results: b.results,
      drawNo: b.drawNo,
      drawnAt: b.drawnAt,
      arrangedAt: slots == null ? null : DateTime.now(),
      fromSet: b.fromSet,
      updatedAt: DateTime.now(),
    ));
  }

  // ------------------------------------------------------------ Thư ký sàn

  final matAccountList = <MatAccount>[];
  final matPasswords = <String, String>{};

  /// Results written by syncBracketPodium (from_bracket); the others were entered by hand.
  final bracketResultIds = <String>{};

  /// Like my_mat_categories: the categories the schedule puts on the signed-in mat account's mat.
  Set<String> _matCategories(String? tournamentId) {
    if (session.role != SessionRole.mat || session.matTournamentId != tournamentId) return const {};
    return {for (final s in schedules[tournamentId]?.slots ?? const <ScheduleSlot>[]) if (s.mat == session.mat) s.category};
  }

  /// Like can_score_bracket.
  bool _scores(String tournamentId, String category) =>
      _managesTournament(tournamentId) ||
      (_matCategories(tournamentId).contains(category) &&
          tournamentList.firstWhere((t) => t.id == tournamentId).resultsPublishedAt == null);

  @override
  Future<List<MatAccount>> matAccounts(String tournamentId) async {
    if (!_managesTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    return matAccountList.where((m) => m.tournamentId == tournamentId).toList()..sort((a, b) => a.mat.compareTo(b.mat));
  }

  @override
  Future<String> createMatAccount(String tournamentId, int mat, String password) async {
    if (!_managesTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    if (mat < 1 || mat > 12) throw AppException.from(Exception('invalid_mat'));
    if (password.length < 8) throw AppException.from(Exception('weak_password'));
    if (matAccountList.any((m) => m.tournamentId == tournamentId && m.mat == mat)) throw AppException.from(Exception('mat_taken'));
    final login = 'san$mat-${tournamentId.length > 6 ? tournamentId.substring(0, 6) : tournamentId}';
    final id = _next('mat');
    matAccountList.add(MatAccount(userId: id, tournamentId: tournamentId, mat: mat, login: login));
    matPasswords[id] = password;
    return login;
  }

  @override
  Future<void> resetMatAccountPassword(String userId, String password) async {
    final m = matAccountList.firstWhere((m) => m.userId == userId);
    if (!_managesTournament(m.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    if (password.length < 8) throw AppException.from(Exception('weak_password'));
    matPasswords[userId] = password;
  }

  @override
  Future<void> removeMatAccount(String userId) async {
    final m = matAccountList.firstWhere((m) => m.userId == userId);
    if (!_managesTournament(m.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    matAccountList.remove(m);
    matPasswords.remove(userId);
  }

  @override
  Future<List<int>> syncBracketPodium(String bracketId, Map<int, int> places, {bool force = false}) async {
    final b = _bracket(bracketId);
    if (!_scores(b.tournamentId, b.category)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final forced = force && _managesTournament(b.tournamentId);
    final known = {for (final r in registrationList) ?r.id};
    final kept = <int>[];
    for (var place = 1; place <= 4; place++) {
      final cur = resultList.where((r) => r.tournamentId == b.tournamentId && r.category == b.category && r.place == place).firstOrNull;
      final byBracket = cur != null && bracketResultIds.contains(cur.id);
      final index = places[place];
      if (index == null) {
        if (cur != null && (byBracket || forced)) resultList.remove(cur);
        continue;
      }
      final e = b.entrants[index];
      final reg = [?e.registrationId, ...e.registrationIds].where(known.contains).firstOrNull;
      if (cur != null && !byBracket && !forced) {
        if (cur.registrationId != reg) kept.add(place);
        continue;
      }
      final id = cur?.id ?? _next('res');
      resultList.remove(cur);
      resultList.add(TournamentResult(
        id: id,
        tournamentId: b.tournamentId,
        category: b.category,
        place: place,
        registrationId: reg,
        clubId: e.clubId,
        fullName: e.name,
        clubName: e.clubId == null ? null : clubList.where((c) => c.id == e.clubId).firstOrNull?.name,
        enteredAt: cur?.enteredAt ?? DateTime.now(),
      ));
      bracketResultIds.add(id);
    }
    return kept;
  }

  @override
  Future<void> setBracketBout(String bracketId, String bout, BoutResult? result) async {
    final b = _bracket(bracketId);
    if (!_scores(b.tournamentId, b.category)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final results = {...b.results};
    if (result == null) {
      results.remove(bout);
    } else {
      results[bout] = result;
    }
    _putBracket(b.copyWith(results: results, updatedAt: DateTime.now()));
  }

  @override
  Future<void> setBracketMode(String bracketId, BracketMode mode) async {
    final b = _bracket(bracketId);
    if (!_managesTournament(b.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    _putBracket(b.copyWith(mode: mode, updatedAt: DateTime.now()));
  }

  @override
  Future<void> deleteBracket(String bracketId) async {
    if (session.staffRole != StaffRole.master) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    bracketList.removeWhere((b) => b.id == bracketId);
  }

  @override
  Future<void> setBracketsPublished(String tournamentId, bool published) async {
    if (!_managesTournament(tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final now = DateTime.now();
    for (final b in bracketList.where((b) => b.tournamentId == tournamentId).toList()) {
      _putBracket(published ? b.copyWith(publishedAt: b.publishedAt ?? now) : b.copyWith(unpublish: true));
    }
  }

  @override
  Future<List<Registration>> registrations({String? clubId}) async =>
      registrationList.where((r) => (_staff && (_viewsTournament(r.tournamentId) || _office)) || r.clubId == _club).toList();

  @override
  Future<void> saveRegistration(Registration r) async {
    // mirrors the loan rules of SQL validate_registration()
    bool lentTo(String athleteId, String clubId) => loanList.any(
        (l) => l.tournamentId == r.tournamentId && l.athleteId == athleteId && l.toClubId == clubId && l.isApproved);
    final profile = athleteList.where((a) => a.id != null && a.id == r.athleteId).firstOrNull;
    if (profile != null && profile.clubId != r.clubId && !lentTo(profile.id!, r.clubId)) {
      throw AppException.from(const PostgrestException(message: 'athlete_not_in_club'));
    }
    if (!r.isCoach && profile != null && loanList.any((l) =>
        l.tournamentId == r.tournamentId && l.athleteId == profile.id && l.toClubId != r.clubId && l.isApproved)) {
      throw AppException.from(const PostgrestException(message: 'athlete_on_loan'));
    }
    if (!r.isCoach && r.athleteId == null && !_ownsTournament(r.tournamentId)) {
      String key(String s) => foldVietnamese(s).replaceAll(RegExp('[^a-z0-9]'), '');
      bool same(Athlete a) => a.birthYear == r.birthYear && key(a.fullName) == key(r.fullName);
      final other = athleteList
          .where((a) => a.clubId != r.clubId && same(a) && !lentTo(a.id!, r.clubId))
          .where((_) => !athleteList.any((o) => o.clubId == r.clubId && same(o)))
          .firstOrNull;
      if (other != null) {
        final club = clubList.firstWhere((c) => c.id == other.clubId).name;
        throw AppException.from(PostgrestException(message: 'athlete_of_other_club', details: club));
      }
    }
    registrationList.add(Registration(
      id: _next('r'),
      tournamentId: r.tournamentId,
      clubId: r.clubId,
      athleteId: r.athleteId,
      fullName: r.fullName,
      birthYear: r.birthYear,
      gender: r.gender,
      category: r.category,
      createdAt: DateTime(2027, 1, 2),
      isCoach: r.isCoach,
      teamNo: r.isCoach ? null : r.teamNo,
      cardCode: 'CARD${registrationList.length + 1}',
    ));
  }

  @override
  Future<void> deleteRegistration(Registration r) async => registrationList.removeWhere((x) => x.id == r.id);

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async {
    final path = '$clubId/x.jpg'; // tests rely on this name
    athleteImages[path] = bytes;
    return path;
  }
  @override
  Future<void> removeImages(List<String> paths) async {}

  /// Pictures the tests put in the athletes' bucket, by path.
  final athleteImages = <String, Uint8List>{};

  @override
  Future<Uint8List?> athleteImageBytes(String path) async => athleteImages[path];

  /// Pictures of guest units by tournament id.
  final guestFiles = <String, List<GuestFile>>{};

  @override
  Future<List<GuestFile>> guestUnitFiles(String tournamentId) async => [...?guestFiles[tournamentId]];

  @override
  Future<int> deleteGuestUnitFiles(List<String> paths) async {
    if (session.staffRole != StaffRole.master) throw _notAllowed;
    var n = 0;
    for (final l in guestFiles.values) {
      final before = l.length;
      l.removeWhere((f) => paths.contains(f.path));
      n += before - l.length;
    }
    return n;
  }

  @override
  Future<void> setAthleteBirthDate(String athleteId, DateTime date) async {
    final i = athleteList.indexWhere((a) => a.id == athleteId);
    athleteList[i] = athleteList[i].copyWith(birthDate: date);
  }

  @override
  Future<void> setAthletePortrait(String athleteId, String path) async {
    final i = athleteList.indexWhere((a) => a.id == athleteId);
    if (i >= 0) athleteList[i] = athleteList[i].copyWith(portraitPath: path);
  }

  /// Files written with [putAthleteFile], by path (the clubs' e-certificate view copies).
  final athleteFiles = <String, Uint8List>{};

  @override
  Future<void> putAthleteFile(String path, Uint8List bytes, String mimeType) async => athleteFiles[path] = bytes;
  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {for (final p in paths) p: ?pictureUrls[p]};

  /// Addresses of private pictures by storage path; none by default.
  final pictureUrls = <String, String>{};

  // ---------------------------------------------------------------- staff & coaches

  @override
  Future<List<StaffMember>> staff() async => [
        for (final MapEntry(key: email, value: (role, _, _)) in users.entries)
          if (role != null)
            StaffMember(userId: 'u-$email', email: email, role: role, zalo: staffZalo[email], tournamentId: staffTournaments[email]),
      ];
  @override
  Future<void> createStaff(String login, String password, StaffRole role, {String? zalo, String? tournamentId}) async {
    final email = loginToEmail(login);
    users[email] = (role, null, null);
    staffZalo[email] = zalo;
    staffTournaments[email] = role == StaffRole.tournamentSecretary ? tournamentId : null;
  }

  @override
  Future<void> updateStaff(String userId, {required String? zalo, required String? tournamentId}) async {
    final email = userId.substring(2);
    staffZalo[email] = zalo;
    staffTournaments[email] = tournamentId;
  }
  @override
  Future<void> setStaffRole(String userId, StaffRole role) async {
    final email = userId.substring(2);
    final (old, club, name) = users[email]!;
    users[email] = (role, club, name);
    _audit('Đổi vai trò quản trị', loginName(email), '${old?.label} sang ${role.label}');
  }
  @override
  Future<void> removeStaff(String userId) async {}

  final resets = <String, String>{};
  @override
  Future<void> resetPassword(String userId, String password) async {
    resets[userId] = password;
    _audit('Đặt lại mật khẩu', loginName(userId.replaceFirst('u-', '')));
  }

  @override
  Future<List<Coach>> coaches() async => [
        for (final MapEntry(key: email, value: (role, club, name)) in users.entries)
          if (role == null)
            Coach(
              userId: 'u-$email',
              email: email,
              fullName: name!,
              clubId: club,
              active: true,
              position: guestTournaments.containsKey(email) ? null : positions[email] ?? MemberPosition.coach,
              fullAccess: !guestTournaments.containsKey(email),
              tournamentId: (guestTournaments[email] ?? '').isEmpty ? null : guestTournaments[email],
            ),
        ...tournamentAccountList,
      ];
  @override
  Future<void> updateCoach(
    String userId, {
    bool? active,
    String? clubId,
    String? fullName,
    String? phone,
    MemberPosition? position,
  }) async {}
  @override
  Future<void> removeCoach(String userId) async {
    // like trigger club_members_free_head_invite: the record of a removed account is free again
    for (final i in [...headInviteList]) {
      if (i.usedBy == userId) _replaceInvite(i.copyWith(free: true));
    }
  }

  /// Tournament-only accounts (scope 'tournament'), bound to a tournament.
  final tournamentAccountList = <Coach>[];

  @override
  Future<List<Coach>> tournamentAccounts(String tournamentId) async {
    if (!_ownsTournament(tournamentId) && session.staffRole != StaffRole.president) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    return [for (final a in tournamentAccountList) if (a.tournamentId == tournamentId) a];
  }

  Coach _ownedAccount(String userId) {
    final a = tournamentAccountList.firstWhere((a) => a.userId == userId);
    if (!_ownsTournament(a.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    return a;
  }

  @override
  Future<void> setTournamentAccountActive(String userId, bool active) async {
    final a = _ownedAccount(userId);
    tournamentAccountList[tournamentAccountList.indexOf(a)] = Coach(
      userId: a.userId,
      email: a.email,
      fullName: a.fullName,
      phone: a.phone,
      clubId: a.clubId,
      active: active,
      fullAccess: false,
      tournamentId: a.tournamentId,
    );
  }

  @override
  Future<void> removeTournamentAccount(String userId) async => tournamentAccountList.remove(_ownedAccount(userId));

  final unitList = <TournamentUnit>[];
  @override
  Future<List<TournamentUnit>> tournamentUnits() async => [...unitList];

  @override
  Future<String> setTournamentUnitName(String tournamentId, String clubId, String? name) async {
    final t = tournamentList.firstWhere((t) => t.id == tournamentId);
    if (!_ownsTournament(tournamentId) && !(clubId == _club && t.isOpen)) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final club = clubList.firstWhere((c) => c.id == clubId).name;
    final v = (name ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    unitList.removeWhere((u) => u.tournamentId == tournamentId && u.clubId == clubId);
    if (v.isNotEmpty && v.toLowerCase() != club.toLowerCase()) {
      unitList.add(TournamentUnit(tournamentId: tournamentId, clubId: clubId, unitName: v));
      return v;
    }
    return club;
  }

  final officialFiles = <String>[];
  @override
  Future<String> uploadOfficialFile(String clubId, PickedFile file) async {
    final path = 'officials/$clubId/${_next('f')}-${file.name}';
    officialFiles.add(path);
    return path;
  }

  final boardList = <BoardMember>[
    const BoardMember(id: 'b1', fullName: 'Nguyễn Chủ Tịch', title: 'Chủ tịch', workplace: 'Sở VHTTDL', phone: '0900 000 001'),
  ];
  @override
  Future<List<BoardMember>> boardMembers() async => [
        for (final b in boardList)
          BoardMember(
            id: b.id,
            fullName: b.fullName,
            title: b.title,
            workplace: b.workplace,
            phone: _boardPhone ? b.phone : null,
            photoPath: b.photoPath,
            sortOrder: b.sortOrder,
            qualification: _seesBoard ? b.qualification : null,
            qualificationPaths: _seesBoard ? b.qualificationPaths : const [],
            birthYear: b.birthYear,
            residence: _seesBoard ? b.residence : null,
            ethnicity: _seesBoard ? b.ethnicity : null,
            religion: _seesBoard ? b.religion : null,
            hometown: _seesBoard ? b.hometown : null,
            education: _seesBoard ? b.education : null,
            occupation: _seesBoard ? b.occupation : null,
            standingCommittee: b.standingCommittee,
          ),
      ];

  /// Masters, the general secretary and the accountant keep the board (SQL cap board).
  bool get _keepsBoard => const {StaffRole.master, StaffRole.generalSecretary, StaffRole.accountant}.contains(session.staffRole);

  /// The keepers and the president see all of it (SQL cap view_board).
  bool get _seesBoard => _keepsBoard || session.staffRole == StaffRole.president;

  /// Staff and Trưởng CLB accounts see board phones.
  bool get _boardPhone =>
      session.role == SessionRole.staff || (session.club?.fullAccess == true && session.club?.position == MemberPosition.clubHead);

  @override
  Future<void> saveBoardMember(BoardMember member) async {
    if (!_keepsBoard) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    boardList.removeWhere((b) => b.id == member.id);
    boardList.add(BoardMember.fromJson({...member.toJson(), 'id': member.id ?? _next('b')}));
  }

  final boardFiles = <String>[];
  @override
  Future<String> uploadBoardFile(PickedFile file) async {
    final path = 'board/${_next('f')}-${file.name}';
    boardFiles.add(path);
    return path;
  }

  final removedDocumentFiles = <String>[];
  @override
  Future<void> removeDocumentFiles(List<String> paths) async => removedDocumentFiles.addAll(paths);

  final legalList = <LegalDocument>[];
  @override
  Future<List<LegalDocument>> legalDocuments() async => [...legalList];
  @override
  Future<void> saveLegalDocument(LegalDocument doc) async {
    final role = session.staffRole;
    if (role != StaffRole.master && role != StaffRole.generalSecretary) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final saved = LegalDocument(
      id: doc.id ?? _next('l'),
      title: doc.title,
      note: doc.note,
      filePath: doc.filePath,
      fileName: doc.fileName,
      sortOrder: doc.sortOrder,
    );
    legalList
      ..removeWhere((d) => d.id == saved.id)
      ..add(saved);
  }

  @override
  Future<void> deleteLegalDocument(LegalDocument doc) async {
    legalList.removeWhere((d) => d.id == doc.id);
    removedDocumentFiles.add(doc.filePath);
  }

  @override
  Future<String> uploadLegalFile(PickedFile file) async => 'legal/${_next('f')}-${file.name}';

  var wording = const FormWording();
  @override
  Future<FormWording> formWording() async => wording;
  @override
  Future<void> saveFormWording(Map<FormPassage, String?> changes) async {
    if (!_admin && session.staffRole != StaffRole.accountant) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final next = wording.withChanges(changes);
    wording = FormWording(next.texts, {for (final p in next.texts.keys) p: DateTime.now()});
  }

  final sponsorList = <Sponsor>[];
  @override
  Future<List<Sponsor>> sponsors() async =>
      [for (final s in sponsorList) if (_admin || s.visibleAt(DateTime.now())) s]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  @override
  Future<void> saveSponsor(Sponsor sponsor) async {
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    sponsorList
      ..removeWhere((s) => s.id != null && s.id == sponsor.id)
      ..add(Sponsor.fromJson({...sponsor.toJson(), 'id': sponsor.id ?? _next('sp')}));
  }

  @override
  Future<void> deleteSponsor(String id) async => sponsorList.removeWhere((s) => s.id == id);

  final guideVideoList = <GuideVideo>[];
  final removedGuideVideoFiles = <String>[];
  @override
  Future<List<GuideVideo>> guideVideos() async => [...guideVideoList];
  @override
  Future<void> saveGuideVideo(GuideVideo video) async {
    // RLS: has_cap('guide_videos') is true for masters only
    if (session.staffRole != StaffRole.master) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final j = video.toJson();
    final saved = GuideVideo(
      id: video.id ?? _next('v'),
      title: j['title'] as String,
      note: j['note'] as String?,
      videoPath: j['video_path'] as String?,
      fileName: j['file_name'] as String?,
      videoUrl: j['video_url'] as String?,
      sortOrder: video.sortOrder,
      createdAt: DateTime(2026, 12, 9),
      placement: video.placement,
    );
    if ((saved.videoPath == null) == (saved.videoUrl == null)) throw const AppException('guide_videos_one_source');
    guideVideoList
      ..removeWhere((v) => v.id == saved.id)
      ..add(saved);
  }

  @override
  Future<void> deleteGuideVideo(GuideVideo video) async {
    guideVideoList.removeWhere((v) => v.id == video.id);
    if (video.videoPath != null) removedGuideVideoFiles.add(video.videoPath!);
  }

  @override
  Future<String> uploadGuideVideo(PickedFile file) async =>
      '${_next('gv')}.${file.name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'mp4'}';
  @override
  Future<void> removeGuideVideoFiles(List<String> paths) async => removedGuideVideoFiles.addAll(paths);
  @override
  String guideVideoUrl(String path) => 'https://example.invalid/guide-videos/$path';

  @override
  Future<void> deleteBoardMember(String id) async => boardList.removeWhere((b) => b.id == id);

  @override
  Future<List<MemberSearchResult>> searchMembers(String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    return [
      for (final a in athleteList)
        if (a.fullName.toLowerCase().contains(q))
          MemberSearchResult(
            id: a.id!,
            fullName: a.fullName,
            position: a.position,
            // like the server: visitors get no birth year and no portrait
            birthYear: session.role == SessionRole.none ? null : a.birthYear,
            gender: a.gender,
            clubName: clubList.firstWhere((c) => c.id == a.clubId).name,
            beltRank: a.beltRank,
            phone: session.role == SessionRole.none ? null : a.phone,
            achievements: achievementList.where((x) => x.athleteId == a.id).toList(),
          ),
    ];
  }

  /// search_tournament_athletes: athletes entered in any tournament, one per profile (else name and
  /// birth year), with the results entered for them.
  @override
  Future<List<TournamentAthlete>> searchTournamentAthletes(String query) async {
    final q = foldVietnamese(query.trim());
    if (q.length < 2) return const [];
    String unit(Registration r) => clubList.firstWhere((c) => c.id == r.clubId, orElse: () => Club(id: r.clubId, name: '')).name;
    final people = <String, List<Registration>>{};
    for (final r in registrationList.where((r) => !r.isCoach)) {
      people.putIfAbsent(r.athleteId ?? '${foldVietnamese(r.fullName)}:${r.birthYear}', () => []).add(r);
    }
    return [
      for (final MapEntry(:key, value: regs) in people.entries)
        if (regs.any((r) => foldVietnamese(r.fullName).contains(q) || foldVietnamese(unit(r)).contains(q)))
          TournamentAthlete(
            key: key,
            fullName: regs.last.fullName,
            birthYear: session.role == SessionRole.none ? null : regs.last.birthYear,
            gender: regs.last.gender,
            unitName: unit(regs.last),
            portraitPath: session.role == SessionRole.none ? null : regs.map((r) => r.portraitPath).nonNulls.lastOrNull,
            tournaments: [
              for (final t in tournamentList)
                if (regs.any((r) => r.tournamentId == t.id))
                  TournamentEntrySummary(
                    name: t.name,
                    startDate: t.startDate,
                    unitName: unit(regs.firstWhere((r) => r.tournamentId == t.id)),
                    categories: {for (final r in regs) if (r.tournamentId == t.id) r.category}.toList(),
                  ),
            ],
            results: [
              for (final x in resultList)
                if (regs.any((r) => r.id == x.registrationId))
                  PublishedResult(
                    eventName: tournamentList.firstWhere((t) => t.id == x.tournamentId).name,
                    detail: '${x.medal.label} – ${x.category}',
                    code: 'QR-${x.id}',
                  ),
            ],
          ),
    ];
  }

  // ---------------------------------------------------------------- athlete loans

  final loanList = <AthleteLoan>[];

  @override
  Future<List<AthleteLoan>> athleteLoans({String? tournamentId}) async => [
        for (final l in loanList.reversed)
          if ((tournamentId == null || l.tournamentId == tournamentId) &&
              (l.fromClubId == _club || l.toClubId == _club || (_staff && _viewsTournament(l.tournamentId))))
            l,
      ];

  @override
  Future<void> requestAthleteLoan({required String tournamentId, required String athleteId, String? toClubId, String? note}) async {
    final staff = _ownsTournament(tournamentId) || _grant(tournamentId) == TournamentAccessLevel.edit;
    final to = staff ? (toClubId ?? _club) : _club;
    if (to == null) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final a = athleteList.where((x) => x.id == athleteId).firstOrNull;
    if (a == null) throw AppException.from(const PostgrestException(message: 'athlete_not_found'));
    if (a.clubId == to) throw AppException.from(const PostgrestException(message: 'athlete_in_own_club'));
    if (registrationList.any((r) => r.tournamentId == tournamentId && r.athleteId == athleteId && r.clubId != to)) {
      throw AppException.from(const PostgrestException(message: 'athlete_already_registered'));
    }
    if (loanList.any((l) => l.tournamentId == tournamentId && l.athleteId == athleteId && l.status != LoanStatus.rejected)) {
      throw AppException.from(const PostgrestException(message: 'duplicate key value violates "athlete_loans_one_active"'));
    }
    loanList.add(AthleteLoan(
      id: _next('l'),
      tournamentId: tournamentId,
      athleteId: athleteId,
      fromClubId: a.clubId,
      toClubId: to,
      fromClubName: _clubName(a.clubId),
      toClubName: _clubName(to),
      note: note == null || note.isEmpty ? null : note,
      fullName: a.fullName,
      birthYear: a.birthYear,
      gender: a.gender,
      portraitPath: a.portraitPath,
      beltRank: a.beltRank,
    ));
  }

  @override
  Future<void> decideAthleteLoan(String loanId, {required bool approve}) async {
    final i = loanList.indexWhere((l) => l.id == loanId);
    if (i < 0) throw AppException.from(const PostgrestException(message: 'loan_not_found'));
    final l = loanList[i];
    final homeClub = l.fromClubId == _club && (session.club?.fullAccess ?? false);
    if (!homeClub && !_ownsTournament(l.tournamentId)) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    if (!l.isPending) throw AppException.from(const PostgrestException(message: 'loan_decided'));
    loanList[i] = l.withStatus(approve ? LoanStatus.approved : LoanStatus.rejected);
  }

  @override
  Future<void> cancelAthleteLoan(String loanId) async {
    final l = loanList.where((x) => x.id == loanId).firstOrNull;
    if (l == null) throw AppException.from(const PostgrestException(message: 'loan_not_found'));
    if (registrationList.any((r) => r.tournamentId == l.tournamentId && r.athleteId == l.athleteId && r.clubId == l.toClubId)) {
      throw AppException.from(const PostgrestException(message: 'loan_in_use'));
    }
    loanList.remove(l);
  }

  // ---------------------------------------------------------------- news, exams, achievements, documents

  @override
  Future<List<Post>> posts() async => [...postList];
  @override
  Future<void> savePost(Post post) async {
    postList.removeWhere((p) => p.id == post.id);
    postList.insert(
        0, Post(id: post.id ?? _next('p'), title: post.title, category: post.category, pinned: post.pinned, linkUrl: post.linkUrl));
  }

  @override
  Future<void> deletePost(Post post) async => postList.removeWhere((p) => p.id == post.id);
  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) async => '$folder/x.jpg';
  @override
  String publicImageUrl(String path) => 'https://example.invalid/$path';

  @override
  Future<List<BeltExam>> beltExams() async => [...examList];
  @override
  Future<void> saveBeltExam(BeltExam exam) async {
    // the database keeps what the exam form never sends
    final old = examList.where((e) => e.id != null && e.id == exam.id).firstOrNull;
    examList.removeWhere((e) => e.id != null && e.id == exam.id);
    examList.add(BeltExam(
      id: exam.id ?? _next('e'),
      name: exam.name,
      examDate: exam.examDate,
      location: exam.location,
      examTime: exam.examTime,
      commune: exam.commune,
      decisionNo: exam.decisionNo,
      registrationDeadline: exam.registrationDeadline,
      note: exam.note,
      clubId: exam.clubId,
      guestClubIds: exam.clubId == null ? const [] : [for (final c in exam.guestClubIds.toSet()) if (c != exam.clubId) c],
      status: exam.status,
      resultsDue: exam.resultsDue,
      adminNote: exam.adminNote,
      proposedJudges: exam.proposedJudges,
      recognitionNo: old?.recognitionNo,
      recognitionDate: old?.recognitionDate,
      judges: old?.judges ?? const [],
      entryFee: old?.entryFee ?? kExamEntryFee,
    ));
  }

  @override
  Future<void> deleteBeltExam(String id) async => examList.removeWhere((e) => e.id == id);
  @override
  Future<ExamStats> examStats(String examId) async {
    final list = entryList.where((e) => e.examId == examId);
    return ExamStats(
      clubs: list.map((e) => e.clubId).toSet().length,
      entries: list.length,
      male: list.where((e) => e.gender == 'Nam').length,
      female: list.where((e) => e.gender == 'Nữ').length,
      passed: list.where((e) => e.result.passes).length,
      failed: list.where((e) => e.result == ExamResult.failed).length,
      top: list.where((e) => e.result == ExamResult.top).length,
      runnerUp: list.where((e) => e.result == ExamResult.runnerUp).length,
    );
  }

  /// Like the RPC: writes the new belt of passed members, issues their certificates and completes the
  /// exam. Check levels give neither, and certificates of other entries are withdrawn.
  @override
  Future<int> publishExamResults(String examId) async {
    final i = examList.indexWhere((e) => e.id == examId);
    if (i < 0) return 0;
    final exam = examList[i];
    examList[i] = exam.copyWith(status: ExamStatus.completed);
    final passed = entryList.where((e) => e.examId == examId && e.result.passes && !isExamCheckLevel(e.targetBelt)).toList();
    final others = {for (final e in entryList) if (e.examId == examId && !passed.contains(e)) e.id};
    certificateList.removeWhere((c) => c.forBelt && others.contains(c.sourceId));
    for (final e in passed) {
      final a = athleteList.indexWhere((x) => x.id == e.athleteId);
      if (a >= 0) athleteList[a] = athleteList[a].copyWith(beltRank: e.targetBelt);
      certificateList
        ..removeWhere((c) => c.forBelt && c.sourceId == e.id)
        ..add(Certificate(
          code: 'MAU${e.id!.toUpperCase().padLeft(9, '0')}',
          forBelt: true,
          sourceId: e.id,
          athleteId: e.athleteId,
          clubId: e.clubId,
          fullName: e.fullName,
          gender: e.gender,
          birthYear: e.birthYear,
          clubName: clubList.where((c) => c.id == e.clubId).firstOrNull?.name,
          eventName: exam.name,
          eventDate: exam.examDate,
          detail: 'Đạt ${e.targetBelt}${switch (e.result) {
            ExamResult.top => ' – Thủ khoa',
            ExamResult.runnerUp => ' – Á khoa',
            _ => '',
          }}',
          issuer: kFederationName,
          issuedOn: DateTime.now(),
        ));
    }
    return passed.length;
  }

  /// Like the RPC: belts back for entries holding a valid certificate of the exam (whatever their
  /// result says now) where unchanged since, certificates gone, the exam open again.
  @override
  Future<int> unpublishExamResults(String examId) async {
    final i = examList.indexWhere((e) => e.id == examId);
    if (i < 0 || examList[i].status != ExamStatus.completed) throw Exception('exam_not_completed');
    examList[i] = examList[i].copyWith(status: ExamStatus.confirmed);
    var n = 0;
    bool certified(BeltExamEntry e) => certificateList.any((c) => c.forBelt && !c.revoked && c.sourceId == e.id);
    for (final e in entryList.where((e) => e.examId == examId && !isExamCheckLevel(e.targetBelt) && certified(e)).toList()) {
      final a = athleteList.indexWhere((x) => x.id == e.athleteId && x.beltRank == e.targetBelt);
      if (a >= 0) {
        athleteList[a] = Athlete.fromJson({...athleteList[a].toJson(), 'id': athleteList[a].id, 'belt_rank': e.currentBelt});
        n++;
      }
      certificateList.removeWhere((c) => c.forBelt && c.sourceId == e.id);
    }
    return n;
  }

  final certificateList = <Certificate>[
    Certificate(
      code: 'AB12CD34EF56',
      forBelt: false,
      sourceId: 'x1',
      athleteId: 'a1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      clubName: 'Quang Trung Karate',
      eventName: 'Giải trẻ 2026',
      eventDate: DateTime(2026, 5, 2),
      detail: 'Huy chương Vàng · Kata cá nhân nam',
      issuer: 'Liên đoàn Karate tỉnh Lâm Đồng',
      issuedOn: DateTime(2026, 5, 3),
    ),
  ];
  @override
  Future<List<Certificate>> certificates() async => [...certificateList];
  @override
  Future<Certificate?> verifyCertificate(String code) async =>
      certificateList.where((c) => c.code == code.trim().toUpperCase()).firstOrNull;

  @override
  Future<CardCheck?> verifyCard(String code) async {
    final r = registrationList.where((r) => r.cardCode == code.trim().toUpperCase()).firstOrNull;
    if (r == null) return null;
    final t = tournamentList.where((t) => t.id == r.tournamentId).firstOrNull;
    return CardCheck(
      code: r.cardCode!,
      fullName: r.fullName,
      birthYear: r.birthYear,
      gender: r.gender,
      clubName: clubList.firstWhere((c) => c.id == r.clubId).name,
      official: r.isCoach,
      categories: [for (final x in registrationList) if (x.personKey == r.personKey) x.category],
      tournamentName: t?.name,
      startDate: t?.startDate,
      days: t?.days ?? 1,
      location: t?.location,
      feeConfirmed: feeList.any((f) => f.kind == FeeKind.tournament && f.eventId == r.tournamentId && f.clubId == r.clubId),
    );
  }

  final feeList = <FeeConfirmation>[];
  @override
  Future<List<FeeConfirmation>> feeConfirmations() async =>
      session.role == SessionRole.none ? const [] : feeList.where((f) => f.clubId == _club || _readsFee(f.kind, f.eventId)).toList();

  /// Tournament fees: masters and the thư ký giải only; belt-exam fees: who views exams (SQL
  /// fee_confirmations_read).
  bool _readsFee(FeeKind kind, String? eventId) =>
      _staff &&
      (kind == FeeKind.tournament
          ? _ownsTournament(eventId) || _office
          : const {StaffRole.master, StaffRole.accountant, StaffRole.generalSecretary, StaffRole.president}.contains(session.staffRole));

  @override
  Future<void> confirmFee(FeeConfirmation c) async {
    final role = session.staffRole;
    final allowed = c.kind == FeeKind.tournament ? _ownsTournament(c.eventId) || _office : (role == StaffRole.master || role == StaffRole.accountant);
    if (!allowed) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    feeList
      ..removeWhere((f) => f.kind == c.kind && f.eventId == c.eventId && f.clubId == c.clubId)
      ..add(FeeConfirmation(kind: c.kind, eventId: c.eventId, clubId: c.clubId, amount: c.amount, confirmedAt: DateTime(2027, 1, 3)));
  }

  @override
  Future<void> cancelFee(FeeKind kind, String eventId, String clubId) async =>
      feeList.removeWhere((f) => f.kind == kind && f.eventId == eventId && f.clubId == clubId);

  bool get _office => session.staffRole == StaffRole.master || session.staffRole == StaffRole.accountant;
  static const _denied = AppException('Bạn không có quyền thực hiện thao tác này.');

  @override
  Future<void> setExamJudgeLinksAllowed(String examId, bool allowed) async {
    if (session.staffRole != StaffRole.master) throw _denied;
    final i = examList.indexWhere((e) => e.id == examId);
    examList[i] = examList[i].copyWith(judgeLinks: allowed);
  }

  @override
  Future<void> saveExamEntryFee(String examId, int fee) async {
    if (!_office) throw _denied;
    final i = examList.indexWhere((e) => e.id == examId);
    examList[i] = examList[i].copyWith(entryFee: fee);
  }

  final accountList = <PaymentAccount>[];
  @override
  Future<List<PaymentAccount>> paymentAccounts() async => [...accountList];
  @override
  Future<void> savePaymentAccount(PaymentAccount a) async {
    if (!(a.tournamentId == null ? _office : _ownsTournament(a.tournamentId) || _office)) throw _denied;
    accountList
      ..removeWhere((x) => x.tournamentId == a.tournamentId)
      ..add(a);
  }

  final financeList = <FinanceEntry>[];
  var _financeId = 0;
  @override
  Future<List<FinanceEntry>> financeEntries() async => _office || session.staffRole == StaffRole.president ? [...financeList] : const [];
  @override
  Future<void> saveFinanceEntry(FinanceEntry e) async {
    if (!_office) throw _denied;
    financeList
      ..removeWhere((x) => x.id == e.id)
      ..add(FinanceEntry(
        id: e.id ?? 'fin${++_financeId}',
        kind: e.kind,
        date: e.date,
        category: e.category,
        description: e.description,
        party: e.party,
        amount: e.amount,
        note: e.note,
      ));
  }

  @override
  Future<void> deleteFinanceEntry(String id) async {
    if (!_office) throw _denied;
    financeList.removeWhere((x) => x.id == id);
  }

  final notificationList = <AppNotification>[];
  final readIds = <int>{};
  @override
  Future<List<AppNotification>> notifications() async => [
        for (final n in notificationList)
          if (!hiddenIds.contains(n.id) && (noticeClubs[n.id] == null || noticeClubs[n.id] == _club))
            AppNotification(id: n.id, createdAt: n.createdAt, title: n.title, body: n.body, page: n.page, read: readIds.contains(n.id)),
      ];
  @override
  Future<void> markNotificationsRead(List<int> ids) async => readIds.addAll(ids);
  final hiddenIds = <int>{};
  @override
  Future<void> hideNotifications(List<int> ids) async => hiddenIds.addAll(ids);

  /// The club each notice of [sendNotice] is for; other notifications reach everyone here.
  final noticeClubs = <int, String>{};
  final auditList = <AuditEntry>[];
  void _audit(String action, String? target, [String? detail]) => auditList.insert(
      0,
      AuditEntry(
          id: auditList.length + 1, at: DateTime.now(), actor: session.email, action: action, target: target, detail: detail));

  @override
  Future<int> sendNotice(String title, String body, {List<String>? clubIds}) async {
    if (session.staffRole != StaffRole.master) throw _denied;
    final targets = [for (final c in await clubs()) if (!c.guest && (clubIds == null || clubIds.contains(c.id))) c.id];
    for (final club in targets) {
      final id = 9000 + noticeClubs.length;
      noticeClubs[id] = club;
      notificationList.insert(0, AppNotification(id: id, createdAt: DateTime.now(), title: title, body: body));
    }
    _audit('Gửi thông báo', title, '${clubIds == null ? 'tất cả ' : ''}${targets.length} câu lạc bộ');
    return targets.length;
  }

  @override
  Future<List<AuditEntry>> auditLog({int limit = 500}) async {
    if (session.staffRole != StaffRole.master) throw _denied;
    return auditList.take(limit).toList();
  }
  final markRows = <String, ExamMarks>{};
  final marksSentAt = <String, DateTime>{};

  /// Like SQL can_mark_exam.
  bool _marksExam(String examId) {
    final e = examList.firstWhere((x) => x.id == examId);
    return session.club?.fullAccess == true && e.clubId != null && e.clubId == _club && e.resultsOpen && marksSentAt[examId] == null;
  }

  @override
  Future<ExamMarkSheet> examMarks(String examId) async => ExamMarkSheet(
        rows: {for (final r in markRows.values) if (r.examId == examId) r.entryId: r},
        submittedAt: marksSentAt[examId],
      );

  @override
  Future<void> saveExamMarks(List<ExamMarks> rows) async {
    for (final r in rows) {
      if (!_marksExam(r.examId)) throw _notAllowed;
      markRows[r.entryId] = r;
    }
  }

  @override
  Future<void> submitExamMarks(String examId) async {
    if (!_marksExam(examId)) throw _notAllowed;
    if (entryList.any((e) => e.examId == examId && !(markRows[e.id]?.graded ?? false))) {
      throw const AppException('Còn thí sinh chưa có điểm hoặc kết quả.');
    }
    if (!documentList.any((d) => d.examId == examId && d.kind == DocumentKind.examResult)) {
      throw const AppException('Hãy gửi kèm ảnh chụp hoặc bản quét bảng giấy có chữ ký giám khảo.');
    }
    marksSentAt[examId] = DateTime.now();
  }

  @override
  Future<void> reopenExamMarks(String examId) async {
    if (!_managesExams) throw _notAllowed;
    marksSentAt.remove(examId);
  }

  final judgeLinkList = <ExamJudgeLink>[];

  /// Judges' own marks: entry id → judge → marks.
  final judgeMarkRows = <String, Map<int, Map<ExamPart, ExamMark>>>{};

  /// Judges' verdicts: entry id → judge → "Đạt".
  final judgeVerdictRows = <String, Map<int, bool>>{};

  @override
  Future<List<ExamJudgeLink>> examJudgeLinks(String examId) async => [for (final l in judgeLinkList) if (l.examId == examId) l];

  @override
  Future<List<ExamJudgeLink>> openExamJudgeLinks(String examId, List<String> names, int days, {List<Set<ExamPart>>? parts}) async {
    if (!_marksExam(examId)) throw _notAllowed;
    if (!examList.any((e) => e.id == examId && e.judgeLinks)) {
      throw const AppException('Kỳ thi này chưa được admin Liên đoàn cho phép chấm bằng link giám khảo.');
    }
    if (names.isEmpty || names.length > 7) throw const AppException('Mỗi kỳ thi có từ 1 đến 7 giám khảo.');
    judgeLinkList.removeWhere((l) => l.examId == examId);
    for (final m in judgeMarkRows.values) {
      m.removeWhere((j, _) => j > names.length);
    }
    for (final m in judgeVerdictRows.values) {
      m.removeWhere((j, _) => j > names.length);
    }
    final today = DateTime.now();
    final links = [
      for (var i = 0; i < names.length; i++)
        ExamJudgeLink(
            examId: examId,
            judge: i + 1,
            judgeName: names[i].trim(),
            token: _next('judge'),
            expiresAt: DateTime(today.year, today.month, today.day + days.clamp(1, 3)),
            parts: parts == null || parts[i].isEmpty ? kAllExamParts : {...parts[i]}),
    ];
    judgeLinkList.addAll(links);
    return links;
  }

  @override
  Future<ExamJudgeLink> setExamJudgeParts(String token, Set<ExamPart> parts) async {
    final i = judgeLinkList.indexWhere((l) => l.token == token);
    if (i < 0 || !_marksExam(judgeLinkList[i].examId)) throw _notAllowed;
    final link = judgeLinkList[i] = judgeLinkList[i].copyWith(parts: parts.isEmpty ? kAllExamParts : {...parts});
    for (final m in judgeMarkRows.values) {
      m[link.judge]?.removeWhere((p, _) => !link.parts.contains(p));
    }
    return link;
  }

  @override
  Future<void> closeExamJudgeLinks(String examId) async {
    if (!_marksExam(examId)) throw _notAllowed;
    judgeLinkList.removeWhere((l) => l.examId == examId);
  }

  @override
  Future<Map<String, Map<int, Map<ExamPart, ExamMark>>>> examJudgeMarks(String examId) async => {
        for (final e in entryList)
          if (e.examId == examId && (judgeMarkRows[e.id]?.isNotEmpty ?? false)) e.id!: {...judgeMarkRows[e.id]!},
      };

  final groupings = <String, ExamGrouping>{};

  @override
  Future<ExamGrouping> examGrouping(String examId) async => groupings[examId] ?? const ExamGrouping();

  @override
  Future<void> saveExamGrouping(String examId, ExamGrouping groups) async {
    if (!examList.any((e) => e.id == examId && e.clubId != null && e.clubId == _club)) throw _notAllowed;
    groupings[examId] = groups;
  }

  ExamJudgeLink? _judgeLink(String token) => judgeLinkList
      .where((l) => l.token == token && l.active && examList.any((e) => e.id == l.examId && e.judgeLinks))
      .firstOrNull;

  @override
  Future<ExamJudgeSheet?> examJudgeSheet(String token) async {
    final link = _judgeLink(token);
    if (link == null) return null;
    final exam = examList.firstWhere((x) => x.id == link.examId);
    final entries = [for (final e in entryList) if (e.examId == exam.id) e];
    return ExamJudgeSheet(
      judge: link.judge,
      judgeName: link.judgeName,
      judges: judgeLinkList.where((l) => l.examId == exam.id).length,
      expiresAt: link.expiresAt,
      open: exam.resultsOpen && marksSentAt[exam.id] == null,
      examId: exam.id!,
      examName: exam.name,
      examDate: exam.examDate,
      location: exam.location ?? '',
      entries: entries,
      clubs: {for (final c in clubList) if (entries.any((e) => e.clubId == c.id)) c.id: c.name},
      marks: {for (final e in entries) if (judgeMarkRows[e.id]?[link.judge] != null) e.id!: judgeMarkRows[e.id]![link.judge]!},
      groups: groupings[exam.id] ?? const ExamGrouping(),
      verdicts: {for (final e in entries) if (judgeVerdictRows[e.id]?[link.judge] != null) e.id!: judgeVerdictRows[e.id]![link.judge]!},
      parts: link.parts,
    );
  }

  @override
  Future<Map<String, Map<int, bool>>> examJudgeVerdicts(String examId) async => {
        for (final e in entryList)
          if (e.examId == examId && (judgeVerdictRows[e.id]?.isNotEmpty ?? false)) e.id!: {...judgeVerdictRows[e.id]!},
      };

  @override
  Future<void> saveExamJudgeMarks(String token, String entryId, Map<ExamPart, ExamMark> marks, {bool? verdict}) async {
    final link = _judgeLink(token) ?? (throw const AppException('Link chấm thi đã đóng hoặc hết hạn. Xin câu lạc bộ link mới.'));
    final exam = examList.firstWhere((x) => x.id == link.examId);
    if (!exam.resultsOpen || marksSentAt[exam.id] != null) {
      throw const AppException('Bảng chấm đã gửi Liên đoàn hoặc đã hết hạn nhận kết quả: không chấm thêm được.');
    }
    if (!entryList.any((e) => e.id == entryId && e.examId == exam.id)) throw _notAllowed;
    if (marks.keys.any((p) => !link.parts.contains(p))) {
      throw const AppException('Phần này đã được giao cho giám khảo khác. Tải lại trang để thấy các phần của bạn.');
    }
    final row = judgeMarkRows.putIfAbsent(entryId, () => {});
    if (marks.isEmpty) {
      row.remove(link.judge);
    } else {
      row[link.judge] = {...marks};
    }
    final verdicts = judgeVerdictRows.putIfAbsent(entryId, () => {});
    if (verdict == null) {
      verdicts.remove(link.judge);
    } else {
      verdicts[link.judge] = verdict;
    }
  }

  @override
  Future<List<BeltExamEntry>> beltExamEntries() async => entryList
      .where((e) => _staff || e.clubId == _club || examList.any((x) => x.id == e.examId && x.clubId != null && x.clubId == _club))
      .toList();
  @override
  Future<void> saveBeltExamEntry(BeltExamEntry entry) async {
    final before = entryList.where((e) => e.id != null && e.id == entry.id).firstOrNull;
    final exam = examList.where((x) => x.id == entry.examId).firstOrNull;
    // As SQL mark_late_exam_entry: a club's entry in a confirmed exam, until the end of its day, is marked.
    final late = before?.addedLate ??
        (!_staff && exam != null && !exam.openFor(_club) && exam.lateOpenFor(_club));
    entryList.removeWhere((e) => e.id != null && e.id == entry.id);
    entryList.add(BeltExamEntry(
      addedLate: late,
      id: entry.id ?? _next('n'),
      examId: entry.examId,
      clubId: entry.clubId,
      athleteId: entry.athleteId,
      fullName: entry.fullName,
      birthYear: entry.birthYear,
      gender: entry.gender,
      currentBelt: entry.currentBelt,
      targetBelt: entry.targetBelt,
      result: entry.result,
    ));
  }

  @override
  Future<void> deleteBeltExamEntry(String id) async => entryList.removeWhere((e) => e.id == id);

  @override
  Future<List<Achievement>> achievements() async => achievementList.where((a) => _staff || a.clubId == _club).toList();
  @override
  Future<void> saveAchievement(Achievement achievement) async {}
  @override
  Future<void> deleteAchievement(String id) async {}

  @override
  Future<List<ClubDocument>> documents() async => [...documentList];
  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async => documentList.insert(
        0,
        ClubDocument(
          id: _next('doc'),
          clubId: meta.clubId,
          toFederation: meta.toFederation,
          kind: meta.kind,
          examId: meta.examId,
          tournamentId: meta.tournamentId,
          title: meta.title,
          filePath: 'documents/${file.name}',
          fileName: file.name,
          mimeType: file.mimeType,
          sizeBytes: file.bytes.length,
          createdAt: DateTime.now(),
        ),
      );
  @override
  Future<void> deleteDocument(ClubDocument doc) async => documentList.removeWhere((d) => d.id == doc.id);
  @override
  Future<String?> documentUrl(String path) async => null;

  // ---------------------------------------------------------------- contact page

  bool get _admin => session.staffRole == StaffRole.master;

  @override
  Future<List<ClubContact>> clubDirectory() async => [
        for (final c in contactList)
          if (c.listed || _staff || c.id == _club) _withHead(c),
      ];

  /// As SQL club_head_contacts: the name and phone of the club's verified Trưởng CLB.
  ClubContact _withHead(ClubContact c) {
    final link = headLinks.where((h) => h.clubId == c.id && h.approved && h.userId != null).firstOrNull;
    final p = link == null ? null : profiles['u-${link.userId}'];
    return p == null || p.status != ProfileStatus.approved ? c : c.withHead(p.fullName, p.phone);
  }

  @override
  Future<void> updateClubContact(ClubContact contact) async {
    if (!_admin && contact.id != _club) throw const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
    final i = contactList.indexWhere((c) => c.id == contact.id);
    // like update_club_contact, the logo and the background photo are left as stored
    contactList[i] = contact
        .copyWith(listed: _admin ? contact.listed : contactList[i].listed)
        .withLogo(contactList[i].logoPath)
        .withBackground(contactList[i].backgroundPath);
  }

  /// Public images deleted through [removePublicImages].
  final removedPublicImages = <String>[];

  @override
  Future<String?> setClubLogo(String clubId, String? path) async {
    // like can_access_club: masters, or a full club account of that club
    if (!_admin && !(session.club?.fullAccess == true && clubId == _club)) {
      throw const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
    }
    if (path != null && !path.startsWith('club-logos/$clubId/')) throw const AppException('invalid_logo_path');
    final i = contactList.indexWhere((c) => c.id == clubId);
    final old = contactList[i].logoPath;
    contactList[i] = contactList[i].withLogo(path);
    return old == path ? null : old;
  }

  @override
  Future<String?> setClubBackground(String clubId, String? path) async {
    // set_club_background: same rights as the logo
    if (!_admin && !(session.club?.fullAccess == true && clubId == _club)) {
      throw const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
    }
    if (path != null && !path.startsWith('club-backgrounds/$clubId/')) throw const AppException('invalid_background_path');
    final i = contactList.indexWhere((c) => c.id == clubId);
    final old = contactList[i].backgroundPath;
    contactList[i] = contactList[i].withBackground(path);
    return old == path ? null : old;
  }

  @override
  Future<void> removePublicImages(List<String> paths) async => removedPublicImages.addAll(paths);

  @override
  Future<FederationInfo> federationInfo() async => federation;

  @override
  Future<void> saveFederationInfo(FederationInfo info) async {
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = info;
  }

  String? heroPath;
  final federationImages = <FederationImage, String?>{};
  @override
  Future<void> saveFederationImage(FederationImage which, String? path) async {
    if (!(_admin || (which == FederationImage.boardBackground && _keepsBoard))) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    federationImages[which] = path;
    if (which == FederationImage.hero) heroPath = path;
    federation = FederationInfo(
      officeName: federation.officeName,
      address: federation.address,
      phone: federation.phone,
      email: federation.email,
      zalo: federation.zalo,
      heroPath: federationImages[FederationImage.hero] ?? federation.heroPath,
      logoPath: federationImages[FederationImage.logo],
      boardBgPath: federationImages[FederationImage.boardBackground],
      zaloBusiness: federation.zaloBusiness,
      heroPaths: which == FederationImage.hero ? [?path] : federation.heroPaths,
      heroAutoplay: federation.heroAutoplay,
      homeClipPath: federation.homeClipPath,
      slogan: federation.slogan,
      colors: federation.colors,
    );
  }

  @override
  Future<void> saveZaloBusiness(String? number) async {
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = FederationInfo(
      officeName: federation.officeName,
      address: federation.address,
      phone: federation.phone,
      email: federation.email,
      zalo: federation.zalo,
      heroPath: federation.heroPath,
      logoPath: federation.logoPath,
      boardBgPath: federation.boardBgPath,
      zaloBusiness: number,
      colors: federation.colors,
      heroPaths: federation.heroPaths,
      heroAutoplay: federation.heroAutoplay,
      homeClipPath: federation.homeClipPath,
      slogan: federation.slogan,
    );
  }

  @override
  Future<void> saveGateBackground(String? key) async {
    // federation_info_admin_update (is_admin) and federation_info_gate_bg_valid
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = federation.copyWith(gateBackground: () => key);
  }

  @override
  Future<void> saveExamPhotos(bool allowed) async {
    // federation_info_admin_update (is_admin)
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = federation.copyWith(examPhotos: allowed);
  }

  @override
  Future<void> saveFederationColor(FederationColor which, String? hex) async {
    // federation_info_admin_update (is_admin) and the federation_info_*_color_valid checks
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    if (hex != null && !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      throw const AppException('Mã màu chưa đúng: dùng dạng #RRGGBB, ví dụ #1D3A40.');
    }
    federation = federation.withColor(which, hex);
  }

  @override
  Future<void> saveHomeSlogan(HomeSlogan? slogan) async {
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = federation.copyWith(slogan: slogan ?? HomeSlogan.standard);
  }

  @override
  Future<void> saveHeroPhotos(List<String> paths, {required bool autoplay}) async {
    // federation_info_admin_update (is_admin) and federation_info_hero_paths_valid
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    if (paths.length > kMaxHeroPhotos) throw const AppException('Trang chủ có tối đa $kMaxHeroPhotos ảnh.');
    federation = federation.copyWith(heroPaths: paths, heroAutoplay: autoplay);
    heroPath = paths.firstOrNull;
  }

  @override
  Future<void> saveHomeClip(String? path) async {
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    federation = federation.copyWith(homeClipPath: () => path);
  }

  // ---------------------------------------------------------------- Trưởng CLB of several clubs

  /// Every club of every Trưởng CLB; userId is the account's login email.
  final headLinks = <HeadClub>[];

  /// Adds a Trưởng CLB account working on [clubId] (its club approved).
  void addClubHead(String login, String clubId, String name) {
    final email = loginToEmail(login);
    users[email] = (null, clubId, name);
    positions[email] = MemberPosition.clubHead;
    headLinks.add(HeadClub(id: _next('h'), userId: email, clubId: clubId, clubName: _clubName(clubId), status: HeadClubStatus.approved));
  }

  String _clubName(String? id) => clubList.where((c) => c.id == id).firstOrNull?.name ?? '';

  HeadClub _link(
    HeadClub h, {
    String? clubId,
    String? clubName,
    HeadClubStatus? status,
    String? decisionPath,
    String? note,
    DateTime? confirmedAt,
    bool clearConfirmed = false,
  }) {
    final user = users[h.userId];
    final id = clubId ?? h.clubId;
    return HeadClub(
      id: h.id,
      clubId: id,
      clubName: clubName ?? (id == null ? h.clubName : _clubName(id)),
      decisionPath: decisionPath ?? h.decisionPath,
      status: status ?? h.status,
      reviewNote: note == null ? h.reviewNote : (note.isEmpty ? null : note),
      // a new decision waits for a new check
      decisionConfirmedAt: clearConfirmed || decisionPath != null ? null : confirmedAt ?? h.decisionConfirmedAt,
      isCurrent: id != null && id == user?.$2,
      // the account's user id, like club_people's (the links keep the login email)
      userId: h.userId == null ? null : 'u-${h.userId}',
      email: h.userId,
      fullName: user?.$3,
      currentClubId: user?.$2,
    );
  }

  bool get _isHead => (session.clubless || session.club?.position == MemberPosition.clubHead) && session.email != null;

  /// Stores a link made by [_link] back with the login email as its user id.
  void _replace(HeadClub h) {
    final uid = h.userId;
    headLinks[headLinks.indexWhere((x) => x.id == h.id)] = HeadClub(
      id: h.id,
      clubId: h.clubId,
      clubName: h.clubName,
      decisionPath: h.decisionPath,
      status: h.status,
      reviewNote: h.reviewNote,
      decisionConfirmedAt: h.decisionConfirmedAt,
      userId: uid != null && uid.startsWith('u-') ? uid.substring(2) : uid,
    );
  }

  HeadClub _own(String linkId) {
    final h = headLinks.where((x) => x.id == linkId && x.userId == session.email).firstOrNull;
    if (h == null) throw const AppException('Không tìm thấy câu lạc bộ này trong tài khoản (có thể đã bị gỡ).');
    return h;
  }

  @override
  Future<List<HeadClub>> myHeadClubs() async =>
      [for (final h in headLinks) if (h.userId == session.email) _link(h)]..sort((a, b) => (b.isCurrent ? 1 : 0) - (a.isCurrent ? 1 : 0));

  @override
  Future<void> requestHeadClub(String name, String? decisionPath, {String? commune}) async {
    if (!_isHead) throw const AppException('Chỉ tài khoản Trưởng CLB mới khai báo được nhiều câu lạc bộ.');
    if (!const {ProfileStatus.approved, ProfileStatus.pending}.contains(_profileOf(session.email!)?.status)) {
      throw const AppException('Hãy gửi hồ sơ Trưởng CLB trước khi thêm câu lạc bộ.');
    }
    if (decisionPath == null && !_profileOf(session.email!)!.isLost(ProfileFile.decision)) {
      throw const AppException('Ảnh quyết định thành lập CLB không hợp lệ. Vui lòng tải lại ảnh.');
    }
    final key = name.trim().toLowerCase();
    if (headLinks.any((h) => h.userId == session.email && h.pending && h.clubName.toLowerCase() == key)) {
      throw const AppException('Bạn đã gửi đề nghị cho câu lạc bộ này, đang chờ xác thực.');
    }
    final id = _next('h');
    headLinks.add(HeadClub(id: id, userId: session.email, clubName: name.trim(), decisionPath: decisionPath));
    if (commune != null) linkCommunes[id] = commune;
  }

  /// Commune given with each requested club (SQL club_head_links.commune).
  final linkCommunes = <String, String>{};

  @override
  Future<String?> setHeadClubDecision(String linkId, String decisionPath) async {
    final h = _own(linkId);
    _replace(_link(h, decisionPath: decisionPath));
    return h.decisionPath;
  }

  @override
  Future<String?> removeHeadClub(String linkId) async {
    final h = _own(linkId);
    if (h.clubId != null && h.clubId == session.club?.clubId) {
      throw const AppException('Không bỏ được câu lạc bộ đang làm việc. Hãy chuyển sang câu lạc bộ khác trước.');
    }
    headLinks.remove(h);
    return h.decisionPath;
  }

  @override
  Future<void> switchHeadClub(String clubId) async {
    final email = session.email!;
    if (!headLinks.any((h) => h.userId == email && h.clubId == clubId && h.approved)) {
      throw const AppException('Câu lạc bộ này chưa được admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực.');
    }
    final (role, _, coach) = users[email]!;
    users[email] = (role, clubId, coach);
    session = SessionInfo(
      role: SessionRole.club,
      email: email,
      club: ClubAccess(clubId: clubId, clubName: _clubName(clubId), coachName: coach, position: MemberPosition.clubHead),
    );
  }

  bool get _reviewsHeads => session.staffRole == StaffRole.master || session.staffRole == StaffRole.accountant;

  @override
  Future<List<HeadClub>> headClubRequests() async {
    if (!_staffViewsPeople) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    return [for (final h in headLinks) _link(h)];
  }

  @override
  Future<void> reviewHeadClub(String linkId, {required bool approve, String? clubId, String? name, String? note}) async {
    if (!_reviewsHeads) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final h = headLinks.firstWhere((x) => x.id == linkId);
    if (!h.pending) throw const AppException('Đề nghị này đã được xử lý. Hãy tải lại trang.');
    if (!approve) {
      _replace(_link(h, status: HeadClubStatus.rejected, note: note));
      return;
    }
    var id = clubId;
    if (id == null) {
      final club = Club(id: _next('c'), name: (name ?? h.clubName).trim());
      clubList.add(club);
      id = club.id;
    }
    if (headLinks.any((x) => x.clubId == id && x.approved)) throw const AppException('Câu lạc bộ này đã có Trưởng CLB khác.');
    // approving a club also confirms its founding decision; the first one opens the club pages
    _replace(_link(h, clubId: id, status: HeadClubStatus.approved, note: note, confirmedAt: DateTime.now()));
    final (role, current, coach) = users[h.userId]!;
    if (current == null) users[h.userId!] = (role, id, coach);
    // as SQL copy_head_link_commune: the club gets the commune unless it has an area already
    final commune = linkCommunes[h.id];
    if (commune != null) {
      final i = contactList.indexWhere((c) => c.id == id);
      if (i < 0) {
        contactList.add(ClubContact(id: id, name: clubList.firstWhere((c) => c.id == id).name, area: commune));
      } else if (contactList[i].area == null) {
        contactList[i] = contactList[i].copyWith(area: commune);
      }
    }
  }

  // ------------------------------------------------------------ "Quản lý" of VIP clubs

  /// Coach user id (`u-` + email) of a Trưởng CLB → end of VIP.
  final vips = <String, DateTime>{};

  /// The same id → plan; [VipPlan.basic] when missing.
  final vipPlans = <String, VipPlan>{};
  final attendanceRows = <AttendanceEntry>[];
  final offDayRows = <(String, DateTime)>[];
  final termRows = <StudentTerm>[];
  final rateRows = <TuitionRate>[];
  final paymentRows = <TuitionPayment>[];
  final clubAccounts = <String, PaymentAccount>{};

  /// What clubs collect from their candidates: (club, exam) → fee, and entry → payment.
  final clubExamFeeRows = <(String, String), int>{};
  final clubExamPaymentRows = <String, ClubExamPayment>{};

  static const _noVip = AppException('Câu lạc bộ chưa được kích hoạt VIP hoặc đã hết hạn VIP, hoặc tài khoản không có quyền với mục này.');

  /// Like SQL club_vip_until: the VIP of the club's approved Trưởng CLB.
  DateTime? _vipOf(String clubId) {
    DateTime? best;
    for (final h in headLinks) {
      if (h.clubId != clubId || !h.approved) continue;
      final v = vips['u-${h.userId}'];
      if (v != null && v.isAfter(DateTime.now()) && (best == null || v.isAfter(best))) best = v;
    }
    return best;
  }

  /// Like SQL club_vip_plan.
  VipPlan? _planOf(String clubId) {
    if (_vipOf(clubId) == null) return null;
    final album = headLinks.any((h) =>
        h.clubId == clubId && h.approved && vipPlans['u-${h.userId}'] == VipPlan.album && (vips['u-${h.userId}']?.isAfter(DateTime.now()) ?? false));
    return album ? VipPlan.album : VipPlan.basic;
  }

  bool _attends(String clubId) {
    final c = session.club;
    return _admin || (c != null && c.coachName != null && c.fullAccess && c.clubId == clubId && _vipOf(clubId) != null);
  }

  bool _keepsTuition(String clubId) => _admin || (_isHead && session.club!.clubId == clubId && _vipOf(clubId) != null);

  void _need(bool ok) {
    if (!ok) throw _noVip;
  }

  /// "Kho ảnh": path → (bytes, time, sender), like the bucket club-photos.
  final clubPhotoFiles = <String, (Uint8List, DateTime, String?)>{};
  int clubPhotoQuota = 2 * 1024 * 1024 * 1024;

  int _photosUsed(String clubId) {
    final heads = {for (final h in headLinks) if (h.clubId == clubId && h.approved) h.userId};
    final clubs = {clubId, for (final h in headLinks) if (h.approved && heads.contains(h.userId)) h.clubId};
    return [for (final MapEntry(:key, :value) in clubPhotoFiles.entries) if (clubs.contains(key.split('/').first)) value.$1.length]
        .fold(0, (a, b) => a + b);
  }

  bool _seesPhotos(String clubId) => _admin || (session.club?.fullAccess == true && session.club!.clubId == clubId);

  @override
  Future<ClubPhotoBox> clubPhotos(String clubId) async {
    if (!_seesPhotos(clubId)) throw const AppException('Không có quyền xem kho ảnh.');
    return ClubPhotoBox(quota: clubPhotoQuota, used: _photosUsed(clubId), photos: [
      for (final MapEntry(:key, :value) in clubPhotoFiles.entries)
        if (key.startsWith('$clubId/') && !key.contains('/thumb/'))
          ClubPhoto(path: key, size: value.$1.length, at: value.$2, mine: value.$3 == session.email),
    ]..sort((a, b) => b.at.compareTo(a.at)));
  }

  @override
  Future<void> uploadClubPhoto(String clubId, {required PickedFile photo, required PickedFile thumb}) async {
    if (!_attends(clubId) || !(_admin || _planOf(clubId) == VipPlan.album) || _photosUsed(clubId) >= clubPhotoQuota) {
      throw const AppException('Kho ảnh đã đầy, hoặc câu lạc bộ không còn VIP Gói 2.');
    }
    final path = '$clubId/new${clubPhotoFiles.length}.jpg';
    clubPhotoFiles[path] = (photo.bytes, DateTime.now(), session.email);
    clubPhotoFiles[clubPhotoThumb(path)] = (thumb.bytes, DateTime.now(), session.email);
  }

  @override
  Future<int> deleteClubPhotos(List<String> paths) async {
    var gone = 0;
    for (final p in paths) {
      final f = clubPhotoFiles[p];
      if (f == null || !(_admin || _isHead || f.$3 == session.email)) continue;
      clubPhotoFiles.remove(p);
      clubPhotoFiles.remove(clubPhotoThumb(p));
      gone++;
    }
    return gone;
  }

  @override
  Future<Map<String, String>> clubPhotoUrls(List<String> paths) async =>
      {for (final p in paths) if (clubPhotoFiles[p] case final f?) p: Uri.dataFromBytes(f.$1, mimeType: 'image/jpeg').toString()};

  @override
  Future<Uint8List> clubPhotoBytes(String path) async => clubPhotoFiles[path]!.$1;

  @override
  Future<DateTime?> clubVipUntil(String clubId) async => _vipOf(clubId);

  @override
  Future<VipPlan?> clubVipPlan(String clubId) async => _planOf(clubId);

  @override
  Future<List<ClubVip>> clubVips() async =>
      _admin ? [for (final MapEntry(:key, :value) in vips.entries) ClubVip(userId: key, expiresAt: value, plan: vipPlans[key] ?? VipPlan.basic)] : [];

  @override
  Future<DateTime?> setClubVip(String userId, int months, {VipPlan plan = VipPlan.basic}) async {
    if (!_admin) throw const AppException('Chỉ tài khoản admin Liên đoàn mới thực hiện được thao tác này.');
    vipPlans[userId] = plan;
    if (months == 0) {
      vips.remove(userId);
      return null;
    }
    final now = DateTime.now();
    final old = vips[userId];
    final base = old != null && old.isAfter(now) ? old : now;
    return vips[userId] = DateTime(base.year, base.month + months, base.day, base.hour, base.minute);
  }

  PaymentAccount? webAccount;
  WebPrices webPriceList = WebPrices.standard;
  final webPaymentList = <WebPayment>[];

  @override
  Future<WebPrices> webPrices() async => webPriceList;

  @override
  Future<void> saveWebPrices(WebPrices prices) async {
    if (!_admin) throw _denied;
    webPriceList = prices;
  }

  final webBills = <String, Uint8List>{};

  @override
  Future<PaymentAccount?> webPaymentAccount() async => webAccount;

  @override
  Future<void> saveWebPaymentAccount(PaymentAccount account) async {
    if (!_admin) throw _denied;
    webAccount = account;
  }

  @override
  Future<List<WebPayment>> webPayments() async => [
        for (final p in webPaymentList)
          if (_admin || (session.club != null ? p.clubId == session.club!.clubId : p.kind == WebPaymentKind.tournament)) p,
      ];

  WebPayment _webPayment(WebPaymentKind kind, int amount, String? clubId, String? userId, VipPlan? plan, int? months, String? requestId,
          {String? bill, String? note, bool confirmed = false}) =>
      WebPayment(
        id: _next('wp'),
        kind: kind,
        clubId: clubId,
        clubName: clubList.firstWhere((c) => c.id == clubId).name,
        userId: userId,
        plan: plan,
        months: months,
        requestId: requestId,
        label: kind == WebPaymentKind.vip
            ? 'VIP ${plan!.label} · $months tháng'
            : tournamentRequestList.firstWhere((r) => r.id == requestId).name,
        amount: amount,
        billPath: bill,
        note: note,
        status: confirmed ? WebPaymentStatus.confirmed : WebPaymentStatus.pending,
        createdAt: DateTime.now(),
        decidedAt: confirmed ? DateTime.now() : null,
      );

  @override
  Future<void> sendWebPayment(WebPaymentKind kind,
      {required String clubId, required PickedFile bill, required int amount, VipPlan? plan, int? months, String? requestId}) async {
    final path = '$clubId/${_next('bill')}.jpg';
    webBills[path] = bill.bytes;
    webPaymentList.insert(0, _webPayment(kind, amount, clubId, 'u-${session.email}', plan, months, requestId, bill: path));
  }

  @override
  Future<void> recordWebPayment(WebPaymentKind kind,
      {required int amount, String? userId, VipPlan? plan, int? months, String? requestId, String? note}) async {
    if (!_admin) throw _denied;
    if (kind == WebPaymentKind.vip) await setClubVip(userId!, months!, plan: plan!);
    final club = kind == WebPaymentKind.vip
        ? users[userId!.substring(2)]!.$2
        : tournamentRequestList.firstWhere((r) => r.id == requestId).clubId;
    webPaymentList.insert(0, _webPayment(kind, amount, club, userId, plan, months, requestId, note: note, confirmed: true));
  }

  @override
  Future<void> decideWebPayment(String id, {required bool confirm, String? reason}) async {
    if (!_admin) throw _denied;
    final i = webPaymentList.indexWhere((p) => p.id == id);
    final p = webPaymentList[i];
    if (confirm && p.kind == WebPaymentKind.vip) await setClubVip(p.userId!, p.months!, plan: p.plan!);
    webPaymentList[i] = WebPayment(
      id: p.id,
      kind: p.kind,
      clubId: p.clubId,
      clubName: p.clubName,
      userId: p.userId,
      plan: p.plan,
      months: p.months,
      requestId: p.requestId,
      label: p.label,
      amount: p.amount,
      billPath: p.billPath,
      note: p.note,
      status: confirm ? WebPaymentStatus.confirmed : WebPaymentStatus.rejected,
      rejectReason: reason,
      createdAt: p.createdAt,
      decidedAt: DateTime.now(),
    );
  }

  @override
  Future<Uint8List> webBillBytes(String path) async => webBills[path]!;

  @override
  Future<List<AttendanceEntry>> attendance(String clubId) async {
    _need(_attends(clubId));
    return [for (final r in attendanceRows) if (r.clubId == clubId) r];
  }

  @override
  Future<void> setAttendance(String clubId, List<String> athleteIds, DateTime day, AttendanceMark? mark) async {
    _need(_attends(clubId));
    final d = dayOf(day);
    if (d.isAfter(DateTime.now())) throw const AppException('Dữ liệu không hợp lệ. Vui lòng kiểm tra lại các trường.');
    for (final id in athleteIds) {
      if (!athleteList.any((a) => a.id == id && a.clubId == clubId)) throw const AppException('Hồ sơ không thuộc câu lạc bộ này.');
      attendanceRows.removeWhere((r) => r.athleteId == id && r.day == d);
      if (mark != null) attendanceRows.add(AttendanceEntry(clubId: clubId, athleteId: id, day: d, mark: mark));
    }
  }

  @override
  Future<List<DateTime>> offDays(String clubId) async {
    _need(_attends(clubId));
    return [for (final (c, d) in offDayRows) if (c == clubId) d];
  }

  @override
  Future<void> setOffDay(String clubId, DateTime day, bool off) async {
    _need(_attends(clubId));
    offDayRows.removeWhere((r) => r.$1 == clubId && r.$2 == dayOf(day));
    if (off) offDayRows.add((clubId, dayOf(day)));
  }

  @override
  Future<List<StudentTerm>> studentTerms(String clubId) async {
    _need(_attends(clubId));
    return [for (final t in termRows) if (t.clubId == clubId) t];
  }

  @override
  Future<void> saveStudentTerm(StudentTerm term) async {
    _need(_keepsTuition(term.clubId));
    termRows.removeWhere((t) => t.athleteId == term.athleteId);
    if (!term.isEmpty) termRows.add(term);
  }

  @override
  Future<PaymentAccount?> clubPaymentAccount(String clubId) async {
    _need(_keepsTuition(clubId));
    return clubAccounts[clubId];
  }

  @override
  Future<void> saveClubPaymentAccount(String clubId, PaymentAccount account) async {
    _need(_keepsTuition(clubId));
    clubAccounts[clubId] = account;
  }

  @override
  Future<Map<String, int>> clubExamFees(String clubId) async {
    _need(_keepsTuition(clubId));
    return {for (final MapEntry(key: (club, exam), value: fee) in clubExamFeeRows.entries) if (club == clubId) exam: fee};
  }

  @override
  Future<void> saveClubExamFee(String clubId, String examId, int amount) async {
    _need(_keepsTuition(clubId));
    clubExamFeeRows[(clubId, examId)] = amount;
  }

  @override
  Future<List<ClubExamPayment>> clubExamPayments(String clubId) async {
    _need(_keepsTuition(clubId));
    return [for (final p in clubExamPaymentRows.values) if (p.clubId == clubId) p];
  }

  @override
  Future<void> saveClubExamPayment(ClubExamPayment payment) async {
    _need(_keepsTuition(payment.clubId) && entryList.any((e) => e.id == payment.entryId && e.clubId == payment.clubId));
    clubExamPaymentRows[payment.entryId] = payment;
  }

  @override
  Future<void> deleteClubExamPayment(String entryId) async {
    final p = clubExamPaymentRows[entryId];
    if (p == null) return;
    _need(_keepsTuition(p.clubId));
    clubExamPaymentRows.remove(entryId);
  }

  @override
  Future<List<TuitionRate>> tuitionRates(String clubId) async {
    _need(_keepsTuition(clubId));
    return [for (final r in rateRows) if (r.clubId == clubId) r];
  }

  @override
  Future<void> saveTuitionRate(TuitionRate rate) async {
    _need(_keepsTuition(rate.clubId));
    rateRows.removeWhere((r) => r.clubId == rate.clubId && r.fromMonth == rate.fromMonth);
    rateRows.add(rate);
  }

  @override
  Future<void> deleteTuitionRate(String clubId, DateTime fromMonth) async {
    _need(_keepsTuition(clubId));
    rateRows.removeWhere((r) => r.clubId == clubId && r.fromMonth == monthOf(fromMonth));
  }

  @override
  Future<List<TuitionPayment>> tuitionPayments(String clubId) async {
    _need(_keepsTuition(clubId));
    return [for (final p in paymentRows) if (p.clubId == clubId) p];
  }

  @override
  Future<void> saveTuitionPayment(TuitionPayment payment) async {
    _need(_keepsTuition(payment.clubId));
    final saved = TuitionPayment.fromJson({...payment.toJson(), 'id': payment.id ?? _next('pay')});
    paymentRows.removeWhere((p) => p.id == saved.id);
    paymentRows.add(saved);
  }

  @override
  Future<void> addTuitionPayments(List<TuitionPayment> payments) async {
    for (final p in payments) {
      await saveTuitionPayment(p);
    }
  }

  @override
  Future<void> deleteTuitionPayment(String id) async {
    final p = paymentRows.firstWhere((p) => p.id == id);
    _need(_keepsTuition(p.clubId));
    paymentRows.remove(p);
  }

  // ------------------------------------------------------------ club accounts' own profiles and codes

  /// Profiles by coach user id (`u-` + login email).
  final profiles = <String, AccountProfile>{};

  /// False: a club account without a stored profile reads a filled one (approved for a Trưởng
  /// CLB), so tests about other pages never meet the profile page. Tests of that page set it.
  bool requireProfiles = false;
  final uploadedProfileFiles = <String>[];

  /// Each account's signature (a PNG), as `documents/profiles/<uid>/signature-*.png` keeps it.
  final signatures = <String, Uint8List>{};
  final headInviteList = <HeadInvite>[];
  final staffPasswords = <String, String>{};

  String? get _uid => session.email == null ? null : 'u-${session.email}';
  bool get _fullClubAccount => session.role == SessionRole.club && (session.clubless || (session.club?.fullAccess ?? false));
  bool _headLogin(String? email) => positions[email] == MemberPosition.clubHead;
  bool get _staffViewsPeople =>
      const {StaffRole.master, StaffRole.accountant, StaffRole.generalSecretary, StaffRole.president}.contains(session.staffRole);

  AccountProfile? _profileOf(String email) {
    final stored = profiles['u-$email'];
    if (stored != null || requireProfiles) return stored;
    final user = users[email];
    return AccountProfile(
      userId: 'u-$email',
      fullName: user?.$3 ?? '',
      birthYear: 1985,
      phone: '0909000000',
      files: _headLogin(email) ? {for (final f in ProfileFile.values) f: 'profiles/u-$email/${f.name}.jpg'} : const {},
      status: _headLogin(email) ? ProfileStatus.approved : null,
    );
  }

  @override
  Future<AccountProfile?> myProfile() async => _fullClubAccount ? _profileOf(session.email!) : null;

  @override
  @override
  Future<Uint8List?> mySignature() async => signatures[_uid];

  @override
  Future<void> saveMySignature(Uint8List png) async {
    if (!_fullClubAccount) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    signatures[_uid!] = png;
  }

  @override
  Future<void> deleteMySignature() async => signatures.remove(_uid);

  @override
  Future<String> uploadProfileFile(PickedFile file) async {
    if (!_fullClubAccount) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final path = 'profiles/$_uid/${_next('f')}-${file.name}';
    uploadedProfileFiles.add(path);
    return path;
  }

  /// Like SQL save_my_profile.
  @override
  Future<List<String>> saveMyProfile(AccountProfile profile) async {
    if (!_fullClubAccount) throw const AppException('Chỉ tài khoản câu lạc bộ mới có hồ sơ cá nhân.');
    final email = session.email!;
    final head = _headLogin(email);
    if (head && !profile.papersComplete) {
      throw const AppException('Hồ sơ Trưởng CLB cần đủ ảnh CCCD hai mặt, đơn thành lập CLB và quyết định thành lập CLB.');
    }
    final old = profiles['u-$email'];
    final files = head ? profile.files : const <ProfileFile, String>{};
    final same = old != null &&
        old.fullName == profile.fullName.trim() &&
        old.birthYear == profile.birthYear &&
        ProfileFile.values.every((f) => old.files[f] == files[f]);
    final status = !head ? null : (old?.status == ProfileStatus.approved && same ? ProfileStatus.approved : ProfileStatus.pending);
    final saved = AccountProfile.fromJson({...profile.toJson(), 'user_id': 'u-$email', 'updated_at': DateTime.now().toIso8601String()})
        .withFiles(portraitPath: profile.portraitPath, files: files, qualificationPaths: profile.qualificationPaths)
        .reviewed(status, note: status == ProfileStatus.approved ? old?.reviewNote : null, at: status == null ? null : old?.reviewedAt);
    profiles['u-$email'] = saved;
    final (role, club, _) = users[email]!;
    users[email] = (role, club, saved.fullName);
    final used = {...saved.filePaths, for (final h in headLinks) ?h.decisionPath};
    return [for (final p in old?.filePaths ?? const <String>[]) if (!used.contains(p)) p];
  }

  /// "Lưu tạm" by account id (`u-<login>`), like table account_profile_drafts.
  final profileDrafts = <String, ProfileDraft>{};

  @override
  Future<ProfileDraft?> myProfileDraft() async => _fullClubAccount ? profileDrafts['u-${session.email}'] : null;

  @override
  Future<ProfileDraft> saveMyProfileDraft(AccountProfile draft) async {
    if (!_fullClubAccount) throw const AppException('Chỉ tài khoản câu lạc bộ mới có hồ sơ cá nhân.');
    final id = 'u-${session.email}';
    return profileDrafts[id] = ProfileDraft.fromRow({
      'user_id': id,
      'data': draft.toJson(),
      'updated_at': DateTime.now().add(const Duration(milliseconds: 1)).toIso8601String(),
    });
  }

  @override
  Future<void> deleteMyProfileDraft() async => profileDrafts.remove('u-${session.email}');

  ClubPerson _person(String email) {
    final (_, club, name) = users[email]!;
    return ClubPerson(
      Coach(userId: 'u-$email', email: email, fullName: name ?? '', clubId: club, active: true, position: positions[email] ?? MemberPosition.coach),
      _profileOf(email),
    );
  }

  bool _isClubAccount(String email) {
    final (role, club, _) = users[email]!;
    return role == null && !guestTournaments.containsKey(email) && !(clubList.where((c) => c.id == club).firstOrNull?.guest ?? false);
  }

  @override
  Future<List<ClubPerson>> clubPeople() async {
    if (!_staffViewsPeople) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    return [for (final email in users.keys) if (_isClubAccount(email)) _person(email)];
  }

  @override
  Future<void> reviewProfile(String userId, {required bool approve, String? note}) async {
    if (!_reviewsHeads) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final p = profiles[userId];
    if (p == null) throw const AppException('Tài khoản này chưa gửi hồ sơ.');
    profiles[userId] = p.reviewed(approve ? ProfileStatus.approved : ProfileStatus.rejected, note: note, at: DateTime.now());
  }

  /// club_head_id_cards: the federation's copy of each Trưởng CLB's papers, by account.
  final headPaperCopyMap = <String, HeadPaperCopy>{};
  final uploadedHeadPaperFiles = <String>[];

  /// SQL cap head_records (view_head_records adds the chủ tịch).
  bool get _keepsHeadPapers =>
      const {StaffRole.master, StaffRole.accountant, StaffRole.generalSecretary}.contains(session.staffRole);

  /// Like SQL head_paper_copies: the linked record of an account that has one, else its own copy.
  @override
  Future<List<HeadPaperCopy>> headPaperCopies() async {
    if (!_staffViewsPeople) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final linked = {for (final i in headInviteList) if (i.used) i.usedBy!: i};
    return [
      for (final MapEntry(key: user, value: i) in linked.entries)
        HeadPaperCopy(userId: user, files: i.files, note: i.note, updatedAt: i.updatedAt ?? i.createdAt, recordId: i.id),
      for (final c in headPaperCopyMap.values) if (!linked.containsKey(c.userId)) c,
    ];
  }

  @override
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file) async {
    if (!_keepsHeadPapers) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final path = 'head-records/heads/$userId/${_next('f')}-${file.name}';
    uploadedHeadPaperFiles.add(path);
    return path;
  }

  /// Like SQL save_head_paper_copy: into the linked record, else the account's own copy.
  @override
  Future<List<String>> saveHeadPaperCopy(HeadPaperCopy copy) async {
    if (!_keepsHeadPapers) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final record = headInviteList.where((i) => i.usedBy == copy.userId).firstOrNull;
    final old = record?.files ?? headPaperCopyMap[copy.userId]?.files ?? const {};
    if (record != null) {
      _replaceInvite(HeadInvite(
        id: record.id,
        fullName: record.fullName,
        phone: record.phone,
        code: record.code,
        createdAt: record.createdAt,
        updatedAt: DateTime.now(),
        files: copy.files,
        note: copy.note,
        usedBy: record.usedBy,
        usedAt: record.usedAt,
        usedEmail: record.usedEmail,
      ));
    } else if (copy.isEmpty) {
      headPaperCopyMap.remove(copy.userId);
    } else {
      headPaperCopyMap[copy.userId] = HeadPaperCopy(userId: copy.userId, files: copy.files, note: copy.note, updatedAt: DateTime.now());
    }
    return [for (final p in old.values) if (!copy.files.containsValue(p)) p];
  }

  @override
  Future<List<HeadInvite>> headInvites() async {
    if (!_reviewsHeads && session.staffRole != StaffRole.president) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    return [...headInviteList];
  }

  /// Papers uploaded for Trưởng CLB records, in order.
  final uploadedHeadInviteFiles = <String>[];

  @override
  Future<String> uploadHeadInviteFile(PickedFile file) async {
    // storage: cap head_records, which masters and the kế toán hold
    if (!_reviewsHeads) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final path = 'head-records/invites/${_next('f')}-${file.name}';
    uploadedHeadInviteFiles.add(path);
    return path;
  }

  /// Like SQL save_head_invite, with its error codes and the link to an account that already has
  /// this name and phone.
  @override
  Future<HeadInviteSaved> saveHeadInvite({
    String? id,
    required String fullName,
    required String phone,
    Map<ProfileFile, String> files = const {},
    String? note,
  }) async {
    Never fail(String code) => throw AppException.from(PostgrestException(message: code, code: 'P0001'));
    if (!_reviewsHeads) fail('not_allowed');
    final name = fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    final n = note?.trim() ?? '';
    if (name.length < 2 || name.length > 120 || n.length > 500) fail('invalid_invite');
    final p = phoneKey(phone);
    if (phone.trim().length > 30 || p.length < 8 || p.length > 12) fail('invalid_phone');
    final old = id == null ? null : headInviteList.where((i) => i.id == id).firstOrNull;
    if (id != null && old == null) fail('invite_not_found');
    if (old != null && old.used) fail('invite_used');
    if (headInviteList.any((i) => !i.used && i.id != id && i.matches(name, phone))) fail('head_record_exists');
    var record = HeadInvite(
      id: old?.id ?? _next('i'),
      fullName: name,
      phone: phone.trim(),
      code: old?.code ?? 'TR${(_id * 7919).toString().padLeft(8, '0').substring(0, 8)}',
      createdAt: old?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
      files: {...files},
      note: n.isEmpty ? null : n,
    );
    // a Trưởng CLB account with this name and phone, no record and no copy of its own
    final heads = [
      for (final MapEntry(key: login, value: u) in users.entries)
        if (positions[login] == MemberPosition.clubHead &&
            record.matches(profiles['u-$login']?.fullName ?? u.$3 ?? '', profiles['u-$login']?.phone ?? signUpPhones[login] ?? '') &&
            !headInviteList.any((i) => i.usedBy == 'u-$login') &&
            !headPaperCopyMap.containsKey('u-$login'))
          login,
    ];
    if (heads.length == 1) record = record.copyWith(usedBy: 'u-${heads.single}', usedAt: DateTime.now(), usedEmail: heads.single);
    if (old == null) {
      headInviteList.insert(0, record);
    } else {
      _replaceInvite(record);
    }
    return (
      id: record.id,
      unused: [for (final f in old?.files.values ?? const <String>[]) if (!files.containsValue(f)) f],
      linkedEmail: heads.length == 1 ? heads.single : null,
    );
  }

  void _replaceInvite(HeadInvite record) =>
      headInviteList[headInviteList.indexWhere((i) => i.id == record.id)] = record;

  HeadInvite _invite(String id) {
    final i = headInviteList.where((x) => x.id == id).firstOrNull;
    if (i == null) throw const AppException('Không tìm thấy hồ sơ Trưởng CLB này (có thể đã bị xóa).');
    return i;
  }

  @override
  Future<void> deleteHeadInvite(String id) async {
    if (!_reviewsHeads) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    headInviteList.remove(_invite(id));
  }

  @override
  Future<void> confirmHeadDecision(String linkId, {required bool confirm, String? note}) async {
    if (!_reviewsHeads) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    final h = headLinks.firstWhere((x) => x.id == linkId);
    if (h.decisionPath == null) throw const AppException('Câu lạc bộ này chưa có quyết định thành lập.');
    _replace(_link(h, note: note ?? '', confirmedAt: confirm ? DateTime.now() : null, clearConfirmed: !confirm));
  }

  /// Clubs of the signed-in Trưởng CLB (approved links).
  Set<String> get _myClubIds => {for (final h in headLinks) if (h.userId == session.email && h.approved && h.clubId != null) h.clubId!};

  @override
  Future<List<ClubPerson>> myClubStaff() async {
    final mine = _myClubIds;
    return [
      for (final email in users.keys)
        if (_isClubAccount(email) && !_headLogin(email) && mine.contains(users[email]!.$2)) _person(email),
    ];
  }

  @override
  Future<void> createClubStaff({
    required String clubId,
    required MemberPosition position,
    required String username,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    if (!_myClubIds.contains(clubId)) throw const AppException('Câu lạc bộ này không thuộc tài khoản Trưởng CLB của bạn.');
    if (users.entries.any((e) => e.value.$2 == clubId && positions[e.key] == position && _isClubAccount(e.key))) {
      throw const AppException('Câu lạc bộ đã có tài khoản này: mỗi câu lạc bộ 1 HLV và 1 trợ giảng.');
    }
    final login = loginToEmail(username);
    if (users.containsKey(login)) throw const AppException('Tên tài khoản này đã có người dùng. Chọn tên khác.');
    users[login] = (null, clubId, fullName.trim());
    positions[login] = position;
    staffPasswords[login] = password;
  }

  String _staffLogin(String userId) {
    final email = userId.startsWith('u-') ? userId.substring(2) : userId;
    if (!users.containsKey(email) || _headLogin(email) || !_myClubIds.contains(users[email]!.$2)) {
      throw const AppException('Tài khoản này không thuộc câu lạc bộ của bạn.');
    }
    return email;
  }

  @override
  Future<void> resetClubStaffPassword(String userId, String password) async => staffPasswords[_staffLogin(userId)] = password;

  @override
  Future<void> removeClubStaff(String userId) async {
    final email = _staffLogin(userId);
    users.remove(email);
    profiles.remove('u-$email');
  }

  // ------------------------------------------------------------ weigh-in

  final weighInList = <WeighIn>[];

  @override
  Future<List<WeighIn>> weighIns(String tournamentId) async => [for (final w in weighInList) if (w.tournamentId == tournamentId) w];

  @override
  Future<void> setWeighIn(WeighIn weighIn) async => weighInList
    ..removeWhere((w) => w.registrationId == weighIn.registrationId)
    ..add(weighIn);

  @override
  Future<void> clearWeighIn(String registrationId) async => weighInList.removeWhere((w) => w.registrationId == registrationId);

  @override
  Future<void> moveRegistration(String registrationId, String category) async {
    final i = registrationList.indexWhere((r) => r.id == registrationId);
    if (i < 0) return;
    final t = tournamentList.where((t) => t.id == registrationList[i].tournamentId).firstOrNull;
    if (t != null && !t.categories.contains(category)) {
      throw AppException.from(const PostgrestException(message: 'category_not_in_tournament'));
    }
    registrationList[i] = registrationList[i].withCategory(category);
  }

  final weighConfirmationList = <WeighInConfirmation>[];

  @override
  Future<void> setWeighTolerance(String tournamentId, double? kg, {bool female = false}) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    tournamentList[i] = female
        ? tournamentList[i].copyWith(weighToleranceFemale: kg, clearWeighToleranceFemale: kg == null)
        : tournamentList[i].copyWith(weighTolerance: kg ?? 0);
  }

  /// The athletes file last exported for SET, per tournament.
  final setExportList = <String, SetExportSnapshot>{};

  @override
  Future<SetExportSnapshot?> setExport(String tournamentId) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    return setExportList[tournamentId];
  }

  @override
  Future<void> saveSetExport(String tournamentId, List<List<String>> lines) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    setExportList[tournamentId] = SetExportSnapshot(lines: [for (final l in lines) [...l]], exportedAt: DateTime.now());
  }

  @override
  Future<List<WeighInConfirmation>> weighInConfirmations(String tournamentId) async =>
      [for (final c in weighConfirmationList) if (c.tournamentId == tournamentId) c];

  @override
  Future<void> saveWeighInConfirmation(WeighInConfirmation c) async => weighConfirmationList
    ..removeWhere((x) => x.tournamentId == c.tournamentId && x.clubId == c.clubId)
    ..add(WeighInConfirmation(
        tournamentId: c.tournamentId, clubId: c.clubId, signerName: c.signerName, signature: c.signature, confirmedAt: DateTime.now()));

  @override
  Future<Map<String, DateTime>> weighInConfirmedAt(String tournamentId) async =>
      {for (final c in weighConfirmationList) if (c.tournamentId == tournamentId) c.clubId: c.confirmedAt!};

  final weighLinkList = <WeighLink>[];

  /// Set by a test to make the scales' tablets lose the connection.
  bool stationOffline = false;

  @override
  Future<WeighLink?> weighLink(String tournamentId) async => weighLinkList.where((w) => w.tournamentId == tournamentId).firstOrNull;

  @override
  Future<WeighLink> openWeighLink(String tournamentId, int days) async {
    await closeWeighLink(tournamentId);
    final today = DateTime.now();
    final w = WeighLink(
        tournamentId: tournamentId, token: _next('scales'), expiresAt: DateTime(today.year, today.month, today.day + days));
    weighLinkList.add(w);
    return w;
  }

  @override
  Future<void> closeWeighLink(String tournamentId) async => weighLinkList.removeWhere((w) => w.tournamentId == tournamentId);

  WeighLink _station(String token) {
    if (stationOffline) throw const AppException('Không kết nối được máy chủ.');
    return weighLinkList.where((w) => w.token == token && w.active).firstOrNull ??
        (throw const AppException('Link cân đã đóng hoặc hết hạn. Xin thư ký giải link mới.'));
  }

  @override
  Future<WeighStation?> weighStation(String token) async {
    if (stationOffline) _station(token);
    final link = weighLinkList.where((w) => w.token == token && w.active).firstOrNull;
    if (link == null) return null;
    final t = tournamentList.firstWhere((t) => t.id == link.tournamentId);
    final all = [for (final r in registrationList) if (r.tournamentId == t.id) r];
    return WeighStation(
      tournament: t,
      expiresAt: link.expiresAt,
      entries: [for (final r in all) if (!r.isCoach && isWeightCategory(t, r.category)) r],
      units: {for (final r in all) r.clubId: clubList.firstWhere((c) => c.id == r.clubId).name},
      officials: [for (final r in all) if (r.isCoach) StationOfficial(clubId: r.clubId, name: r.fullName, role: r.category, cardCodes: {?r.cardCode}, portraitPath: r.portraitPath)],
      cardCodes: {for (final r in all) if (!r.isCoach) r.id!: {?r.cardCode}},
      weighIns: {for (final w in weighInList) if (w.tournamentId == t.id) w.registrationId: w},
      confirmed: {for (final c in weighConfirmationList) if (c.tournamentId == t.id) c.clubId: (c.signerName, c.signerRole)},
    );
  }

  @override
  Future<void> saveStationWeight(String token, Registration r, double? kg, WeighResult? result) async {
    final t = _station(token).tournamentId;
    if (weighConfirmationList.any((c) => c.tournamentId == t && c.clubId == r.clubId)) {
      throw const AppException('Đơn vị đã ký xác nhận. Cần sửa: báo thư ký giải.');
    }
    if (result == null) return clearWeighIn(r.id!);
    await setWeighIn(WeighIn(registrationId: r.id!, tournamentId: t, category: r.category, result: result, weightKg: kg));
  }

  @override
  Future<void> confirmStationUnit(String token, String clubId, String signerName, Uint8List signature, {String? card}) async {
    final t = _station(token).tournamentId;
    final o = card == null ? null : registrationList.where((r) => r.tournamentId == t && r.clubId == clubId && r.isCoach && r.cardCode == card).first;
    weighConfirmationList.add(WeighInConfirmation(
        tournamentId: t, clubId: clubId, signerName: o?.fullName ?? signerName, signerRole: o?.category, signature: signature, confirmedAt: DateTime.now()));
  }

  @override
  Future<void> deleteWeighInConfirmation(String tournamentId, String clubId) async =>
      weighConfirmationList.removeWhere((x) => x.tournamentId == tournamentId && x.clubId == clubId);

  @override
  Future<void> setCategoryMinimums(String tournamentId, int entries, int units) async {
    if (!_ownsTournament(tournamentId) && _grant(tournamentId) != TournamentAccessLevel.edit) {
      throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    }
    final i = tournamentList.indexWhere((t) => t.id == tournamentId);
    tournamentList[i] = tournamentList[i].copyWith(minCategoryEntries: entries, minCategoryUnits: units);
  }

  // ------------------------------------------------------------ SET seeds

  final entrySeedList = <EntrySeed>[];

  @override
  Future<List<EntrySeed>> entrySeeds(String tournamentId) async =>
      session.staffRole != StaffRole.master ? [] : [for (final s in entrySeedList) if (s.tournamentId == tournamentId) s];

  @override
  Future<void> setEntrySeeds(List<EntrySeed> seeds, {List<String> clear = const []}) async {
    if (session.staffRole != StaffRole.master) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    entrySeedList.removeWhere((s) => clear.contains(s.registrationId) || seeds.any((x) => x.registrationId == s.registrationId));
    entrySeedList.addAll(seeds);
  }
}
