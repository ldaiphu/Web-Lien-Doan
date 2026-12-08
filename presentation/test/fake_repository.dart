import 'dart:async';
import 'dart:typed_data';

import 'package:data/data.dart';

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
    final user = users[email];
    if (user == null || password != FakeRepository.password) {
      throw const AppException('Tên đăng nhập / email hoặc mật khẩu không đúng.');
    }
    final (role, clubId, coach) = user;
    if (role != null) {
      return session = SessionInfo(role: SessionRole.staff, email: email, staffRole: role, staffTournamentId: staffTournaments[email]);
    }
    final club = clubList.firstWhere((c) => c.id == clubId);
    return session = SessionInfo(
      role: SessionRole.club,
      email: email,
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
    String? clubCode,
    MemberPosition? position,
    String? tournamentId,
    String? unitName,
  }) async {
    final login = loginToEmail(username);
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
    final club = clubList.where((c) => c.accessCode == clubCode!.trim() && c.hasActiveCode).firstOrNull;
    if (club == null) throw const AppException('Mã câu lạc bộ không đúng hoặc đã hết hạn.');
    if (users.containsKey(login)) throw const AppException('Tên tài khoản này đã có người dùng. Chọn tên khác.');
    users[login] = (null, club.id, fullName);
    registeredPositions[login] = position;
    contactEmails[login] = email;
    return club.name;
  }

  final registeredPositions = <String, MemberPosition?>{};

  /// Login → tournament of a guest unit account / of a bound thư ký giải.
  final guestTournaments = <String, String>{};
  final staffTournaments = <String, String?>{};
  final staffZalo = <String, String?>{};
  final contactEmails = <String, String?>{};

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
    final saved = Athlete(
      id: athlete.id ?? _next('a'),
      clubId: athlete.clubId,
      fullName: athlete.fullName.trim(),
      birthYear: athlete.birthYear,
      gender: athlete.gender,
      beltRank: athlete.beltRank,
      position: athlete.position,
      positionOther: athlete.positionOther,
      certificatePaths: athlete.certificatePaths,
    );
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
    tournamentList.removeWhere((t) => t.id == tournament.id);
    tournamentList.add(tournament);
    lastRenames = renames;
  }

  Map<String, String> lastRenames = const {};

  @override
  Future<void> deleteTournament(String id) async {}
  @override
  Future<String> uploadRegulation(PickedFile file) async => 'regulations/x.pdf';
  @override
  Future<String?> regulationUrl(String path) async => null;

  final resultList = <TournamentResult>[];
  @override
  Future<List<TournamentResult>> tournamentResults() async => [...resultList];
  @override
  Future<void> saveTournamentResult(TournamentResult r, {String? id}) async {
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
    ));
  }

  @override
  Future<void> deleteTournamentResult(String id) async => resultList.removeWhere((r) => r.id == id);
  @override
  Future<int> publishTournamentResults(String tournamentId) async =>
      resultList.where((r) => r.tournamentId == tournamentId).length;

  @override
  Future<List<Registration>> registrations({String? clubId}) async =>
      registrationList.where((r) => _staff || r.clubId == _club).toList();

  @override
  Future<void> saveRegistration(Registration r) async {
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
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async => '$clubId/x.jpg';
  @override
  Future<void> removeImages(List<String> paths) async {}
  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {};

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
  Future<void> setStaffRole(String userId, StaffRole role) async {}
  @override
  Future<void> removeStaff(String userId) async {}

  final resets = <String, String>{};
  @override
  Future<void> resetPassword(String userId, String password) async => resets[userId] = password;

  @override
  Future<List<Coach>> coaches() async => [
        for (final MapEntry(key: email, value: (role, club, name)) in users.entries)
          if (role == null)
            Coach(userId: 'u-$email', email: email, fullName: name!, clubId: club!, active: true, position: MemberPosition.coach),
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
  Future<void> removeCoach(String userId) async {}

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
            phone: _boardDetails ? b.phone : null,
            photoPath: b.photoPath,
            sortOrder: b.sortOrder,
            qualification: _boardDetails ? b.qualification : null,
            qualificationPaths: _boardDetails ? b.qualificationPaths : const [],
          ),
      ];

  /// Staff and Trưởng CLB accounts see board phones and qualifications.
  bool get _boardDetails =>
      session.role == SessionRole.staff || (session.club?.fullAccess == true && session.club?.position == MemberPosition.clubHead);

  @override
  Future<void> saveBoardMember(BoardMember member) async {
    boardList.removeWhere((b) => b.id == member.id);
    boardList.add(BoardMember(
      id: member.id ?? _next('b'),
      fullName: member.fullName,
      title: member.title,
      phone: member.phone,
      qualification: member.qualification,
      qualificationPaths: member.qualificationPaths,
    ));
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
            birthYear: a.birthYear,
            gender: a.gender,
            clubName: clubList.firstWhere((c) => c.id == a.clubId).name,
            beltRank: a.beltRank,
            phone: session.role == SessionRole.none ? null : a.phone,
            achievements: achievementList.where((x) => x.athleteId == a.id).toList(),
          ),
    ];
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
    examList.removeWhere((e) => e.id != null && e.id == exam.id);
    examList.add(BeltExam(
      id: exam.id ?? _next('e'),
      name: exam.name,
      examDate: exam.examDate,
      location: exam.location,
      decisionNo: exam.decisionNo,
      registrationDeadline: exam.registrationDeadline,
      note: exam.note,
      clubId: exam.clubId,
      status: exam.status,
      resultsDue: exam.resultsDue,
      adminNote: exam.adminNote,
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
      passed: list.where((e) => e.result == ExamResult.passed).length,
      failed: list.where((e) => e.result == ExamResult.failed).length,
    );
  }

  @override
  Future<int> publishExamResults(String examId) async =>
      entryList.where((e) => e.examId == examId && e.result == ExamResult.passed).length;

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
      session.role == SessionRole.none ? const [] : feeList.where((f) => _staff || f.clubId == _club).toList();
  @override
  Future<void> confirmFee(FeeConfirmation c) async {
    final role = session.staffRole;
    final allowed = role == StaffRole.master ||
        role == StaffRole.accountant ||
        (c.kind == FeeKind.tournament && role == StaffRole.tournamentSecretary);
    if (!allowed) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
    feeList
      ..removeWhere((f) => f.kind == c.kind && f.eventId == c.eventId && f.clubId == c.clubId)
      ..add(FeeConfirmation(kind: c.kind, eventId: c.eventId, clubId: c.clubId, amount: c.amount, confirmedAt: DateTime(2027, 1, 3)));
  }

  @override
  Future<void> cancelFee(FeeKind kind, String eventId, String clubId) async =>
      feeList.removeWhere((f) => f.kind == kind && f.eventId == eventId && f.clubId == clubId);

  final notificationList = <AppNotification>[];
  final readIds = <int>{};
  @override
  Future<List<AppNotification>> notifications() async => [
        for (final n in notificationList)
          AppNotification(id: n.id, createdAt: n.createdAt, title: n.title, body: n.body, page: n.page, read: readIds.contains(n.id)),
      ];
  @override
  Future<void> markNotificationsRead(List<int> ids) async => readIds.addAll(ids);
  @override
  Future<List<BeltExamEntry>> beltExamEntries() async => entryList.where((e) => _staff || e.clubId == _club).toList();
  @override
  Future<void> saveBeltExamEntry(BeltExamEntry entry) async {
    entryList.removeWhere((e) => e.id != null && e.id == entry.id);
    entryList.add(BeltExamEntry(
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
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async {}
  @override
  Future<void> deleteDocument(ClubDocument doc) async {}
  @override
  Future<String?> documentUrl(String path) async => null;

  // ---------------------------------------------------------------- contact page

  bool get _admin => session.staffRole == StaffRole.master;

  @override
  Future<List<ClubContact>> clubDirectory() async =>
      contactList.where((c) => c.listed || _staff || c.id == _club).toList();

  @override
  Future<void> updateClubContact(ClubContact contact) async {
    if (!_admin && contact.id != _club) throw const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
    final i = contactList.indexWhere((c) => c.id == contact.id);
    contactList[i] = contact.copyWith(listed: _admin ? contact.listed : contactList[i].listed);
  }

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
    if (!_admin) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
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
    );
  }
}
