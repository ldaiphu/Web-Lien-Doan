import 'dart:typed_data';

import 'package:data/src/errors.dart';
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
  Future<SessionInfo> adminSignIn(String email, String password) => _fail();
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
}
