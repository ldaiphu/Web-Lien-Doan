import 'dart:typed_data';

import 'package:data/data.dart';

/// In-memory repository for widget tests.
class FakeRepository implements LienDoanRepository {
  static const validCode = 'CLB123456';
  static const adminEmail = 'admin@example.com';
  static const adminPassword = 'secret123';

  SessionInfo session = SessionInfo.none;
  final clubList = <Club>[
    Club(id: 'c1', name: 'Quang Trung Karate', accessCode: validCode, codeExpiresAt: DateTime(2099)),
    const Club(id: 'c2', name: 'Karate Center'),
  ];
  final athleteList = <Athlete>[
    const Athlete(id: 'a1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', beltRank: 'Đai xanh'),
    const Athlete(id: 'a2', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ', beltCertificateNo: 'CN-01'),
    const Athlete(id: 'a3', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam'),
  ];
  final tournamentList = <Tournament>[
    Tournament(id: 't1', name: 'Giải vô địch các CLB năm 2027', startDate: DateTime(2027, 3, 12), days: 2, categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ']),
  ];
  final registrationList = <Registration>[];

  String? get _club => session.club?.clubId;
  bool get _admin => session.role == SessionRole.admin;

  @override
  Future<SessionInfo> restoreSession() async => session;

  @override
  Future<ClubAccess> claimClub(String code) async {
    final club = clubList.where((c) => c.accessCode == code.trim() && c.hasActiveCode).firstOrNull;
    if (club == null) throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
    final access = ClubAccess(clubId: club.id, clubName: club.name, expiresAt: club.codeExpiresAt!);
    session = SessionInfo(role: SessionRole.club, club: access);
    return access;
  }

  @override
  Future<void> releaseClub() async => session = SessionInfo.none;

  @override
  Future<SessionInfo> adminSignIn(String email, String password) async {
    if (email != adminEmail || password != adminPassword) throw const AppException('Email hoặc mật khẩu không đúng.');
    return session = const SessionInfo(role: SessionRole.admin, email: adminEmail);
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
  Future<List<Club>> clubs() async => _admin ? [...clubList] : clubList.where((c) => c.id == _club).toList();

  @override
  Future<Club> createClub(String name) async {
    final c = Club(id: 'c${clubList.length + 1}', name: name);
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
  Future<List<Athlete>> athletes({String? clubId}) async =>
      athleteList.where((a) => _admin || a.clubId == _club).toList();

  @override
  Future<Athlete> saveAthlete(Athlete athlete) async {
    final saved = Athlete(
      id: athlete.id ?? 'a${athleteList.length + 1}',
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
      registrationList.where((r) => _admin || r.clubId == _club).toList();

  @override
  Future<void> saveRegistration(Registration r) async {
    registrationList.add(Registration(
      id: 'r${registrationList.length + 1}',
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
}
