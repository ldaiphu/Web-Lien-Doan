import 'dart:math';
import 'dart:typed_data';

import 'package:data/src/errors.dart';
import 'package:data/src/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Who the current browser session is.
enum SessionRole { none, club, admin }

class SessionInfo {
  final SessionRole role;
  final ClubAccess? club;
  final String? email;

  const SessionInfo({required this.role, this.club, this.email});

  static const none = SessionInfo(role: SessionRole.none);
}

/// All server operations used by the UI. Kept abstract so widgets can be tested with a fake.
abstract class LienDoanRepository {
  Future<SessionInfo> restoreSession();
  Future<ClubAccess> claimClub(String code);
  Future<void> releaseClub();
  Future<SessionInfo> adminSignIn(String email, String password);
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
  Future<SessionInfo> restoreSession() => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) return SessionInfo.none;
        if (!user.isAnonymous && await _isAdmin()) {
          return SessionInfo(role: SessionRole.admin, email: user.email);
        }
        final club = await _myClub();
        return club == null ? SessionInfo.none : SessionInfo(role: SessionRole.club, club: club);
      });

  Future<bool> _isAdmin() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    final rows = await _db.from('admins').select('user_id').eq('user_id', uid);
    return rows.isNotEmpty;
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
  Future<SessionInfo> adminSignIn(String email, String password) => _guard(() async {
        if (_db.auth.currentUser != null) await _db.auth.signOut();
        await _db.auth.signInWithPassword(email: email.trim(), password: password);
        if (!await _isAdmin()) {
          await _db.auth.signOut();
          throw const AppException('Tài khoản này không có quyền quản trị.');
        }
        return SessionInfo(role: SessionRole.admin, email: _db.auth.currentUser?.email);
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
        final rows = await _db.from('clubs').select().order('name');
        return rows.map(Club.fromJson).toList();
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
}
