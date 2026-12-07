import 'dart:typed_data';

import 'package:data/data.dart';

/// In-memory repository for widget tests. Accounts (password [password]):
/// master / viewer staff, and a coach of club c1.
class FakeRepository implements LienDoanRepository {
  static const validCode = 'CLB123456';
  static const password = 'secret123';
  static const masterEmail = 'master@example.com';
  static const viewerEmail = 'viewer@example.com';
  static const coachEmail = 'coach@example.com';

  SessionInfo session = SessionInfo.none;

  /// email → (role, club id, coach name)
  final users = <String, (StaffRole?, String?, String?)>{
    masterEmail: (StaffRole.master, null, null),
    viewerEmail: (StaffRole.viewer, null, null),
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
    BeltExam(id: 'e1', name: 'Kỳ thi thăng đai quý I/2099', examDate: DateTime(2099, 2, 25), location: 'Đà Lạt'),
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
  Future<SessionInfo> signIn(String email, String password) async {
    final user = users[email.trim()];
    if (user == null || password != FakeRepository.password) throw const AppException('Email hoặc mật khẩu không đúng.');
    final (role, clubId, coach) = user;
    if (role != null) return session = SessionInfo(role: SessionRole.staff, email: email, staffRole: role);
    final club = clubList.firstWhere((c) => c.id == clubId);
    return session = SessionInfo(
      role: SessionRole.club,
      email: email,
      club: ClubAccess(clubId: club.id, clubName: club.name, coachName: coach),
    );
  }

  @override
  Future<String> registerCoach({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    required String clubCode,
  }) async {
    final club = clubList.where((c) => c.accessCode == clubCode.trim() && c.hasActiveCode).firstOrNull;
    if (club == null) throw const AppException('Mã câu lạc bộ không đúng hoặc đã hết hạn.');
    if (users.containsKey(email)) throw const AppException('Email này đã có tài khoản.');
    users[email] = (null, club.id, fullName);
    return club.name;
  }

  @override
  Future<void> signOut() async => session = SessionInfo.none;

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
      male: people.values.where((r) => r.gender == 'Nam').length,
      female: people.values.where((r) => r.gender == 'Nữ').length,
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
  Future<void> saveTournament(Tournament tournament) async {}
  @override
  Future<void> deleteTournament(String id) async {}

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
          if (role != null) StaffMember(userId: 'u-$email', email: email, role: role),
      ];
  @override
  Future<void> createStaff(String email, String password, StaffRole role) async => users[email] = (role, null, null);
  @override
  Future<void> setStaffRole(String userId, StaffRole role) async {}
  @override
  Future<void> removeStaff(String userId) async {}
  @override
  Future<void> resetStaffPassword(String userId, String password) async {}

  @override
  Future<List<Coach>> coaches() async => [
        for (final MapEntry(key: email, value: (role, club, name)) in users.entries)
          if (role == null) Coach(userId: 'u-$email', email: email, fullName: name!, clubId: club!, active: true),
      ];
  @override
  Future<void> updateCoach(String userId, {bool? active, String? clubId}) async {}
  @override
  Future<void> removeCoach(String userId) async {}

  // ---------------------------------------------------------------- news, exams, achievements, documents

  @override
  Future<List<Post>> posts() async => [...postList];
  @override
  Future<void> savePost(Post post) async {
    postList.removeWhere((p) => p.id == post.id);
    postList.insert(0, Post(id: post.id ?? _next('p'), title: post.title, category: post.category, pinned: post.pinned));
  }

  @override
  Future<void> deletePost(Post post) async => postList.removeWhere((p) => p.id == post.id);
  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType) async => 'news/x.jpg';
  @override
  String publicImageUrl(String path) => 'https://example.invalid/$path';

  @override
  Future<List<BeltExam>> beltExams() async => [...examList];
  @override
  Future<void> saveBeltExam(BeltExam exam) async {}
  @override
  Future<void> deleteBeltExam(String id) async {}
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

  bool get _admin => session.staffRole == StaffRole.master || session.staffRole == StaffRole.admin;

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
}
