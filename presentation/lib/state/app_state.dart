import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:presentation/utils/format.dart';

/// Pages reachable from the sidebar.
enum AppPage { home, overview, athletes, tournaments, exams, documents, contact, admin }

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
  List<Post> posts = [];
  List<BeltExam> beltExams = [];
  List<Club> clubs = [];
  List<Athlete> athletes = [];
  List<Registration> registrations = [];
  List<BeltExamEntry> examEntries = [];
  List<Achievement> achievements = [];
  List<ClubDocument> documents = [];
  List<Coach> coaches = [];
  List<StaffMember> staffMembers = [];

  /// Public contact page: club directory (hidden clubs only for staff / the club itself)
  /// and the federation office.
  List<ClubContact> directory = [];
  FederationInfo federation = FederationInfo.empty;
  final Map<String, String> imageUrls = {};
  final Set<String> _pendingUrls = {};
  final Set<String> _failedUrls = {};

  /// Club an admin is acting for on the "Hồ sơ" / "Giải đấu" pages (null = all clubs).
  String? adminClubId;

  /// Exam the "Thi thăng đai" page should open with (set from the admin page).
  String? focusExamId;

  void openExam(String id) {
    focusExamId = id;
    go(AppPage.exams);
  }

  /// Federation account of any role (sees every club).
  bool get isStaff => session.role == SessionRole.staff;
  StaffRole? get staffRole => session.staffRole;
  bool get isMaster => staffRole == StaffRole.master;

  /// Master or admin: may change any data.
  bool get canManage => staffRole == StaffRole.master || staffRole == StaffRole.admin;
  bool get isViewer => staffRole == StaffRole.viewer;

  /// Coach account or access-code session acting for one club.
  bool get isClub => session.role == SessionRole.club;
  bool get isCoach => isClub && session.club?.coachName != null;
  bool get hasDataAccess => isStaff || isClub;

  /// May add / edit / delete club data (profiles, registrations, exam entries).
  bool get canEdit => isClub || canManage;

  /// Club whose data the club pages act on.
  String? get activeClubId => isStaff ? adminClubId : session.club?.clubId;

  /// Short label of the signed-in account for the sidebar.
  String get sessionLabel {
    if (isStaff) return '${staffRole?.label ?? 'Quản trị'}: ${session.email ?? ''}';
    final club = session.club;
    if (club == null) return '';
    return club.coachName == null ? club.clubName : '${coachTitle(club.coachName!)} · ${club.clubName}';
  }

  BeltExam? examById(String? id) {
    for (final e in beltExams) {
      if (e.id == id) return e;
    }
    return null;
  }

  List<Achievement> achievementsOf(String? athleteId) =>
      achievements.where((a) => a.athleteId == athleteId).toList()
        ..sort((a, b) => (b.achievedOn ?? DateTime(0)).compareTo(a.achievedOn ?? DateTime(0)));

  List<BeltExamEntry> get visibleExamEntries {
    final club = activeClubId;
    return club == null ? examEntries : examEntries.where((e) => e.clubId == club).toList();
  }

  List<ClubDocument> get visibleDocuments {
    final club = activeClubId;
    if (club == null) return documents;
    return documents.where((d) => d.clubId == club || d.clubId == null).toList();
  }

  String publicImageUrl(String path) => repo.publicImageUrl(path);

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
      if (hasDataAccess) {
        final latest = await repo.restoreSession();
        if (latest.role != session.role) {
          session = SessionInfo.none;
          _clearPrivate();
          showNotice('Phiên làm việc đã hết hạn hoặc quyền truy cập đã bị thu hồi. Vui lòng đăng nhập lại.', error: true);
        } else {
          session = latest;
        }
      }
      final public = await Future.wait([
        repo.tournaments(),
        repo.posts(),
        repo.beltExams(),
        repo.clubDirectory(),
        repo.federationInfo(),
      ]);
      tournaments = public[0] as List<Tournament>;
      posts = public[1] as List<Post>;
      beltExams = public[2] as List<BeltExam>;
      directory = (public[3] as List<ClubContact>)..sort((a, b) => compareVi(a.name, b.name));
      federation = public[4] as FederationInfo;
      if (hasDataAccess) {
        final results = await Future.wait([
          repo.clubs(),
          repo.athletes(),
          repo.registrations(),
          repo.beltExamEntries(),
          repo.achievements(),
          repo.documents(),
          isStaff ? repo.coaches() : Future.value(<Coach>[]),
          isMaster ? repo.staff() : Future.value(<StaffMember>[]),
        ]);
        clubs = (results[0] as List<Club>)..sort((a, b) => compareVi(a.name, b.name));
        athletes = results[1] as List<Athlete>;
        registrations = results[2] as List<Registration>;
        examEntries = results[3] as List<BeltExamEntry>;
        achievements = results[4] as List<Achievement>;
        documents = results[5] as List<ClubDocument>;
        coaches = results[6] as List<Coach>;
        staffMembers = results[7] as List<StaffMember>;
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
    examEntries = [];
    achievements = [];
    documents = [];
    coaches = [];
    staffMembers = [];
    directory = [for (final c in directory) if (c.listed) c];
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

  /// Email/password sign-in for coaches and federation staff.
  Future<void> signIn(String email, String password) async {
    session = await repo.signIn(email, password);
    notice = null;
    adminClubId = null;
    await refresh();
  }

  /// Creates the coach account, then signs in with it. Returns the club name.
  Future<String> registerCoach({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    required String clubCode,
  }) async {
    final club = await repo.registerCoach(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
      clubCode: clubCode,
    );
    await signIn(email, password);
    return club;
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

  // ------------------------------------------------------------ staff & coaches

  Future<void> _run(Future<void> Function() action) async {
    await action();
    await refresh();
  }

  Future<void> createStaff(String email, String password, StaffRole role) =>
      _run(() => repo.createStaff(email, password, role));
  Future<void> setStaffRole(String userId, StaffRole role) => _run(() => repo.setStaffRole(userId, role));
  Future<void> removeStaff(String userId) => _run(() => repo.removeStaff(userId));
  Future<void> resetStaffPassword(String userId, String password) => repo.resetStaffPassword(userId, password);

  Future<void> updateCoach(String userId, {bool? active, String? clubId}) =>
      _run(() => repo.updateCoach(userId, active: active, clubId: clubId));
  Future<void> removeCoach(String userId) => _run(() => repo.removeCoach(userId));

  // ------------------------------------------------------------ news

  Future<void> savePost(Post p, {PickedImage? cover, bool removeCover = false}) async {
    String? uploaded;
    try {
      if (cover != null) uploaded = await repo.uploadPublicImage(cover.bytes, cover.mimeType);
      await repo.savePost(Post(
        id: p.id,
        title: p.title,
        summary: p.summary,
        body: p.body,
        category: p.category,
        eventDate: p.eventDate,
        coverPath: uploaded ?? (removeCover ? null : p.coverPath),
        pinned: p.pinned,
        published: p.published,
      ));
    } catch (_) {
      rethrow;
    }
    await refresh();
  }

  Future<void> deletePost(Post p) => _run(() => repo.deletePost(p));

  // ------------------------------------------------------------ belt exams

  Future<void> saveBeltExam(BeltExam e) => _run(() => repo.saveBeltExam(e));
  Future<void> deleteBeltExam(String id) => _run(() => repo.deleteBeltExam(id));
  Future<void> saveExamEntry(BeltExamEntry e) => _run(() => repo.saveBeltExamEntry(e));
  Future<void> deleteExamEntry(String id) => _run(() => repo.deleteBeltExamEntry(id));

  Future<void> setExamResult(BeltExamEntry e, ExamResult result) =>
      _run(() => repo.saveBeltExamEntry(e.copyWith(result: result)));

  /// Writes the new belt of every passed athlete of [examId] into their profile.
  /// Returns how many profiles changed.
  Future<int> applyPassedBelts(String examId) async {
    var changed = 0;
    for (final e in examEntries.where((e) => e.examId == examId && e.result == ExamResult.passed)) {
      final a = athleteById(e.athleteId);
      if (a == null || a.beltRank == e.targetBelt) continue;
      await repo.saveAthlete(Athlete(
        id: a.id,
        clubId: a.clubId,
        fullName: a.fullName,
        birthYear: a.birthYear,
        phone: a.phone,
        gender: a.gender,
        beltRank: e.targetBelt,
        beltCertificateNo: a.beltCertificateNo,
        beltCertificateDate: a.beltCertificateDate,
        portraitPath: a.portraitPath,
        certificatePath: a.certificatePath,
      ));
      changed++;
    }
    await refresh();
    return changed;
  }

  // ------------------------------------------------------------ achievements

  Future<void> saveAchievement(Achievement a) => _run(() => repo.saveAchievement(a));
  Future<void> deleteAchievement(String id) => _run(() => repo.deleteAchievement(id));

  // ------------------------------------------------------------ documents

  Future<void> sendDocument(ClubDocument meta, PickedFile file) => _run(() => repo.sendDocument(meta, file));

  // ------------------------------------------------------------ contact page

  /// Master/admin edit every club; a club session edits its own contact details.
  bool canEditContact(String clubId) => canManage || (isClub && session.club?.clubId == clubId);

  ClubContact? contactFor(String? clubId) {
    for (final c in directory) {
      if (c.id == clubId) return c;
    }
    return null;
  }

  Future<void> saveClubContact(ClubContact c) => _run(() => repo.updateClubContact(c));
  Future<void> saveFederationInfo(FederationInfo f) => _run(() => repo.saveFederationInfo(f));
  Future<void> deleteDocument(ClubDocument d) => _run(() => repo.deleteDocument(d));
  Future<String?> documentUrl(ClubDocument d) => repo.documentUrl(d.filePath);
}

/// Makes [AppState] available to the widget tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Access without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
