import 'dart:typed_data';

import 'package:data/src/contact_models.dart';
import 'package:data/src/errors.dart';
import 'package:data/src/federation_models.dart';
import 'package:data/src/models.dart';
import 'package:data/src/repository.dart';

/// Used when the build has no SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY: the static pages
/// still render, every server call fails with a clear message.
class UnconfiguredRepository implements LienDoanRepository {
  static const _error = AppException(
    'Chưa cấu hình kết nối máy chủ. Hãy build với SUPABASE_URL và SUPABASE_PUBLISHABLE_KEY.',
  );

  Future<T> _fail<T>() => Future.error(_error);

  @override
  Future<SessionInfo> restoreSession() async => SessionInfo.none;
  @override
  Future<ClubAccess> claimClub(String code) => _fail();
  @override
  Future<void> releaseClub() async {}
  @override
  Future<SessionInfo> signIn(String email, String password) => _fail();
  @override
  Future<String> registerCoach({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    required String clubCode,
  }) =>
      _fail();
  @override
  Future<void> signOut() async {}
  @override
  Future<OverviewStats> overviewStats() => _fail();
  @override
  Future<TournamentStats> tournamentStats(String tournamentId) => _fail();
  @override
  Future<List<Club>> clubs() => _fail();
  @override
  Future<Club> createClub(String name) => _fail();
  @override
  Future<void> renameClub(String id, String name) => _fail();
  @override
  Future<void> setClubCode(String id, String code, DateTime expiresAt) => _fail();
  @override
  Future<void> revokeClubCode(String id) => _fail();
  @override
  Future<void> deleteClub(String id) => _fail();
  @override
  Future<List<Athlete>> athletes({String? clubId}) => _fail();
  @override
  Future<Athlete> saveAthlete(Athlete athlete) => _fail();
  @override
  Future<void> deleteAthlete(Athlete athlete) => _fail();
  @override
  Future<List<Tournament>> tournaments() => _fail();
  @override
  Future<void> saveTournament(Tournament tournament) => _fail();
  @override
  Future<void> deleteTournament(String id) => _fail();
  @override
  Future<List<Registration>> registrations({String? clubId}) => _fail();
  @override
  Future<void> saveRegistration(Registration registration) => _fail();
  @override
  Future<void> deleteRegistration(Registration registration) => _fail();
  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) => _fail();
  @override
  Future<void> removeImages(List<String> paths) async {}
  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {};
  @override
  Future<List<StaffMember>> staff() => _fail();
  @override
  Future<void> createStaff(String email, String password, StaffRole role) => _fail();
  @override
  Future<void> setStaffRole(String userId, StaffRole role) => _fail();
  @override
  Future<void> removeStaff(String userId) => _fail();
  @override
  Future<void> resetStaffPassword(String userId, String password) => _fail();
  @override
  Future<List<Coach>> coaches() => _fail();
  @override
  Future<void> updateCoach(String userId, {bool? active, String? clubId}) => _fail();
  @override
  Future<void> removeCoach(String userId) => _fail();
  @override
  Future<List<Post>> posts() async => const [];
  @override
  Future<void> savePost(Post post) => _fail();
  @override
  Future<void> deletePost(Post post) => _fail();
  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType) => _fail();
  @override
  String publicImageUrl(String path) => '';
  @override
  Future<List<BeltExam>> beltExams() async => const [];
  @override
  Future<void> saveBeltExam(BeltExam exam) => _fail();
  @override
  Future<void> deleteBeltExam(String id) => _fail();
  @override
  Future<List<BeltExamEntry>> beltExamEntries() => _fail();
  @override
  Future<void> saveBeltExamEntry(BeltExamEntry entry) => _fail();
  @override
  Future<void> deleteBeltExamEntry(String id) => _fail();
  @override
  Future<List<Achievement>> achievements() => _fail();
  @override
  Future<void> saveAchievement(Achievement achievement) => _fail();
  @override
  Future<void> deleteAchievement(String id) => _fail();
  @override
  Future<List<ClubDocument>> documents() => _fail();
  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) => _fail();
  @override
  Future<void> deleteDocument(ClubDocument doc) => _fail();
  @override
  Future<String?> documentUrl(String path) async => null;
  @override
  Future<List<ClubContact>> clubDirectory() async => const [];
  @override
  Future<void> updateClubContact(ClubContact contact) => _fail();
  @override
  Future<FederationInfo> federationInfo() async => FederationInfo.empty;
  @override
  Future<void> saveFederationInfo(FederationInfo info) => _fail();
}
