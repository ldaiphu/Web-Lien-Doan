import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:presentation/utils/format.dart';

/// Pages reachable from the sidebar.
enum AppPage { home, overview, athletes, tournaments, admin }

/// Image chosen in a form, not uploaded yet.
class PickedImage {
  final Uint8List bytes;
  final String mimeType;
  const PickedImage(this.bytes, this.mimeType);
}

/// Single app-wide state: session, cached lists and every mutation.
class AppState extends ChangeNotifier {
  final LienDoanRepository repo;

  AppState(this.repo);

  AppPage page = AppPage.home;
  SessionInfo session = SessionInfo.none;
  bool restoring = true;
  bool loading = false;
  String? loadError;

  /// One-shot message shown at the top of the content area.
  String? notice;
  bool noticeIsError = false;

  List<Tournament> tournaments = [];
  List<Club> clubs = [];
  List<Athlete> athletes = [];
  List<Registration> registrations = [];
  final Map<String, String> imageUrls = {};
  final Set<String> _pendingUrls = {};
  final Set<String> _failedUrls = {};

  /// Club an admin is acting for on the "Hồ sơ" / "Giải đấu" pages (null = all clubs).
  String? adminClubId;

  bool get isAdmin => session.role == SessionRole.admin;
  bool get isClub => session.role == SessionRole.club;
  bool get hasDataAccess => isAdmin || isClub;

  /// Club whose data the club pages act on.
  String? get activeClubId => isAdmin ? adminClubId : session.club?.clubId;

  String clubName(String? id) {
    if (id == null) return '—';
    if (session.club?.clubId == id) return session.club!.clubName;
    for (final c in clubs) {
      if (c.id == id) return c.name;
    }
    return '—';
  }

  Tournament? tournamentById(String? id) {
    for (final t in tournaments) {
      if (t.id == id) return t;
    }
    return null;
  }

  Athlete? athleteById(String? id) {
    for (final a in athletes) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Athletes for the club pages, honoring the admin's club picker.
  List<Athlete> get visibleAthletes {
    final club = activeClubId;
    final list = club == null ? athletes : athletes.where((a) => a.clubId == club).toList();
    return list..sort((a, b) => compareVi(a.fullName, b.fullName));
  }

  List<Registration> get visibleRegistrations {
    final club = activeClubId;
    return club == null ? registrations : registrations.where((r) => r.clubId == club).toList();
  }

  void go(AppPage p) {
    if (page == p) return;
    page = p;
    notice = null;
    notifyListeners();
  }

  void showNotice(String message, {bool error = false}) {
    notice = message;
    noticeIsError = error;
    notifyListeners();
  }

  void clearNotice() {
    if (notice == null) return;
    notice = null;
    notifyListeners();
  }

  // ------------------------------------------------------------ session

  Future<void> init() async {
    try {
      session = await repo.restoreSession();
    } catch (_) {
      session = SessionInfo.none;
    }
    restoring = false;
    notifyListeners();
    await refresh();
  }

  /// Reloads everything the session may see. Detects a revoked/expired club code.
  Future<void> refresh() async {
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      if (isClub) {
        final latest = await repo.restoreSession();
        if (latest.role != SessionRole.club) {
          session = SessionInfo.none;
          _clearPrivate();
          showNotice('Quyền truy cập câu lạc bộ đã hết hạn hoặc bị thu hồi. Vui lòng nhập mã mới.', error: true);
        } else {
          session = latest;
        }
      }
      tournaments = await repo.tournaments();
      if (hasDataAccess) {
        final results = await Future.wait([repo.clubs(), repo.athletes(), repo.registrations()]);
        clubs = (results[0] as List<Club>)..sort((a, b) => compareVi(a.name, b.name));
        athletes = results[1] as List<Athlete>;
        registrations = results[2] as List<Registration>;
        if (adminClubId != null && !clubs.any((c) => c.id == adminClubId)) adminClubId = null;
        // Signed URLs expire; re-sign (the repository keeps still-valid ones).
        imageUrls.clear();
        _failedUrls.clear();
        await loadImageUrls([
          for (final a in athletes) ...[?a.portraitPath, ?a.certificatePath],
          for (final r in registrations) ?r.portraitPath,
        ]);
      } else {
        _clearPrivate();
      }
    } catch (e) {
      loadError = AppException.from(e).message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _clearPrivate() {
    clubs = [];
    athletes = [];
    registrations = [];
    imageUrls.clear();
    _failedUrls.clear();
    adminClubId = null;
  }

  Future<void> claimClub(String code) async {
    final access = await repo.claimClub(code);
    session = SessionInfo(role: SessionRole.club, club: access);
    notice = null;
    await refresh();
  }

  Future<void> releaseClub() async {
    await repo.releaseClub();
    session = SessionInfo.none;
    _clearPrivate();
    notifyListeners();
  }

  Future<void> adminSignIn(String email, String password) async {
    session = await repo.adminSignIn(email, password);
    notice = null;
    await refresh();
  }

  Future<void> signOut() async {
    await repo.signOut();
    session = SessionInfo.none;
    _clearPrivate();
    notifyListeners();
  }

  void selectAdminClub(String? id) {
    adminClubId = id;
    notifyListeners();
  }

  // ------------------------------------------------------------ images

  Future<void> loadImageUrls(Iterable<String> paths) async {
    final missing = paths
        .where((p) => !imageUrls.containsKey(p) && !_pendingUrls.contains(p) && !_failedUrls.contains(p))
        .toSet();
    if (missing.isEmpty) return;
    _pendingUrls.addAll(missing);
    try {
      final urls = await repo.imageUrls(missing);
      imageUrls.addAll(urls);
      _failedUrls.addAll(missing.where((p) => !urls.containsKey(p)));
      if (urls.isNotEmpty) notifyListeners();
    } finally {
      _pendingUrls.removeAll(missing);
    }
  }

  Future<String> _upload(String clubId, PickedImage img) =>
      repo.uploadImage(clubId: clubId, bytes: img.bytes, mimeType: img.mimeType);

  // ------------------------------------------------------------ athletes

  /// Saves [athlete]; uploads new images first, removes replaced ones afterwards.
  Future<void> saveAthlete(
    Athlete athlete, {
    PickedImage? portrait,
    PickedImage? certificate,
    bool removePortrait = false,
    bool removeCertificate = false,
  }) async {
    final old = athleteById(athlete.id);
    final uploaded = <String>[];
    try {
      final portraitPath = portrait != null
          ? (uploaded..add(await _upload(athlete.clubId, portrait))).last
          : (removePortrait ? null : old?.portraitPath);
      final certificatePath = certificate != null
          ? (uploaded..add(await _upload(athlete.clubId, certificate))).last
          : (removeCertificate ? null : old?.certificatePath);
      await repo.saveAthlete(Athlete(
        id: athlete.id,
        clubId: athlete.clubId,
        fullName: athlete.fullName,
        birthYear: athlete.birthYear,
        phone: athlete.phone,
        gender: athlete.gender,
        beltRank: athlete.beltRank,
        beltCertificateNo: athlete.beltCertificateNo,
        beltCertificateDate: athlete.beltCertificateDate,
        portraitPath: portraitPath,
        certificatePath: certificatePath,
      ));
      final stale = [
        if (old?.portraitPath != null && old!.portraitPath != portraitPath) old.portraitPath!,
        if (old?.certificatePath != null && old!.certificatePath != certificatePath) old.certificatePath!,
      ].where((p) => !registrations.any((r) => r.portraitPath == p)).toList();
      await repo.removeImages(stale);
    } catch (e) {
      await repo.removeImages(uploaded);
      rethrow;
    }
    await refresh();
  }

  Future<void> deleteAthlete(Athlete athlete) async {
    await repo.deleteAthlete(Athlete(
      id: athlete.id,
      clubId: athlete.clubId,
      fullName: athlete.fullName,
      birthYear: athlete.birthYear,
      // Keep images that a registration still shows.
      portraitPath: registrations.any((r) => r.portraitPath == athlete.portraitPath) ? null : athlete.portraitPath,
      certificatePath: athlete.certificatePath,
    ));
    await refresh();
  }

  // ------------------------------------------------------------ registrations

  Future<void> saveRegistration(Registration r, {PickedImage? portrait}) async {
    String? uploaded;
    try {
      if (portrait != null) uploaded = await _upload(r.clubId, portrait);
      await repo.saveRegistration(Registration(
        id: r.id,
        tournamentId: r.tournamentId,
        clubId: r.clubId,
        athleteId: r.athleteId,
        fullName: r.fullName,
        birthYear: r.birthYear,
        gender: r.gender,
        category: r.category,
        portraitPath: uploaded ?? r.portraitPath,
      ));
    } catch (e) {
      if (uploaded != null) await repo.removeImages([uploaded]);
      rethrow;
    }
    await refresh();
  }

  Future<void> deleteRegistration(Registration r) async {
    await repo.deleteRegistration(r);
    await refresh();
  }

  // ------------------------------------------------------------ admin: clubs

  Future<void> createClub(String name) async {
    await repo.createClub(name);
    await refresh();
  }

  Future<void> renameClub(String id, String name) async {
    await repo.renameClub(id, name);
    await refresh();
  }

  Future<void> setClubCode(String id, String code, DateTime expiresAt) async {
    await repo.setClubCode(id, code, expiresAt);
    await refresh();
  }

  Future<void> revokeClubCode(String id) async {
    await repo.revokeClubCode(id);
    await refresh();
  }

  Future<void> deleteClub(String id) async {
    await repo.deleteClub(id);
    await refresh();
  }

  // ------------------------------------------------------------ admin: tournaments

  Future<void> saveTournament(Tournament t) async {
    await repo.saveTournament(t);
    await refresh();
  }

  Future<void> deleteTournament(String id) async {
    await repo.deleteTournament(id);
    await refresh();
  }
}

/// Makes [AppState] available to the widget tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Access without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
