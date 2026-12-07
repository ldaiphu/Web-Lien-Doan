import 'dart:math';
import 'dart:typed_data';

import 'package:data/src/contact_models.dart';
import 'package:data/src/errors.dart';
import 'package:data/src/federation_models.dart';
import 'package:data/src/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Who the current browser session is.
/// - club: a coach (HLV) account or an access-code session, acting for one club;
/// - staff: a federation account with a [StaffRole].
enum SessionRole { none, club, staff }

class SessionInfo {
  final SessionRole role;
  final ClubAccess? club;
  final String? email;
  final StaffRole? staffRole;

  const SessionInfo({required this.role, this.club, this.email, this.staffRole});

  static const none = SessionInfo(role: SessionRole.none);
}

/// File picked in a form (document upload).
class PickedFile {
  final Uint8List bytes;
  final String name;
  final String mimeType;

  const PickedFile(this.bytes, this.name, this.mimeType);
}

/// All server operations used by the UI. Kept abstract so widgets can be tested with a fake.
abstract class LienDoanRepository {
  Future<SessionInfo> restoreSession();
  Future<ClubAccess> claimClub(String code);
  Future<void> releaseClub();

  /// Email/password sign-in for coaches and staff; the role comes from the server.
  Future<SessionInfo> signIn(String email, String password);

  /// Creates a coach account bound to the club of [clubCode]; returns the club name.
  Future<String> registerCoach({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    required String clubCode,
  });
  Future<void> signOut();

  Future<OverviewStats> overviewStats();
  Future<TournamentStats> tournamentStats(String tournamentId);

  Future<List<Club>> clubs();
  Future<Club> createClub(String name);
  Future<void> renameClub(String id, String name);
  Future<void> setClubCode(String id, String code, DateTime expiresAt);
  Future<void> revokeClubCode(String id);
  Future<void> deleteClub(String id);

  /// Athletes visible to the session, optionally limited to one club.
  Future<List<Athlete>> athletes({String? clubId});
  Future<Athlete> saveAthlete(Athlete athlete);
  Future<void> deleteAthlete(Athlete athlete);

  Future<List<Tournament>> tournaments();
  Future<void> saveTournament(Tournament tournament);
  Future<void> deleteTournament(String id);

  Future<List<Registration>> registrations({String? clubId});
  Future<void> saveRegistration(Registration registration);
  Future<void> deleteRegistration(Registration registration);

  /// Uploads an image under the club's folder and returns its storage path.
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType});
  Future<void> removeImages(List<String> paths);

  /// Short-lived URLs for private images, keyed by storage path.
  Future<Map<String, String>> imageUrls(Iterable<String> paths);

  // staff (master)
  Future<List<StaffMember>> staff();
  Future<void> createStaff(String email, String password, StaffRole role);
  Future<void> setStaffRole(String userId, StaffRole role);
  Future<void> removeStaff(String userId);
  Future<void> resetStaffPassword(String userId, String password);

  // coaches
  Future<List<Coach>> coaches();
  Future<void> updateCoach(String userId, {bool? active, String? clubId});
  Future<void> removeCoach(String userId);

  // news
  Future<List<Post>> posts();
  Future<void> savePost(Post post);
  Future<void> deletePost(Post post);
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType);
  String publicImageUrl(String path);

  // belt exams
  Future<List<BeltExam>> beltExams();
  Future<void> saveBeltExam(BeltExam exam);
  Future<void> deleteBeltExam(String id);
  Future<List<BeltExamEntry>> beltExamEntries();
  Future<void> saveBeltExamEntry(BeltExamEntry entry);
  Future<void> deleteBeltExamEntry(String id);

  // achievements
  Future<List<Achievement>> achievements();
  Future<void> saveAchievement(Achievement achievement);
  Future<void> deleteAchievement(String id);

  // documents
  Future<List<ClubDocument>> documents();
  Future<void> sendDocument(ClubDocument meta, PickedFile file);
  Future<void> deleteDocument(ClubDocument doc);
  Future<String?> documentUrl(String path);

  // contact page (public read)
  Future<List<ClubContact>> clubDirectory();

  /// Contact fields of one club: master/admin for any club, a coach for their own.
  Future<void> updateClubContact(ClubContact contact);
  Future<FederationInfo> federationInfo();
  Future<void> saveFederationInfo(FederationInfo info);
}

class SupabaseLienDoanRepository implements LienDoanRepository {
  static const bucket = 'athlete-files';
  static const _urlTtl = Duration(hours: 1);

  final SupabaseClient _db;
  final _urlCache = <String, (String, DateTime)>{};
  final _random = Random.secure();

  SupabaseLienDoanRepository(this._db);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // ------------------------------------------------------------ session

  @override
  Future<SessionInfo> restoreSession() => _guard(_currentSession);

  Future<SessionInfo> _currentSession() async {
    final user = _db.auth.currentUser;
    if (user == null) return SessionInfo.none;
    if (!user.isAnonymous) {
      final role = StaffRole.parse(await _db.rpc('staff_role'));
      if (role != null) return SessionInfo(role: SessionRole.staff, email: user.email, staffRole: role);
      final coach = await _db.rpc('my_coach') as List;
      if (coach.isNotEmpty) {
        final c = coach.first as Map<String, dynamic>;
        if (c['active'] != true) return SessionInfo.none;
        return SessionInfo(
          role: SessionRole.club,
          email: user.email,
          club: ClubAccess(
            clubId: c['club_id'] as String,
            clubName: c['club_name'] as String,
            coachName: c['full_name'] as String?,
          ),
        );
      }
    }
    final club = await _myClub();
    return club == null ? SessionInfo.none : SessionInfo(role: SessionRole.club, club: club);
  }

  Future<ClubAccess?> _myClub() async {
    final rows = await _db.rpc('my_club') as List;
    return rows.isEmpty ? null : ClubAccess.fromJson(rows.first as Map<String, dynamic>);
  }

  @override
  Future<ClubAccess> claimClub(String code) => _guard(() async {
        if (_db.auth.currentUser == null) await _db.auth.signInAnonymously();
        final rows = await _db.rpc('claim_club', params: {'p_code': code.trim()}) as List;
        if (rows.isEmpty) throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
        return ClubAccess.fromJson(rows.first as Map<String, dynamic>);
      });

  @override
  Future<void> releaseClub() => _guard(() async {
        if (_db.auth.currentUser == null) return;
        await _db.rpc('release_club');
        if (_db.auth.currentUser?.isAnonymous ?? false) await _db.auth.signOut();
      });

  @override
  Future<SessionInfo> signIn(String email, String password) => _guard(() async {
        if (_db.auth.currentUser != null) await _db.auth.signOut();
        await _db.auth.signInWithPassword(email: email.trim(), password: password);
        final session = await _currentSession();
        if (session.role == SessionRole.none) {
          await _db.auth.signOut();
          throw const AppException('Tài khoản chưa được gắn với câu lạc bộ hoặc đã bị khóa. Vui lòng liên hệ liên đoàn.');
        }
        return session;
      });

  @override
  Future<String> registerCoach({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    required String clubCode,
  }) =>
      _guard(() async {
        final res = await _db.functions.invoke('register-coach', body: {
          'email': email.trim(),
          'password': password,
          'full_name': fullName.trim(),
          'phone': phone?.trim(),
          'club_code': clubCode.trim(),
        });
        return (res.data as Map)['club_name'] as String;
      });

  @override
  Future<void> signOut() => _guard(() async {
        _urlCache.clear();
        await _db.auth.signOut();
      });

  // ------------------------------------------------------------ stats

  @override
  Future<OverviewStats> overviewStats() => _guard(() async {
        final j = await _db.rpc('overview_stats') as Map<String, dynamic>;
        return OverviewStats.fromJson(j);
      });

  @override
  Future<TournamentStats> tournamentStats(String tournamentId) => _guard(() async {
        final j = await _db.rpc('tournament_stats', params: {'p_tournament': tournamentId}) as Map<String, dynamic>;
        return TournamentStats.fromJson(j);
      });

  // ------------------------------------------------------------ clubs

  @override
  Future<List<Club>> clubs() => _guard(() async {
        // Access codes only come back for master/admin (and a club's own code).
        final rows = await _db.rpc('list_clubs') as List;
        return rows.cast<Map<String, dynamic>>().map(Club.fromJson).toList();
      });

  @override
  Future<Club> createClub(String name) => _guard(() async {
        final row = await _db.from('clubs').insert({'name': name.trim()}).select().single();
        return Club.fromJson(row);
      });

  @override
  Future<void> renameClub(String id, String name) =>
      _guard(() => _db.from('clubs').update({'name': name.trim()}).eq('id', id));

  @override
  Future<void> setClubCode(String id, String code, DateTime expiresAt) => _guard(() => _db.from('clubs').update({
        'access_code': code.trim(),
        'code_expires_at': expiresAt.toUtc().toIso8601String(),
        'code_updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id));

  @override
  Future<void> revokeClubCode(String id) => _guard(() => _db.from('clubs').update({
        'access_code': null,
        'code_expires_at': null,
        'code_updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id));

  @override
  Future<void> deleteClub(String id) => _guard(() => _db.from('clubs').delete().eq('id', id));

  // ------------------------------------------------------------ athletes

  @override
  Future<List<Athlete>> athletes({String? clubId}) => _guard(() async {
        var q = _db.from('athletes').select();
        if (clubId != null) q = q.eq('club_id', clubId);
        final rows = await q.order('full_name');
        return rows.map(Athlete.fromJson).toList();
      });

  @override
  Future<Athlete> saveAthlete(Athlete a) => _guard(() async {
        final row = a.id == null
            ? await _db.from('athletes').insert(a.toJson()).select().single()
            : await _db.from('athletes').update(a.toJson()).eq('id', a.id!).select().single();
        return Athlete.fromJson(row);
      });

  @override
  Future<void> deleteAthlete(Athlete a) => _guard(() async {
        await _db.from('athletes').delete().eq('id', a.id!);
        await removeImages([?a.portraitPath, ?a.certificatePath]);
      });

  // ------------------------------------------------------------ tournaments

  @override
  Future<List<Tournament>> tournaments() => _guard(() async {
        final rows = await _db.from('tournaments').select().order('start_date');
        return rows.map(Tournament.fromJson).toList();
      });

  @override
  Future<void> saveTournament(Tournament t) => _guard(() => t.id == null
      ? _db.from('tournaments').insert(t.toJson())
      : _db.from('tournaments').update(t.toJson()).eq('id', t.id!));

  @override
  Future<void> deleteTournament(String id) => _guard(() => _db.from('tournaments').delete().eq('id', id));

  // ------------------------------------------------------------ registrations

  @override
  Future<List<Registration>> registrations({String? clubId}) => _guard(() async {
        var q = _db.from('registrations').select();
        if (clubId != null) q = q.eq('club_id', clubId);
        final rows = await q.order('created_at', ascending: false);
        return rows.map(Registration.fromJson).toList();
      });

  @override
  Future<void> saveRegistration(Registration r) => _guard(() => r.id == null
      ? _db.from('registrations').insert(r.toJson())
      : _db.from('registrations').update(r.toJson()).eq('id', r.id!));

  @override
  Future<void> deleteRegistration(Registration r) => _guard(() => _db.from('registrations').delete().eq('id', r.id!));

  // ------------------------------------------------------------ images

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) =>
      _guard(() async {
        final ext = switch (mimeType) {
          'image/png' => 'png',
          'image/webp' => 'webp',
          'image/gif' => 'gif',
          _ => 'jpg',
        };
        final id = List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        final path = '$clubId/$id.$ext';
        await _db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mimeType));
        return path;
      });

  @override
  Future<void> removeImages(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(bucket).remove(paths);
      paths.forEach(_urlCache.remove);
    } catch (_) {
      // Orphaned files are harmless; never block the main action on cleanup.
    }
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async {
    final now = DateTime.now();
    final result = <String, String>{};
    final missing = <String>[];
    for (final p in paths.toSet()) {
      final cached = _urlCache[p];
      if (cached != null && cached.$2.isAfter(now)) {
        result[p] = cached.$1;
      } else {
        missing.add(p);
      }
    }
    if (missing.isEmpty) return result;
    try {
      final signed = await _db.storage.from(bucket).createSignedUrlsResult(missing, _urlTtl.inSeconds);
      final expiry = now.add(_urlTtl - const Duration(minutes: 5));
      for (final s in signed) {
        if (s case SignedUrlSuccess(:final path, :final signedUrl)) {
          result[path] = signedUrl;
          _urlCache[path] = (signedUrl, expiry);
        }
      }
    } catch (_) {
      // Images are optional; the UI shows a placeholder.
    }
    return result;
  }
  // ------------------------------------------------------------ staff (master)

  Future<Map<String, dynamic>> _staffAction(Map<String, dynamic> body) async {
    final res = await _db.functions.invoke('manage-staff', body: body);
    return (res.data as Map).cast<String, dynamic>();
  }

  @override
  Future<List<StaffMember>> staff() => _guard(() async {
        final rows = await _db.rpc('list_staff') as List;
        return rows.cast<Map<String, dynamic>>().map(StaffMember.fromJson).toList();
      });

  @override
  Future<void> createStaff(String email, String password, StaffRole role) => _guard(
      () => _staffAction({'action': 'create', 'email': email.trim(), 'password': password, 'role': role.value}));

  @override
  Future<void> setStaffRole(String userId, StaffRole role) =>
      _guard(() => _staffAction({'action': 'set_role', 'user_id': userId, 'role': role.value}));

  @override
  Future<void> removeStaff(String userId) => _guard(() => _staffAction({'action': 'remove', 'user_id': userId}));

  @override
  Future<void> resetStaffPassword(String userId, String password) =>
      _guard(() => _staffAction({'action': 'reset_password', 'user_id': userId, 'password': password}));

  // ------------------------------------------------------------ coaches

  @override
  Future<List<Coach>> coaches() => _guard(() async {
        final rows = await _db.rpc('list_coaches') as List;
        return rows.cast<Map<String, dynamic>>().map(Coach.fromJson).toList();
      });

  @override
  Future<void> updateCoach(String userId, {bool? active, String? clubId}) => _guard(() => _db.from('club_members').update({
        'active': ?active,
        'club_id': ?clubId,
      }).eq('user_id', userId));

  @override
  Future<void> removeCoach(String userId) => _guard(() => _db.from('club_members').delete().eq('user_id', userId));

  // ------------------------------------------------------------ news

  static const publicBucket = 'public-media';

  @override
  Future<List<Post>> posts() => _guard(() async {
        final rows = await _db.from('posts').select().order('pinned', ascending: false).order('created_at', ascending: false);
        return rows.map(Post.fromJson).toList();
      });

  @override
  Future<void> savePost(Post p) => _guard(() => p.id == null
      ? _db.from('posts').insert(p.toJson())
      : _db.from('posts').update(p.toJson()).eq('id', p.id!));

  @override
  Future<void> deletePost(Post p) => _guard(() async {
        await _db.from('posts').delete().eq('id', p.id!);
        if (p.coverPath != null) {
          try {
            await _db.storage.from(publicBucket).remove([p.coverPath!]);
          } catch (_) {
            // A leftover cover image is harmless.
          }
        }
      });

  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType) => _guard(() async {
        final path = 'posts/${_randomId()}.${_imageExt(mimeType)}';
        await _db.storage.from(publicBucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mimeType));
        return path;
      });

  @override
  String publicImageUrl(String path) => _db.storage.from(publicBucket).getPublicUrl(path);

  // ------------------------------------------------------------ belt exams

  @override
  Future<List<BeltExam>> beltExams() => _guard(() async {
        final rows = await _db.from('belt_exams').select().order('exam_date', ascending: false);
        return rows.map(BeltExam.fromJson).toList();
      });

  @override
  Future<void> saveBeltExam(BeltExam e) => _guard(() => e.id == null
      ? _db.from('belt_exams').insert(e.toJson())
      : _db.from('belt_exams').update(e.toJson()).eq('id', e.id!));

  @override
  Future<void> deleteBeltExam(String id) => _guard(() => _db.from('belt_exams').delete().eq('id', id));

  @override
  Future<List<BeltExamEntry>> beltExamEntries() => _guard(() async {
        final rows = await _db.from('belt_exam_entries').select().order('full_name');
        return rows.map(BeltExamEntry.fromJson).toList();
      });

  @override
  Future<void> saveBeltExamEntry(BeltExamEntry e) => _guard(() => e.id == null
      ? _db.from('belt_exam_entries').insert(e.toJson())
      : _db.from('belt_exam_entries').update(e.toJson()).eq('id', e.id!));

  @override
  Future<void> deleteBeltExamEntry(String id) => _guard(() => _db.from('belt_exam_entries').delete().eq('id', id));

  // ------------------------------------------------------------ achievements

  @override
  Future<List<Achievement>> achievements() => _guard(() async {
        final rows = await _db.from('achievements').select().order('achieved_on', ascending: false);
        return rows.map(Achievement.fromJson).toList();
      });

  @override
  Future<void> saveAchievement(Achievement a) => _guard(() => a.id == null
      ? _db.from('achievements').insert(a.toJson())
      : _db.from('achievements').update(a.toJson()).eq('id', a.id!));

  @override
  Future<void> deleteAchievement(String id) => _guard(() => _db.from('achievements').delete().eq('id', id));

  // ------------------------------------------------------------ documents

  static const documentsBucket = 'documents';

  @override
  Future<List<ClubDocument>> documents() => _guard(() async {
        final rows = await _db.from('documents').select().order('created_at', ascending: false);
        return rows.map(ClubDocument.fromJson).toList();
      });

  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) => _guard(() async {
        final folder = meta.clubId ?? 'federation';
        final dot = file.name.lastIndexOf('.');
        final ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : 'bin';
        final path = '$folder/${_randomId()}.$ext';
        await _db.storage
            .from(documentsBucket)
            .uploadBinary(path, file.bytes, fileOptions: FileOptions(contentType: file.mimeType));
        try {
          await _db.from('documents').insert({
            ...ClubDocument(
              clubId: meta.clubId,
              toFederation: meta.toFederation,
              kind: meta.kind,
              examId: meta.examId,
              tournamentId: meta.tournamentId,
              title: meta.title,
              filePath: path,
              fileName: file.name,
              mimeType: file.mimeType,
              sizeBytes: file.bytes.length,
            ).toJson(),
          });
        } catch (_) {
          await _db.storage.from(documentsBucket).remove([path]);
          rethrow;
        }
      });

  @override
  Future<void> deleteDocument(ClubDocument d) => _guard(() async {
        await _db.from('documents').delete().eq('id', d.id!);
        try {
          await _db.storage.from(documentsBucket).remove([d.filePath]);
        } catch (_) {
          // The row is gone; an orphaned file is harmless.
        }
      });

  @override
  Future<String?> documentUrl(String path) => _guard(() async {
        try {
          return await _db.storage.from(documentsBucket).createSignedUrl(path, 600);
        } catch (_) {
          return null;
        }
      });

  // ------------------------------------------------------------ contact page

  @override
  Future<List<ClubContact>> clubDirectory() => _guard(() async {
        final rows = await _db.rpc('club_directory') as List;
        return rows.cast<Map<String, dynamic>>().map(ClubContact.fromJson).toList();
      });

  @override
  Future<void> updateClubContact(ClubContact c) => _guard(() => _db.rpc('update_club_contact', params: c.toParams()));

  @override
  Future<FederationInfo> federationInfo() => _guard(() async {
        final row = await _db.from('federation_info').select().eq('id', 1).maybeSingle();
        return row == null ? FederationInfo.empty : FederationInfo.fromJson(row);
      });

  @override
  Future<void> saveFederationInfo(FederationInfo info) => _guard(() => _db
      .from('federation_info')
      .update({...info.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1));

  String _randomId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  static String _imageExt(String mimeType) => switch (mimeType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'jpg',
      };
}
