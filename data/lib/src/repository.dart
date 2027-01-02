import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:data/src/athlete_loans.dart';
import 'package:data/src/belts.dart';
import 'package:data/src/bracket.dart';
import 'package:data/src/certificate_print.dart';
import 'package:data/src/club_management.dart';
import 'package:data/src/club_people.dart';
import 'package:data/src/club_photos.dart';
import 'package:data/src/contact_models.dart';
import 'package:data/src/entry_seed.dart';
import 'package:data/src/errors.dart';
import 'package:data/src/exam_groups.dart';
import 'package:data/src/exam_judging.dart';
import 'package:data/src/exam_marks.dart';
import 'package:data/src/federation_models.dart';
import 'package:data/src/finance.dart';
import 'package:data/src/models.dart';
import 'package:data/src/payment.dart';
import 'package:data/src/schedule.dart';
import 'package:data/src/form_wording.dart';
import 'package:data/src/sponsors.dart';
import 'package:data/src/paged_rows.dart';
import 'package:data/src/referees.dart';
import 'package:data/src/tournament_report.dart';
import 'package:data/src/tournament_request.dart';
import 'package:data/src/web_payment.dart';
import 'package:data/src/set_changes.dart';
import 'package:data/src/weigh_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:data/src/weigh_station.dart';

/// Who the current browser session is.
/// - club: a coach (HLV) account or an access-code session, acting for one club;
/// - staff: a federation account with a [StaffRole].
/// [mat]: a "Thư ký sàn" account of one tournament's mat (20270108090000_mat_secretaries.sql).
enum SessionRole { none, club, staff, mat }

class SessionInfo {
  final SessionRole role;
  final ClubAccess? club;
  final String? email;
  final StaffRole? staffRole;

  /// The one tournament a thư ký giải account works on (null: every tournament).
  final String? staffTournamentId;

  /// A Trưởng CLB account with no verified club yet ([club] is null): it fills its profile,
  /// waits for the federation, then adds its clubs.
  final bool clubless;

  /// Name of a [clubless] account.
  final String? memberName;

  /// Phone a club account gave at sign-up; its own profile starts with it.
  final String? memberPhone;

  /// A [SessionRole.mat] account: its tournament and mat.
  final String? matTournamentId;
  final int? mat;

  const SessionInfo({
    required this.role,
    this.club,
    this.email,
    this.staffRole,
    this.staffTournamentId,
    this.clubless = false,
    this.memberName,
    this.memberPhone,
    this.matTournamentId,
    this.mat,
  });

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

  /// Every row of [table] the signed-in account may read, for a master's backup.
  Future<List<Map<String, dynamic>>> backupRows(String table);
  Future<ClubAccess> claimClub(String code);
  Future<void> releaseClub();

  /// Sign-in for club accounts and staff with an email or a username; the role comes from the server.
  Future<SessionInfo> signIn(String login, String password);

  /// Creates a club account; returns the club (unit) name, empty for a Trưởng CLB.
  /// The account signs in with [username]; [email] is only kept for contact.
  /// [headByName]: a Trưởng CLB found in the federation's list by [fullName] and [phone].
  /// Otherwise [clubCode] is a club's tournament code (or a personal Trưởng CLB code sent before).
  /// Without either, [tournamentId] and [unitName] create a tournament-only account for a unit
  /// outside the federation; tournament-only accounts are bound to [tournamentId] and removed
  /// 7 days after it ends.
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
  });

  /// What a sign-up [code] opens, before the account is made: a club's tournament code, or a
  /// personal Trưởng CLB code sent before with its name and phone. Throws for a wrong, used,
  /// expired or retired code.
  Future<SignupCode> signupCodeInfo(String code);

  /// Step 1 of a Trưởng CLB sign-up: whether the federation's list has a free record with this
  /// name and phone (the name comes back as the federation wrote it). Throws when it has none,
  /// or when the record was already used.
  Future<SignupCode> headSignupMatch(String fullName, String phone);
  Future<void> signOut();

  /// New password for the signed-in account.
  Future<void> changePassword(String password);

  /// Emails a reset link that opens [redirectTo]; the app then asks for a new password.
  Future<void> sendPasswordReset(String email, String redirectTo);

  /// Fires when the page was opened from a password reset link.
  Stream<void> get passwordRecovery;

  Future<OverviewStats> overviewStats();
  Future<TournamentStats> tournamentStats(String tournamentId);

  Future<List<Club>> clubs();
  Future<Club> createClub(String name);

  /// A unit that sent its list straight to the organisers of [tournamentId] (a guest unit of that
  /// tournament, SQL create_tournament_unit); returns its id.
  Future<String> createTournamentUnit(String tournamentId, String name);
  Future<void> renameClub(String id, String name);
  Future<void> setClubCode(String id, String code, DateTime expiresAt);
  Future<void> revokeClubCode(String id);
  Future<void> setTournamentCode(String id, String code, DateTime expiresAt);
  Future<void> revokeTournamentCode(String id);
  Future<void> deleteClub(String id);

  /// Athletes visible to the session, optionally limited to one club.
  Future<List<Athlete>> athletes({String? clubId});
  Future<Athlete> saveAthlete(Athlete athlete);
  Future<void> deleteAthlete(Athlete athlete);

  /// The bytes of a picture in the athletes' bucket, or null when it cannot be read.
  Future<Uint8List?> athleteImageBytes(String path);

  /// The pictures of the units outside the federation that came for [tournamentId] (masters). Those a
  /// result, a certificate, a profile or another tournament still shows are [GuestFile.kept].
  Future<List<GuestFile>> guestUnitFiles(String tournamentId);

  /// Deletes pictures found by [guestUnitFiles]; returns how many are gone.
  Future<int> deleteGuestUnitFiles(List<String> paths);

  /// Points a profile at another portrait and changes nothing else (masters' "Thu nhỏ ảnh chân dung").
  Future<void> setAthletePortrait(String athleteId, String path);

  /// Adds the full birth date to a profile that only had the year.
  Future<void> setAthleteBirthDate(String athleteId, DateTime date);

  /// Writes [bytes] at [path] in the athletes' bucket, replacing a file already there (the clubs' view
  /// copies of their e-certificates, `<club>/ecert/…`).
  Future<void> putAthleteFile(String path, Uint8List bytes, String mimeType);

  Future<List<Tournament>> tournaments();

  /// Saves the tournament, then moves registrations / results of renamed categories
  /// ([renames]: old name → new name).
  Future<void> saveTournament(Tournament tournament, {Map<String, String> renames = const {}});
  Future<void> deleteTournament(String id);

  /// Tournaments a master or thư ký giải granted the signed-in staff account, by tournament id.
  Future<Map<String, TournamentAccessLevel>> myTournamentGrants();

  /// Staff accounts that may be granted [tournamentId], with their level (its owners only).
  Future<List<TournamentAccess>> tournamentAccessList(String tournamentId);

  /// Grants [level] on [tournamentId] to [userId]; null removes the grant.
  Future<void> setTournamentAccess(String tournamentId, String userId, TournamentAccessLevel? level);

  /// Regulations file in the public `regulations/` folder; returns its storage path.
  Future<String> uploadRegulation(PickedFile file);
  Future<String?> regulationUrl(String path);

  /// Saves where the site prints on [tournamentId]'s certificate forms, and the picture of the
  /// blank form (null removes it).
  Future<void> saveCertificateSetup(String tournamentId, CertificatePrintLayout layout, String? formPath);

  /// Keeps [tournamentId]'s medal standings from visitors and clubs ([hidden]) or shows them again.
  Future<void> setMedalTallyHidden(String tournamentId, bool hidden);

  /// A tournament's "Lịch thi đấu", or null when none was saved (or it is not published and this
  /// account does not run the tournament).
  Future<TournamentSchedule?> tournamentSchedule(String tournamentId);

  /// Saves the settings and slots (with their figures and times); publishing is left as it is.
  Future<void> saveTournamentSchedule(TournamentSchedule schedule);

  /// Shows the saved schedule to everyone, or keeps it to the tournament's staff again.
  Future<void> setSchedulePublished(String tournamentId, bool published);

  /// Picture of a tournament's blank certificate form (private documents); returns its path.
  Future<String> uploadCertificateForm(String tournamentId, PickedFile file);

  /// The federation's own forms (belt certificate, Thủ khoa certificate of merit) as saved; a form
  /// never saved is not listed.
  Future<List<CertificateFormSetting>> certificateForms();
  Future<void> saveCertificateForm(CertificateFormKind kind, CertificatePrintLayout layout, String? formPath);

  /// Picture of one of the federation's blank forms (private documents); returns its path.
  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file);

  /// Next number of the federation's belt certificate series in [year] (null: not set yet).
  Future<int?> certificateSeriesNext(int year);
  Future<void> setCertificateSeries(int year, int next);

  /// The federation's book of decision numbers: every number given, the next of [year] (null: not
  /// set yet), the next number for a decision (kept when ([kind], [refId]) has one), and fixes.
  Future<List<DecisionNumber>> decisionNumbers();
  Future<int?> decisionSeriesNext(int year);
  Future<DecisionNumber> issueDecisionNumber(String kind, String? refId, String title, int year);
  Future<void> setDecisionSeries(int year, int next);

  /// Bytes of every file in storage (pictures, papers, guides); masters only, null for others or
  /// while the backend has no `storage_usage()`.
  Future<int?> storageUsedBytes();
  Future<DecisionNumber> renumberDecision(String id, int number);

  /// Clubs' requests to hold a tournament: a club writes its own while they wait; the office decides.
  Future<List<TournamentRequest>> tournamentRequests();
  Future<void> saveTournamentRequest(TournamentRequest r);
  Future<void> deleteTournamentRequest(String id);
  Future<TournamentRequest> decideTournamentRequest(String id, {required bool approve, String? reason, DateTime? date});
  Future<void> linkTournamentRequest(String id, String tournamentId);

  /// The decisions of a tournament the federation holds: organising it, and its organising committee.
  Future<TournamentDecisions> tournamentDecisions(String tournamentId);
  Future<void> saveTournamentDecisions(String tournamentId, TournamentDecisions d);

  /// Numbers the belt certificates among [codes] that have no number yet, in that order, from
  /// [year]'s series; returns the number of every code that has one.
  Future<Map<String, int>> numberBeltCertificates(List<String> codes, int year);

  /// The decision recognising an exam's results, as printed on its certificates.
  Future<void> saveExamRecognition(String examId, String? number, DateTime? date);

  /// The judging board of an exam and the number of the decision forming it ("Quyết định tổ chức").
  Future<void> saveExamBoard(String examId, List<ExamJudge> judges, String? decisionNo);

  Future<List<TournamentResult>> tournamentResults();
  Future<void> saveTournamentResult(TournamentResult result, {String? id});
  Future<void> deleteTournamentResult(String id);

  /// Writes medals into member profiles and issues certificates; returns how many.
  Future<int> publishTournamentResults(String tournamentId);

  /// Undoes [publishTournamentResults]: the medals it wrote leave the profiles, the tournament's
  /// certificates are revoked, and the results stay to be fixed and updated again.
  /// Returns how many certificates were revoked.
  Future<int> unpublishTournamentResults(String tournamentId);

  /// When each certificate of [tournamentId] was printed onto the forms, by print key
  /// (the result's id and the name printed). Empty for those who may not view it.
  Future<Map<String, DateTime>> certificatePrints(String tournamentId);

  /// Marks [keys] as printed; a key printed before keeps its first time.
  Future<void> markCertificatesPrinted(String tournamentId, Iterable<String> keys);

  /// "Bỏ đánh dấu đã in": [keys] read as not printed again.
  Future<void> unmarkCertificatesPrinted(String tournamentId, Iterable<String> keys);

  /// Every bracket without its entrants and bouts (which tournaments have draws).
  Future<List<BracketInfo>> bracketInfos();

  /// The brackets of one tournament, with entrants and bouts (public).
  Future<List<TournamentBracket>> tournamentBrackets(String tournamentId);

  /// Draws [category] (again): the server takes the entrants and the random seed. Returns the
  /// bracket's id.
  Future<String> drawBracket(String tournamentId, String category, BracketMode mode);

  /// A master's own first-round positions; null goes back to the draw.
  Future<void> arrangeBracket(String bracketId, List<int?>? slots);

  /// Takes over [category] as SET drew it: per first-round line, a registration of its entrant
  /// (any member's for a team), null for a bye. Returns the bracket's id.
  Future<String> importSetBracket(String tournamentId, String category, List<String?> registrationIds);

  /// Records bout [bout]; null clears it.
  Future<void> setBracketBout(String bracketId, String bout, BoutResult? result);
  Future<void> setBracketMode(String bracketId, BracketMode mode);

  /// Masters only.
  Future<void> deleteBracket(String bracketId);

  /// "Công bố sơ đồ" / "Ẩn sơ đồ": shows every bracket of [tournamentId] to its units, or hides them.
  Future<void> setBracketsPublished(String tournamentId, bool published);

  /// Writes the podium of a decided bracket (place → entrant index; empty clears what the
  /// bracket wrote) into its category's results. Places entered by hand stay unless [force]
  /// (managers only); returns those kept.
  Future<List<int>> syncBracketPodium(String bracketId, Map<int, int> places, {bool force = false});

  /// The "Thư ký sàn" accounts of [tournamentId] (its managers).
  Future<List<MatAccount>> matAccounts(String tournamentId);

  /// Makes the account of [mat]; returns its username.
  Future<String> createMatAccount(String tournamentId, int mat, String password);
  Future<void> resetMatAccountPassword(String userId, String password);
  Future<void> removeMatAccount(String userId);

  Future<List<Registration>> registrations({String? clubId});
  Future<void> saveRegistration(Registration registration);
  Future<void> deleteRegistration(Registration registration);

  /// Athlete loans the user may see (both clubs, the tournament's staff), newest first.
  Future<List<AthleteLoan>> athleteLoans({String? tournamentId});

  /// The borrowing club asks the home club to lend [athleteId] for one tournament; staff who
  /// manage the tournament may ask for any club ([toClubId]).
  Future<void> requestAthleteLoan({required String tournamentId, required String athleteId, String? toClubId, String? note});

  /// The home club (or the tournament's owners) agrees or refuses.
  Future<void> decideAthleteLoan(String loanId, {required bool approve});

  /// Either club or the tournament's owners withdraw a loan the borrower has not used yet.
  Future<void> cancelAthleteLoan(String loanId);

  /// Uploads an image under the club's folder and returns its storage path.
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType});
  Future<void> removeImages(List<String> paths);

  /// Short-lived URLs for private images, keyed by storage path.
  Future<Map<String, String>> imageUrls(Iterable<String> paths);

  // staff (master)
  Future<List<StaffMember>> staff();

  /// [login] is a username (signs in as `<username>@kUsernameDomain`) or an email.
  /// [tournamentId] binds a thư ký giải to one tournament.
  Future<void> createStaff(String login, String password, StaffRole role, {String? zalo, String? tournamentId});
  Future<void> setStaffRole(String userId, StaffRole role);

  /// Zalo number and (thư ký giải) bound tournament of a staff account; null clears.
  Future<void> updateStaff(String userId, {required String? zalo, required String? tournamentId});
  Future<void> removeStaff(String userId);

  /// New password for a staff or club account (master only; nothing is stored).
  Future<void> resetPassword(String userId, String password);

  // club accounts (master)
  Future<List<Coach>> coaches();
  Future<void> updateCoach(
    String userId, {
    bool? active,
    String? clubId,
    String? fullName,
    String? phone,
    MemberPosition? position,
  });
  Future<void> removeCoach(String userId);

  /// Tournament-only accounts bound to [tournamentId] (its owners and the chủ tịch). Their owners
  /// lock / unlock and remove them; [resetPassword] works for them too.
  Future<List<Coach>> tournamentAccounts(String tournamentId);
  Future<void> setTournamentAccountActive(String userId, bool active);
  Future<void> removeTournamentAccount(String userId);

  // unit names per tournament ("tên đơn vị tham gia")
  Future<List<TournamentUnit>> tournamentUnits();

  /// Empty [name] (or the club's own) goes back to the club's name; returns the name now in use.
  Future<String> setTournamentUnitName(String tournamentId, String clubId, String? name);

  /// Qualification file of a club official (documents bucket, `officials/<clubId>/`); returns its path.
  Future<String> uploadOfficialFile(String clubId, PickedFile file);

  // board (Ban chấp hành)
  Future<List<BoardMember>> boardMembers();
  Future<void> saveBoardMember(BoardMember member);
  Future<void> deleteBoardMember(String id);

  /// Qualification file of a board member (documents bucket, folder `board/`); returns its path.
  Future<String> uploadBoardFile(PickedFile file);
  Future<void> removeDocumentFiles(List<String> paths);

  /// The federation's referees, by name (staff who run tournaments).
  Future<List<Referee>> referees();
  Future<void> saveReferee(Referee r);
  Future<void> deleteReferee(String id);

  /// The referees of each tournament this account may view, by tournament id.
  Future<Map<String, List<TournamentReferee>>> tournamentReferees();
  Future<void> saveTournamentReferees(String tournamentId, List<TournamentReferee> people);

  /// The organisers' reports this account may read: drafts of the tournaments it views, and the
  /// reports sent to the federation for the office.
  Future<List<TournamentReport>> tournamentReports();

  /// Keeps the draft; [send] also gives the federation a copy of it.
  Future<void> saveTournamentReport(String tournamentId, ReportContent content, {bool send = false});

  /// A picture of a report (private documents); returns its path.
  Future<String> uploadReportPhoto(String tournamentId, PickedFile file);

  /// A private document's bytes; null when it cannot be read.
  Future<Uint8List?> documentBytes(String path);

  // legal documents (Hồ sơ pháp lý)
  Future<List<LegalDocument>> legalDocuments();
  Future<void> saveLegalDocument(LegalDocument doc);

  /// Deletes the row and its file.
  Future<void> deleteLegalDocument(LegalDocument doc);

  /// File under `legal/` (documents bucket); returns its path.
  Future<String> uploadLegalFile(PickedFile file);

  // guides (Tài liệu hướng dẫn sử dụng website: PDF documents and videos), masters only
  Future<List<GuideVideo>> guideVideos();

  /// Passages of the site's papers the office rewrote.
  Future<FormWording> formWording();

  /// Rewrites passages; null puts one back to its original.
  Future<void> saveFormWording(Map<FormPassage, String?> changes);

  /// Sponsors' banners in their order: every one for masters, those shown today for others.
  Future<List<Sponsor>> sponsors();
  Future<void> saveSponsor(Sponsor sponsor);
  Future<void> deleteSponsor(String id);
  Future<void> saveGuideVideo(GuideVideo video);

  /// Deletes the row and its file, if it has one.
  Future<void> deleteGuideVideo(GuideVideo video);

  /// Video file in the public bucket `guide-videos`; returns its path.
  Future<String> uploadGuideVideo(PickedFile file);
  Future<void> removeGuideVideoFiles(List<String> paths);

  /// Public address of an uploaded guide video.
  String guideVideoUrl(String path);

  /// Public member search on the overview page.
  Future<List<MemberSearchResult>> searchMembers(String query);

  /// Public search of everyone who competed in the federation's tournaments, with the results it
  /// published.
  Future<List<TournamentAthlete>> searchTournamentAthletes(String query);

  // news
  Future<List<Post>> posts();
  Future<void> savePost(Post post);
  Future<void> deletePost(Post post);
  /// Public image under [folder] (posts, board, cards).
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'});
  String publicImageUrl(String path);

  // belt exams
  Future<List<BeltExam>> beltExams();
  Future<void> saveBeltExam(BeltExam exam);
  Future<void> deleteBeltExam(String id);
  Future<List<BeltExamEntry>> beltExamEntries();
  Future<void> saveBeltExamEntry(BeltExamEntry entry);
  Future<void> deleteBeltExamEntry(String id);

  /// The judges' marks the organizing club typed in ("Bảng chấm thi").
  Future<ExamMarkSheet> examMarks(String examId);
  Future<void> saveExamMarks(List<ExamMarks> rows);

  /// The club sends its marks to the federation, which locks them.
  Future<void> submitExamMarks(String examId);

  /// The federation gives the marks back to the club for corrections.
  Future<void> reopenExamMarks(String examId);

  /// "Link cho giám khảo": the organizing club's links, one per judge.
  Future<List<ExamJudgeLink>> examJudgeLinks(String examId);

  /// New links for [names] (judge 1, 2 …), valid [days] days counting today; the links before stop.
  /// [parts] gives each judge's parts, in the same order (null: every part).
  Future<List<ExamJudgeLink>> openExamJudgeLinks(String examId, List<String> names, int days, {List<Set<ExamPart>>? parts});

  /// Changes the parts of one judge's link; the marks of parts taken away go.
  Future<ExamJudgeLink> setExamJudgeParts(String token, Set<ExamPart> parts);
  Future<void> closeExamJudgeLinks(String examId);

  /// Every judge's marks of the exam: entry id → judge → marks.
  Future<Map<String, Map<int, Map<ExamPart, ExamMark>>>> examJudgeMarks(String examId);

  /// "Chia nhóm thi" of an exam; empty until the organizing club divides it.
  Future<ExamGrouping> examGrouping(String examId);
  Future<void> saveExamGrouping(String examId, ExamGrouping groups);

  /// A judge's tablet, by the token of the link (no account); null once the link is closed or past its time.
  Future<ExamJudgeSheet?> examJudgeSheet(String token);
  Future<void> saveExamJudgeMarks(String token, String entryId, Map<ExamPart, ExamMark> marks, {bool? verdict});

  /// Each judge's verdict ("Đạt" = true), by entry id then judge.
  Future<Map<String, Map<int, bool>>> examJudgeVerdicts(String examId);
  Future<ExamStats> examStats(String examId);

  /// Writes the new belt of passed members, issues certificates and completes the exam.
  Future<int> publishExamResults(String examId);

  /// Undoes [publishExamResults]: profiles get back the belt held before the exam (unless changed
  /// since), the exam's certificates are revoked and the exam is open for grading again.
  /// Returns how many profiles got their belt back.
  Future<int> unpublishExamResults(String examId);

  // certificates (QR)
  Future<List<Certificate>> certificates();
  Future<Certificate?> verifyCertificate(String code);

  /// Athlete / official card behind a card QR code (null when unknown).
  Future<CardCheck?> verifyCard(String code);

  // fees ("đã đóng đủ lệ phí")
  Future<List<FeeConfirmation>> feeConfirmations();
  Future<void> confirmFee(FeeConfirmation confirmation);
  Future<void> cancelFee(FeeKind kind, String eventId, String clubId);

  /// Fee per candidate of a belt exam (kế toán and masters).
  Future<void> saveExamEntryFee(String examId, int fee);

  /// A master lets the club of [examId] use "Link cho giám khảo", or stops it (the links stop working).
  Future<void> setExamJudgeLinksAllowed(String examId, bool allowed);

  /// Bank accounts fees are transferred to: the office's (no tournament) and each tournament's.
  Future<List<PaymentAccount>> paymentAccounts();
  Future<void> savePaymentAccount(PaymentAccount account);

  /// Income and expenses the office typed in (kế toán and masters write, the chủ tịch reads).
  Future<List<FinanceEntry>> financeEntries();
  Future<void> saveFinanceEntry(FinanceEntry entry);
  Future<void> deleteFinanceEntry(String id);

  // notifications
  Future<List<AppNotification>> notifications();
  Future<void> markNotificationsRead(List<int> ids);

  /// Removes notifications from this user's bell only (others still see them).
  Future<void> hideNotifications(List<int> ids);

  /// Masters: a notice in the bell of the clubs in [clubIds], or of every federation club (null).
  /// Returns how many clubs it went to.
  Future<int> sendNotice(String title, String body, {List<String>? clubIds});

  /// Masters: the latest [limit] lines of the audit log, newest first.
  Future<List<AuditEntry>> auditLog({int limit = 500});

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

  /// Round logo of a club (public-media `club-logos/<club>/`, null removes it): masters for any
  /// club, a full club account for its own. Returns the previous path, whose file is no longer used.
  Future<String?> setClubLogo(String clubId, String? path);

  /// Photo behind a club's card on "Liên hệ" (public-media `club-backgrounds/<club>/`, null
  /// removes it); same rights as [setClubLogo]. Returns the previous path.
  Future<String?> setClubBackground(String clubId, String? path);

  /// Deletes public images no longer used; failures are ignored (a leftover file is harmless).
  Future<void> removePublicImages(List<String> paths);
  Future<FederationInfo> federationInfo();
  Future<void> saveFederationInfo(FederationInfo info);

  /// Home page background, logo or board background (public-media path), null = default image.
  Future<void> saveFederationImage(FederationImage which, String? path);

  /// Business Zalo number for notices, null clears.
  Future<void> saveZaloBusiness(String? number);

  /// Built-in picture behind the sign-in panel (key of the app's list, null = the first); masters only.
  Future<void> saveGateBackground(String? key);

  /// Allows members' portraits on the result screen of belt exams; masters only.
  Future<void> saveExamPhotos(bool allowed);

  /// A background colour of the site (`#RRGGBB`, null = default); masters only.
  Future<void> saveFederationColor(FederationColor which, String? hex);

  /// Home page slogan (null = the built-in one); masters only.
  Future<void> saveHomeSlogan(HomeSlogan? slogan);

  /// Home photos in order (public-media `hero/…`; the first also goes to `hero_path`) and whether they
  /// slide by themselves; masters only.
  Future<void> saveHeroPhotos(List<String> paths, {required bool autoplay});

  /// Portrait clip left of the home photos (a `guide-videos` path, null removes it); masters only.
  Future<void> saveHomeClip(String? path);

  // Trưởng CLB of several clubs (one club at a time)

  /// Clubs of the signed-in Trưởng CLB, the current one first.
  Future<List<HeadClub>> myHeadClubs();

  /// Asks the federation to add a club typed in by name (waits for a master or the accountant).
  /// [commune]: where the club trains, copied to its "Phường, xã, đặc khu" once approved.
  Future<void> requestHeadClub(String name, String? decisionPath, {String? commune});

  /// New decision photo for one of the account's clubs; returns the replaced file.
  Future<String?> setHeadClubDecision(String linkId, String decisionPath);

  /// Drops a club from the account (not the current one); returns its decision photo.
  Future<String?> removeHeadClub(String linkId);

  /// The account works on another of its approved clubs from now on.
  Future<void> switchHeadClub(String clubId);

  /// Every club of every Trưởng CLB account, for masters, the accountant and the president.
  Future<List<HeadClub>> headClubRequests();

  /// Approves a typed-in club, linked to [clubId] or created as [name], or rejects it with [note].
  Future<void> reviewHeadClub(String linkId, {required bool approve, String? clubId, String? name, String? note});

  /// Confirms a club's founding decision, or turns it down with [note] (masters, kế toán).
  Future<void> confirmHeadDecision(String linkId, {required bool confirm, String? note});

  // Club accounts' own profiles, the personal Trưởng CLB codes and the HLV / trợ giảng accounts
  // a Trưởng CLB creates (request of 2026-12-12)

  /// The signed-in club account's profile (null until it was sent).
  Future<AccountProfile?> myProfile();

  /// Uploads a file of the own profile (portrait, CCCD, papers, qualification files, decisions)
  /// into `documents/profiles/<user id>/`; returns its path.
  Future<String> uploadProfileFile(PickedFile file);

  /// The signed-in account's signature (a transparent PNG made by `signatureFromPicture`), kept
  /// in `documents/profiles/<user id>/signature-<time>.png`; null when it has none.
  Future<Uint8List?> mySignature();

  /// Keeps [png] as the own signature, replacing the previous one.
  Future<void> saveMySignature(Uint8List png);

  /// Deletes the own signature.
  Future<void> deleteMySignature();

  /// Saves the own profile. A Trưởng CLB's goes back to the federation when its name, birth year
  /// or papers change. Returns the files no longer used.
  Future<List<String>> saveMyProfile(AccountProfile profile);

  /// The own profile kept with "Lưu tạm" (null: none). Only the account reads it.
  Future<ProfileDraft?> myProfileDraft();

  /// Keeps [draft] as the own "Lưu tạm", files already uploaded; replaces the previous one.
  Future<ProfileDraft> saveMyProfileDraft(AccountProfile draft);

  /// Drops the own "Lưu tạm" (after sending the profile, or when the account discards it).
  Future<void> deleteMyProfileDraft();

  /// Every club account with its profile (masters, chủ tịch, kế toán, tổng thư ký).
  Future<List<ClubPerson>> clubPeople();

  /// Verifies a Trưởng CLB profile, or turns it down with [note] (masters, kế toán).
  Future<void> reviewProfile(String userId, {required bool approve, String? note});

  /// The federation's own copies of the Trưởng CLB papers (masters, chủ tịch, kế toán, tổng thư ký):
  /// the linked Trưởng CLB record of an account that has one, else the account's own copy.
  Future<List<HeadPaperCopy>> headPaperCopies();

  /// Uploads a paper of the copy kept for [userId] into `documents/head-records/heads/<user id>/`;
  /// returns its path (masters, kế toán, tổng thư ký).
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file);

  /// Saves the copy kept for a Trưởng CLB where [headPaperCopies] reads it; an empty copy without a
  /// record is removed. Returns the files no longer used.
  Future<List<String>> saveHeadPaperCopy(HeadPaperCopy copy);

  /// The federation's Trưởng CLB records (masters and kế toán keep them, the chủ tịch views them).
  Future<List<HeadInvite>> headInvites();

  /// Uploads a paper of a Trưởng CLB record into `documents/head-records/invites/`; returns its path
  /// (masters, kế toán).
  Future<String> uploadHeadInviteFile(PickedFile file);

  /// Adds a record (no [id]) or changes a free one: name, phone, papers and note.
  Future<HeadInviteSaved> saveHeadInvite({
    String? id,
    required String fullName,
    required String phone,
    Map<ProfileFile, String> files = const {},
    String? note,
  });
  Future<void> deleteHeadInvite(String id);

  /// HLV and trợ giảng accounts of the signed-in Trưởng CLB's clubs, with their profiles.
  Future<List<ClubPerson>> myClubStaff();

  /// A Trưởng CLB creates the HLV or trợ giảng account of one of its verified clubs.
  Future<void> createClubStaff({
    required String clubId,
    required MemberPosition position,
    required String username,
    required String password,
    required String fullName,
    required String phone,
  });

  /// A Trưởng CLB sets a new password for one of its HLV / trợ giảng accounts.
  Future<void> resetClubStaffPassword(String userId, String password);

  /// A Trưởng CLB deletes one of its HLV / trợ giảng accounts (the username becomes free).
  Future<void> removeClubStaff(String userId);

  // "Quản lý" of VIP clubs: attendance (masters, every full account of the club) and tuition
  // (masters, the Trưởng CLB)

  /// End of [clubId]'s VIP period (its Trưởng CLB's), null when not VIP.
  Future<DateTime?> clubVipUntil(String clubId);

  /// VIP periods of every Trưởng CLB account (masters).
  Future<List<ClubVip>> clubVips();

  /// Plan of [clubId]'s running VIP, null when not VIP.
  Future<VipPlan?> clubVipPlan(String clubId);

  /// Masters: adds [months] months to a Trưởng CLB's VIP (from now or from its end); 0 ends it.
  /// [plan] holds from now on, for the time left too.
  Future<DateTime?> setClubVip(String userId, int months, {VipPlan plan = VipPlan.basic});

  /// The account receiving VIP and website fees, entered by a master.
  Future<PaymentAccount?> webPaymentAccount();
  Future<void> saveWebPaymentAccount(PaymentAccount account);

  /// The price list of VIP plans and tournaments, changed by masters.
  Future<WebPrices> webPrices();
  Future<void> saveWebPrices(WebPrices prices);
  /// Payments of the own club, or all for masters, newest first.
  Future<List<WebPayment>> webPayments();
  /// The own club's bill: a VIP plan, or a tournament request's website fee.
  Future<void> sendWebPayment(WebPaymentKind kind, {required String clubId, required PickedFile bill, required int amount, VipPlan? plan, int? months, String? requestId});
  /// Masters: a direct sale, confirmed at once; a VIP starts with it.
  Future<void> recordWebPayment(WebPaymentKind kind, {required int amount, String? userId, VipPlan? plan, int? months, String? requestId, String? note});
  /// Masters: confirms a bill (a VIP starts) or refuses it, also one confirmed by mistake.
  Future<void> decideWebPayment(String id, {required bool confirm, String? reason});
  Future<Uint8List> webBillBytes(String path);

  /// "Kho ảnh" of a club: its photos and the space its VIP account uses.
  Future<ClubPhotoBox> clubPhotos(String clubId);

  /// Adds a photo with its small copy. Refused once VIP ended or the space is used up.
  Future<void> uploadClubPhoto(String clubId, {required PickedFile photo, required PickedFile thumb});

  /// Deletes photos and their small copies; returns how many photos are gone.
  Future<int> deleteClubPhotos(List<String> paths);

  /// Links to files of "Kho ảnh" (photos or small copies), by path.
  Future<Map<String, String>> clubPhotoUrls(List<String> paths);
  Future<Uint8List> clubPhotoBytes(String path);

  /// Attendance rows of a club, oldest first.
  Future<List<AttendanceEntry>> attendance(String clubId);

  /// Writes the mark of [athleteIds] on [day]; null removes it (absent without leave).
  Future<void> setAttendance(String clubId, List<String> athleteIds, DateTime day, AttendanceMark? mark);

  /// Days the club did not train (holidays, storms…).
  Future<List<DateTime>> offDays(String clubId);
  Future<void> setOffDay(String clubId, DateTime day, bool off);

  /// Training months of the club's students.
  Future<List<StudentTerm>> studentTerms(String clubId);

  /// Saves a student's months; an empty term removes the row.
  Future<void> saveStudentTerm(StudentTerm term);

  Future<List<TuitionRate>> tuitionRates(String clubId);
  Future<void> saveTuitionRate(TuitionRate rate);
  Future<void> deleteTuitionRate(String clubId, DateTime fromMonth);

  Future<List<TuitionPayment>> tuitionPayments(String clubId);
  Future<void> saveTuitionPayment(TuitionPayment payment);

  /// Adds new payments, all of them or none.
  Future<void> addTuitionPayments(List<TuitionPayment> payments);
  Future<void> deleteTuitionPayment(String id);

  /// The account a club receives tuition on (its tuition keepers only), null until given.
  Future<PaymentAccount?> clubPaymentAccount(String clubId);
  Future<void> saveClubPaymentAccount(String clubId, PaymentAccount account);

  /// What a club collects from its belt exam candidates (its tuition keepers only): its fee by exam id, and
  /// the candidates with another amount or a payment.
  Future<Map<String, int>> clubExamFees(String clubId);
  Future<void> saveClubExamFee(String clubId, String examId, int amount);
  Future<List<ClubExamPayment>> clubExamPayments(String clubId);
  Future<void> saveClubExamPayment(ClubExamPayment payment);
  Future<void> deleteClubExamPayment(String entryId);

  // ------------------------------------------------------------ weigh-in

  /// The weigh-in verdicts of a tournament's entries (its viewers read them).
  Future<List<WeighIn>> weighIns(String tournamentId);

  /// Marks one entry's verdict (replacing the earlier one).
  Future<void> setWeighIn(WeighIn weighIn);
  Future<void> clearWeighIn(String registrationId);

  /// Moves an entry to another category of its tournament (after the weigh-in, or a merge).
  Future<void> moveRegistration(String registrationId, String category);

  /// The organisers' rule for holding a category (athletes or teams, and different units).
  Future<void> setCategoryMinimums(String tournamentId, int entries, int units);

  /// The kilograms over the class limit that still pass the weigh-in (its managers set it); with
  /// [female], the women's own (null: the same as the men's).
  Future<void> setWeighTolerance(String tournamentId, double? kg, {bool female = false});

  // ------------------------------------------------------------ SET exports

  /// The athletes file last exported for SET (null: never), to list what changed since.
  Future<SetExportSnapshot?> setExport(String tournamentId);

  /// Keeps [lines] as the athletes file last exported for SET (the server stamps the time).
  Future<void> saveSetExport(String tournamentId, List<List<String>> lines);

  /// The units' confirmations of their weigh-in (signed at the scales).
  Future<List<WeighInConfirmation>> weighInConfirmations(String tournamentId);

  /// When each unit signed, without the signatures: cheap enough to ask again and again.
  Future<Map<String, DateTime>> weighInConfirmedAt(String tournamentId);

  /// "Link cho tổ cân": the tournament's link (null: none), a new one for [days] days (1–3, the old one
  /// stops working), or none any more.
  Future<WeighLink?> weighLink(String tournamentId);
  Future<WeighLink> openWeighLink(String tournamentId, int days);
  Future<void> closeWeighLink(String tournamentId);

  /// What a link opens, without an account; null when it is closed or past its time.
  Future<WeighStation?> weighStation(String token);

  /// Saves the weight of [r] with its verdict; both null clears them.
  Future<void> saveStationWeight(String token, Registration r, double? kg, WeighResult? result);

  /// [card] is the code of the signer's scanned card: the server checks it again and takes the name from it.
  Future<void> confirmStationUnit(String token, String clubId, String signerName, Uint8List signature, {String? card});
  Future<void> saveWeighInConfirmation(WeighInConfirmation c);
  Future<void> deleteWeighInConfirmation(String tournamentId, String clubId);

  // ------------------------------------------------------------ SET seeds

  /// The seeds of a tournament's entries for SET (its viewers read them, masters set them).
  Future<List<EntrySeed>> entrySeeds(String tournamentId);

  /// Gives entries their seed (replacing earlier ones), and takes the seed off [clear].
  Future<void> setEntrySeeds(List<EntrySeed> seeds, {List<String> clear = const []});
}

/// Images of the federation chosen by masters.
enum FederationImage {
  hero('hero_path'),
  logo('logo_path'),
  boardBackground('board_bg_path');

  final String column;

  const FederationImage(this.column);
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

  @override
  Future<List<Map<String, dynamic>>> backupRows(String table) => _guard(() async {
        // the exam result column is not readable from the table: it comes from its function
        if (table == 'belt_exam_entries') {
          final rows = await _pagedRows(table, (q) => q.select(
              'id, exam_id, club_id, athlete_id, full_name, birth_year, gender, current_belt, target_belt, created_at'));
          final results = {
            for (final r in await _examResultRows()) r['id'] as String: r['result'],
          };
          return [for (final r in rows) {...r, 'result': results[r['id']]}];
        }
        return _pagedRows(table, (q) => q.select());
      });

  /// The belt exam results this account may see; a function's answer is cut at 1000 rows like a table's.
  Future<List<Map<String, dynamic>>> _examResultRows() => readAllRows((from, to) async =>
      (await _db.rpc('belt_exam_entry_results').order('id').range(from, to) as List).cast<Map<String, dynamic>>());

  /// Every row of [table], 1000 at a time; by id where the table has one, so no page repeats.
  Future<List<Map<String, dynamic>>> _pagedRows(
      String table, PostgrestFilterBuilder<List<Map<String, dynamic>>> Function(SupabaseQueryBuilder q) select) async {
    const page = 1000;
    var ordered = true;
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final List<Map<String, dynamic>> part;
      try {
        part = ordered
            ? await select(_db.from(table)).order('id').range(rows.length, rows.length + page - 1)
            : await select(_db.from(table)).range(rows.length, rows.length + page - 1);
      } on PostgrestException catch (e) {
        // no id column: read it unordered (these tables are small)
        if (!ordered || e.code != '42703') rethrow;
        ordered = false;
        continue;
      }
      rows.addAll(part);
      if (part.length < page) return rows;
    }
  }

  Future<SessionInfo> _currentSession() async {
    final user = _db.auth.currentUser;
    if (user == null) return SessionInfo.none;
    if (!user.isAnonymous) {
      final role = StaffRole.parse(await _db.rpc('staff_role'));
      if (role != null) {
        // Own row (RLS: admins_self_read): the tournament a thư ký giải is bound to.
        final me = await _db.from('admins').select('tournament_id').eq('user_id', user.id).maybeSingle();
        return SessionInfo(
          role: SessionRole.staff,
          email: user.email,
          staffRole: role,
          staffTournamentId: me?['tournament_id'] as String?,
        );
      }
      final member = await _db.rpc('my_member');
      if (member is Map) {
        final c = member.cast<String, dynamic>();
        if (c['active'] != true) return SessionInfo.none;
        // A Trưởng CLB whose first club is not verified yet
        final phone = c['phone'] as String?;
        if (c['club_id'] == null) {
          return SessionInfo(
            role: SessionRole.club,
            email: user.email,
            clubless: true,
            memberName: c['full_name'] as String?,
            memberPhone: phone,
          );
        }
        final full = (c['scope'] ?? 'full') == 'full';
        return SessionInfo(
          role: SessionRole.club,
          email: user.email,
          memberPhone: phone,
          club: ClubAccess(
            clubId: c['club_id'] as String,
            clubName: c['club_name'] as String,
            coachName: c['full_name'] as String?,
            position: full ? MemberPosition.parse(c['position']) : null,
            fullAccess: full,
          ),
        );
      }
    }
    if (!user.isAnonymous) {
      // a "Thư ký sàn" account, while its tournament lasts
      final mat = await _db.rpc('my_mat_account') as List;
      if (mat.isNotEmpty) {
        final m = (mat.first as Map).cast<String, dynamic>();
        return SessionInfo(
          role: SessionRole.mat,
          email: user.email,
          matTournamentId: m['tournament_id'] as String,
          mat: (m['mat'] as num).toInt(),
        );
      }
    }
    final club = await _myClub();
    return club == null ? SessionInfo.none : SessionInfo(role: SessionRole.club, club: club);
  }

  Future<ClubAccess?> _myClub() async {
    final rows = await _db.rpc('my_club') as List;
    if (rows.isEmpty) return null;
    final scope = await _db.rpc('my_scope');
    return ClubAccess.fromJson(rows.first as Map<String, dynamic>, fullAccess: scope != 'tournament');
  }

  @override
  Future<ClubAccess> claimClub(String code) => _guard(() async {
        if (_db.auth.currentUser == null) await _db.auth.signInAnonymously();
        final rows = await _db.rpc('claim_club', params: {'p_code': code.trim()}) as List;
        if (rows.isEmpty) throw const AppException('Mã không hợp lệ hoặc đã hết hạn.');
        final scope = await _db.rpc('my_scope');
        return ClubAccess.fromJson(rows.first as Map<String, dynamic>, fullAccess: scope != 'tournament');
      });

  @override
  Future<void> releaseClub() => _guard(() async {
        if (_db.auth.currentUser == null) return;
        await _db.rpc('release_club');
        if (_db.auth.currentUser?.isAnonymous ?? false) await _db.auth.signOut();
      });

  @override
  Future<SessionInfo> signIn(String login, String password) => _guard(() async {
        if (_db.auth.currentUser != null) await _db.auth.signOut();
        await _db.auth.signInWithPassword(email: loginToEmail(login), password: password);
        final session = await _currentSession();
        if (session.role == SessionRole.none) {
          await _db.auth.signOut();
          throw const AppException('Tài khoản chưa được gắn với câu lạc bộ hoặc đã bị khóa. Vui lòng liên hệ liên đoàn.');
        }
        return session;
      });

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
  }) =>
      _guard(() async {
        final res = await _db.functions.invoke('register-coach', body: {
          'username': username.trim().toLowerCase(),
          'email': email?.trim(),
          'password': password,
          'full_name': fullName.trim(),
          'phone': phone?.trim(),
          if (headByName) 'head': true,
          'club_code': headByName ? '' : clubCode?.trim() ?? '',
          'position': ?position?.value,
          'tournament_id': ?tournamentId,
          'unit_name': ?unitName?.trim(),
        });
        // empty for a Trưởng CLB code: the account has no club yet
        return (res.data as Map)['club_name'] as String? ?? '';
      });

  @override
  Future<SignupCode> signupCodeInfo(String code) => _guard(() async {
        final row = await _db.rpc('signup_code_info', params: {'p_code': code.trim()});
        return SignupCode.fromJson((row as Map).cast<String, dynamic>());
      });

  @override
  Future<SignupCode> headSignupMatch(String fullName, String phone) => _guard(() async {
        final row = await _db.rpc('head_signup_match', params: {'p_name': fullName.trim(), 'p_phone': phone.trim()});
        return SignupCode.fromJson((row as Map).cast<String, dynamic>());
      });

  @override
  Future<void> signOut() => _guard(() async {
        _urlCache.clear();
        await _db.auth.signOut();
      });

  @override
  Future<void> changePassword(String password) =>
      _guard(() => _db.auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> sendPasswordReset(String email, String redirectTo) =>
      _guard(() => _db.auth.resetPasswordForEmail(email.trim().toLowerCase(), redirectTo: redirectTo));

  @override
  Stream<void> get passwordRecovery =>
      _db.auth.onAuthStateChange.where((s) => s.event == AuthChangeEvent.passwordRecovery).map((_) {});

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
        final clubs = rows.cast<Map<String, dynamic>>().map(Club.fromJson).toList();
        if (await _db.rpc('staff_role') != 'master') return clubs;
        // Tournament-only codes are master data; read them from the table (RLS: masters see all).
        final codes = await _db.from('clubs').select('id, tournament_code, tournament_code_expires_at');
        final byId = {for (final c in codes) c['id'] as String: c};
        return [
          for (final c in clubs)
            c.withTournamentCode(
              byId[c.id]?['tournament_code'] as String?,
              DateTime.tryParse(byId[c.id]?['tournament_code_expires_at'] as String? ?? ''),
            ),
        ];
      });

  @override
  Future<Club> createClub(String name) => _guard(() async {
        final row = await _db.from('clubs').insert({'name': name.trim()}).select().single();
        return Club.fromJson(row);
      });

  @override
  Future<String> createTournamentUnit(String tournamentId, String name) => _guard(() async =>
      await _db.rpc('create_tournament_unit', params: {'p_tournament': tournamentId, 'p_name': name}) as String);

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
  Future<void> setTournamentCode(String id, String code, DateTime expiresAt) => _guard(() => _db.from('clubs').update({
        'tournament_code': code.trim(),
        'tournament_code_expires_at': expiresAt.toUtc().toIso8601String(),
      }).eq('id', id));

  @override
  Future<void> revokeTournamentCode(String id) => _guard(
      () => _db.from('clubs').update({'tournament_code': null, 'tournament_code_expires_at': null}).eq('id', id));

  @override
  Future<void> deleteClub(String id) => _guard(() async {
        // its photos go with it; read first, deleted only once the club is really gone
        final photos = await clubPhotos(id).then((b) => b.photos, onError: (_) => const <ClubPhoto>[]);
        await _db.from('clubs').delete().eq('id', id);
        if (photos.isNotEmpty) await deleteClubPhotos([for (final p in photos) p.path]).catchError((_) => 0);
      });

  // ------------------------------------------------------------ athletes

  @override
  Future<List<Athlete>> athletes({String? clubId}) => _guard(() async {
        var q = _db.from('athletes').select();
        if (clubId != null) q = q.eq('club_id', clubId);
        final rows = await readAllRows((from, to) => q.order('full_name').order('id').range(from, to));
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
        await removeImages([?a.portraitPath, ...a.certificatePaths]);
      });

  @override
  Future<List<GuestFile>> guestUnitFiles(String tournamentId) => _guard(() async {
        final units = await _db.from('clubs').select('id').eq('guest', true).eq('guest_tournament_id', tournamentId);
        final out = <GuestFile>[];
        for (final unit in units) {
          final id = unit['id'] as String;
          Future<Iterable<String>> shown(String table, {bool otherTournaments = false}) async {
            final rows = await readAllRows((from, to) {
              final q = _db.from(table).select('id, portrait_path').like('portrait_path', '$id/%');
              return (otherTournaments ? q.neq('tournament_id', tournamentId) : q).order('id').range(from, to);
            });
            return rows.map((r) => r['portrait_path'] as String);
          }

          final kept = {
            ...await shown('tournament_results'),
            ...await shown('certificates'),
            ...await shown('athletes'),
            ...await shown('registrations', otherTournaments: true),
          };
          const page = 1000;
          for (var offset = 0;; offset += page) {
            final files = await _db.storage.from(bucket).list(path: id, searchOptions: SearchOptions(limit: page, offset: offset));
            for (final f in files) {
              if (f.id == null) continue; // a folder
              final path = '$id/${f.name}';
              out.add(GuestFile(path, (f.metadata?['size'] as num?)?.toInt() ?? 0, kept: kept.contains(path)));
            }
            if (files.length < page) break;
          }
        }
        return out;
      });

  @override
  Future<int> deleteGuestUnitFiles(List<String> paths) => _guard(() async {
        var gone = 0;
        for (var i = 0; i < paths.length; i += 100) {
          final part = paths.sublist(i, i + 100 > paths.length ? paths.length : i + 100);
          gone += (await _db.storage.from(bucket).remove(part)).length;
          part.forEach(_urlCache.remove);
        }
        return gone;
      });

  @override
  Future<Uint8List?> athleteImageBytes(String path) async {
    try {
      return await _db.storage.from(isProfileDocumentPath(path) ? documentsBucket : bucket).download(path);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setAthletePortrait(String athleteId, String path) =>
      _guard(() => _db.from('athletes').update({'portrait_path': path}).eq('id', athleteId));

  @override
  Future<void> setAthleteBirthDate(String athleteId, DateTime date) =>
      _guard(() => _db.from('athletes').update({'birth_date': toSqlDate(date)}).eq('id', athleteId));

  @override
  Future<void> putAthleteFile(String path, Uint8List bytes, String mimeType) => _guard(() async {
        await _db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mimeType, upsert: true));
        _urlCache.remove(path);
      });

  // ------------------------------------------------------------ tournaments

  @override
  Future<List<Tournament>> tournaments() => _guard(() async {
        final rows = await _db.from('tournaments').select().order('start_date');
        return rows.map(Tournament.fromJson).toList();
      });

  @override
  Future<void> saveTournament(Tournament t, {Map<String, String> renames = const {}}) => _guard(() async {
        if (t.id == null) {
          await _db.from('tournaments').insert(t.toJson());
          return;
        }
        await _db.from('tournaments').update(t.toJson()).eq('id', t.id!);
        for (final e in renames.entries) {
          if (e.key == e.value) continue;
          await _db.rpc('rename_tournament_category', params: {'p_tournament': t.id, 'p_old': e.key, 'p_new': e.value});
        }
      });

  @override
  Future<void> deleteTournament(String id) => _guard(() => _db.from('tournaments').delete().eq('id', id));

  @override
  Future<Map<String, TournamentAccessLevel>> myTournamentGrants() => _guard(() async {
        final uid = _db.auth.currentUser?.id;
        if (uid == null) return const <String, TournamentAccessLevel>{};
        final rows = await _db.from('tournament_staff_access').select('tournament_id, level').eq('user_id', uid);
        return {for (final r in rows) r['tournament_id'] as String: ?TournamentAccessLevel.parse(r['level'])};
      });

  @override
  Future<List<TournamentAccess>> tournamentAccessList(String tournamentId) => _guard(() async {
        final rows = await _db.rpc('tournament_access_list', params: {'p_tournament': tournamentId}) as List;
        return rows.cast<Map<String, dynamic>>().map(TournamentAccess.fromJson).toList();
      });

  @override
  Future<void> setTournamentAccess(String tournamentId, String userId, TournamentAccessLevel? level) => _guard(() =>
      _db.rpc('set_tournament_access', params: {'p_tournament': tournamentId, 'p_user': userId, 'p_level': level?.value}));

  @override
  Future<String> uploadRegulation(PickedFile file) => _guard(() async {
        final dot = file.name.lastIndexOf('.');
        final ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : 'pdf';
        final path = 'regulations/${_randomId()}.$ext';
        await _db.storage
            .from(documentsBucket)
            .uploadBinary(path, file.bytes, fileOptions: FileOptions(contentType: file.mimeType));
        return path;
      });

  @override
  Future<String?> regulationUrl(String path) => documentUrl(path);

  @override
  Future<void> saveCertificateSetup(String tournamentId, CertificatePrintLayout layout, String? formPath) => _guard(() async {
        final rows = await _db
            .from('tournaments')
            .update({'certificate_layout': layout.toJson(), 'certificate_form_path': formPath})
            .eq('id', tournamentId)
            .select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<void> setMedalTallyHidden(String tournamentId, bool hidden) => _guard(() async {
        final rows = await _db.from('tournaments').update({'medal_tally_hidden': hidden}).eq('id', tournamentId).select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<TournamentSchedule?> tournamentSchedule(String tournamentId) => _guard(() async {
        final row = await _db.from('tournament_schedules').select().eq('tournament_id', tournamentId).maybeSingle();
        return row == null ? null : TournamentSchedule.fromJson(row);
      });

  @override
  Future<void> saveTournamentSchedule(TournamentSchedule schedule) => _guard(() => _db.from('tournament_schedules').upsert({
        'tournament_id': schedule.tournamentId,
        'settings': schedule.settings.toJson(),
        'slots': [for (final x in schedule.slots) x.toJson()],
      }));

  @override
  Future<void> setSchedulePublished(String tournamentId, bool published) => _guard(() async {
        final rows = await _db
            .from('tournament_schedules')
            .update({'published_at': published ? DateTime.now().toUtc().toIso8601String() : null})
            .eq('tournament_id', tournamentId)
            .select('tournament_id');
        if (rows.isEmpty) throw const AppException('Hãy lưu lịch thi đấu trước khi công bố.');
      });

  @override
  Future<String> uploadCertificateForm(String tournamentId, PickedFile file) =>
      _uploadDocumentFile('certificate-forms/$tournamentId', file);

  @override
  Future<List<CertificateFormSetting>> certificateForms() => _guard(() async {
        final rows = await _db.from('certificate_forms').select();
        return rows.map(CertificateFormSetting.fromJson).toList();
      });

  @override
  Future<void> saveCertificateForm(CertificateFormKind kind, CertificatePrintLayout layout, String? formPath) => _guard(() async {
        final rows = await _db
            .from('certificate_forms')
            .upsert({'kind': kind.value, 'layout': layout.toJson(), 'form_path': formPath})
            .select('kind');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file) =>
      _uploadDocumentFile(kind.folder, file);

  @override
  Future<int?> certificateSeriesNext(int year) => _guard(() async {
        final row = await _db.from('certificate_series').select('next_no').eq('year', year).maybeSingle();
        return (row?['next_no'] as num?)?.toInt();
      });

  @override
  Future<void> setCertificateSeries(int year, int next) =>
      _guard(() => _db.rpc('set_certificate_series', params: {'p_year': year, 'p_next': next}));

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<DecisionNumber>> decisionNumbers() => _guard(() async =>
      (await _db.from('decision_numbers').select().order('year', ascending: false).order('number', ascending: false))
          .map(DecisionNumber.fromJson)
          .toList());

  @override
  Future<int?> decisionSeriesNext(int year) => _guard(() async {
        final row = await _db.from('decision_series').select('next_no').eq('year', year).maybeSingle();
        return (row?['next_no'] as num?)?.toInt();
      });

  @override
  Future<DecisionNumber> issueDecisionNumber(String kind, String? refId, String title, int year) => _guard(() async =>
      DecisionNumber.fromJson(Map<String, dynamic>.from(await _db.rpc('issue_decision_number',
          params: {'p_kind': kind, 'p_ref': refId, 'p_title': title, 'p_year': year}) as Map)));

  @override
  Future<void> setDecisionSeries(int year, int next) =>
      _guard(() => _db.rpc('set_decision_series', params: {'p_year': year, 'p_next': next}));

  @override
  Future<DecisionNumber> renumberDecision(String id, int number) => _guard(() async => DecisionNumber.fromJson(
      Map<String, dynamic>.from(await _db.rpc('renumber_decision', params: {'p_id': id, 'p_number': number}) as Map)));

  @override
  Future<List<TournamentRequest>> tournamentRequests() => _guard(() async =>
      (await _db.from('tournament_requests').select().order('created_at', ascending: false)).map(TournamentRequest.fromJson).toList());

  @override
  Future<void> saveTournamentRequest(TournamentRequest r) => _guard(() => r.id == null
      ? _db.from('tournament_requests').insert(r.toJson())
      : _db.from('tournament_requests').update(r.toJson()).eq('id', r.id!));

  @override
  Future<void> deleteTournamentRequest(String id) => _guard(() => _db.from('tournament_requests').delete().eq('id', id));

  @override
  Future<TournamentRequest> decideTournamentRequest(String id, {required bool approve, String? reason, DateTime? date}) =>
      _guard(() async => TournamentRequest.fromJson(Map<String, dynamic>.from(await _db.rpc('decide_tournament_request', params: {
            'p_id': id,
            'p_approve': approve,
            'p_reason': reason,
            'p_date': date == null ? null : _day(date),
          }) as Map)));

  @override
  Future<void> linkTournamentRequest(String id, String tournamentId) =>
      _guard(() => _db.rpc('link_tournament_request', params: {'p_id': id, 'p_tournament': tournamentId}));

  @override
  Future<TournamentDecisions> tournamentDecisions(String tournamentId) => _guard(() async => TournamentDecisions.fromJson(
      await _db.from('tournaments').select('decision_no, organizing_committee, committee_decision_no').eq('id', tournamentId).single()));

  @override
  Future<void> saveTournamentDecisions(String tournamentId, TournamentDecisions d) =>
      _guard(() => _db.from('tournaments').update(d.toJson()).eq('id', tournamentId));

  @override
  Future<Map<String, int>> numberBeltCertificates(List<String> codes, int year) => _guard(() async {
        final rows = await _db.rpc('number_belt_certificates', params: {'p_codes': codes, 'p_year': year}) as List;
        return {for (final r in rows.cast<Map<String, dynamic>>()) r['code'] as String: (r['serial_no'] as num).toInt()};
      });

  @override
  Future<void> saveExamRecognition(String examId, String? number, DateTime? date) => _guard(() async {
        final no = number?.trim();
        final rows = await _db
            .from('belt_exams')
            .update({'recognition_no': no == null || no.isEmpty ? null : no, 'recognition_date': date == null ? null : toSqlDate(date)})
            .eq('id', examId)
            .select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<void> saveExamBoard(String examId, List<ExamJudge> judges, String? decisionNo) => _guard(() async {
        final no = decisionNo?.trim();
        final rows = await _db
            .from('belt_exams')
            .update({'judges': [for (final j in judges) j.toJson()], 'decision_no': no == null || no.isEmpty ? null : no})
            .eq('id', examId)
            .select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<List<TournamentResult>> tournamentResults() => _guard(() async {
        final rows = await readAllRows(
            (from, to) => _db.from('tournament_results').select().order('category').order('place').order('id').range(from, to));
        return rows.map(TournamentResult.fromJson).toList();
      });

  @override
  Future<void> saveTournamentResult(TournamentResult r, {String? id}) => _guard(() async {
        if (id == null) {
          await _db.from('tournament_results').insert(r.toJson());
        } else {
          await _db.from('tournament_results').update(r.toJson()).eq('id', id);
        }
      });

  @override
  Future<void> deleteTournamentResult(String id) => _guard(() => _db.from('tournament_results').delete().eq('id', id));

  @override
  Future<int?> storageUsedBytes() async {
    try {
      final n = await _db.rpc('storage_usage');
      return (n as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<int> publishTournamentResults(String tournamentId) => _guard(() async {
        final n = await _db.rpc('publish_tournament_results', params: {'p_tournament': tournamentId});
        return (n as num).toInt();
      });

  @override
  Future<int> unpublishTournamentResults(String tournamentId) => _guard(() async {
        final n = await _db.rpc('unpublish_tournament_results', params: {'p_tournament': tournamentId});
        return (n as num).toInt();
      });

  @override
  Future<Map<String, DateTime>> certificatePrints(String tournamentId) => _guard(() async {
        final rows = await readAllRows((from, to) =>
            _db.from('certificate_prints').select('print_key, printed_at').eq('tournament_id', tournamentId).order('print_key').range(from, to));
        return {
          for (final r in rows) r['print_key'] as String: DateTime.parse(r['printed_at'] as String).toLocal(),
        };
      });

  @override
  Future<void> markCertificatesPrinted(String tournamentId, Iterable<String> keys) => _guard(() async {
        if (keys.isEmpty) return;
        await _db.from('certificate_prints').upsert(
          [for (final k in keys) {'tournament_id': tournamentId, 'print_key': k}],
          onConflict: 'tournament_id,print_key',
          ignoreDuplicates: true,
        );
      });

  @override
  Future<void> unmarkCertificatesPrinted(String tournamentId, Iterable<String> keys) => _guard(() async {
        if (keys.isEmpty) return;
        await _db.from('certificate_prints').delete().eq('tournament_id', tournamentId).inFilter('print_key', keys.toList());
      });

  // ------------------------------------------------------------ brackets

  /// The public columns of tournament_brackets (the *_by columns are not granted).
  static const _bracketColumns =
      'id,tournament_id,category,mode,entrants,seed,slots,results,draw_no,drawn_at,arranged_at,updated_at,published_at,drawn_in';

  @override
  Future<List<BracketInfo>> bracketInfos() => _guard(() async {
        final rows = await _db.from('tournament_brackets').select('id,tournament_id,category,published_at');
        return rows.map(BracketInfo.fromJson).toList();
      });

  @override
  Future<List<TournamentBracket>> tournamentBrackets(String tournamentId) => _guard(() async {
        final rows = await _db.from('tournament_brackets').select(_bracketColumns).eq('tournament_id', tournamentId);
        return rows.map(TournamentBracket.fromJson).toList();
      });

  @override
  Future<String> drawBracket(String tournamentId, String category, BracketMode mode) => _guard(() async =>
      await _db.rpc('draw_bracket', params: {'p_tournament': tournamentId, 'p_category': category, 'p_mode': mode.value}) as String);

  @override
  Future<void> arrangeBracket(String bracketId, List<int?>? slots) =>
      _guard(() => _db.rpc('arrange_bracket', params: {'p_bracket': bracketId, 'p_slots': slots}));

  @override
  Future<String> importSetBracket(String tournamentId, String category, List<String?> registrationIds) => _guard(() async =>
      await _db.rpc('import_set_bracket', params: {'p_tournament': tournamentId, 'p_category': category, 'p_regs': registrationIds})
          as String);

  @override
  Future<void> setBracketBout(String bracketId, String bout, BoutResult? result) => _guard(() => _db.rpc('set_bracket_bout', params: {
        'p_bracket': bracketId,
        'p_bout': bout,
        'p_winner': result?.winner,
        'p_loser': result?.loser,
        'p_score': result?.score,
      }));

  @override
  Future<void> setBracketMode(String bracketId, BracketMode mode) =>
      _guard(() => _db.rpc('set_bracket_mode', params: {'p_bracket': bracketId, 'p_mode': mode.value}));

  @override
  Future<List<int>> syncBracketPodium(String bracketId, Map<int, int> places, {bool force = false}) => _guard(() async {
        final kept = await _db.rpc('sync_bracket_podium', params: {
          'p_bracket': bracketId,
          'p_places': {for (final e in places.entries) '${e.key}': e.value},
          'p_force': force,
        });
        return [for (final p in (kept as List?) ?? const []) (p as num).toInt()];
      });

  @override
  Future<List<MatAccount>> matAccounts(String tournamentId) => _guard(() async {
        final rows = await _db.from('tournament_mat_accounts').select('user_id, tournament_id, mat, login').eq('tournament_id', tournamentId);
        return [for (final r in rows) MatAccount.fromJson(r)]..sort((a, b) => a.mat.compareTo(b.mat));
      });

  Future<Map<String, dynamic>> _matAccounts(Map<String, dynamic> body) => _guard(() async {
        final r = await _db.functions.invoke('mat-accounts', body: body);
        return ((r.data as Map?) ?? const {}).cast<String, dynamic>();
      });

  @override
  Future<String> createMatAccount(String tournamentId, int mat, String password) async =>
      (await _matAccounts({'action': 'create', 'tournament_id': tournamentId, 'mat': mat, 'password': password}))['login'] as String;

  @override
  Future<void> resetMatAccountPassword(String userId, String password) =>
      _matAccounts({'action': 'reset_password', 'user_id': userId, 'password': password});

  @override
  Future<void> removeMatAccount(String userId) => _matAccounts({'action': 'remove', 'user_id': userId});

  @override
  Future<void> deleteBracket(String bracketId) => _guard(() => _db.rpc('delete_bracket', params: {'p_bracket': bracketId}));

  @override
  Future<void> setBracketsPublished(String tournamentId, bool published) =>
      _guard(() => _db.rpc('set_brackets_published', params: {'p_tournament': tournamentId, 'p_published': published}));

  // ------------------------------------------------------------ registrations

  @override
  Future<List<Registration>> registrations({String? clubId}) => _guard(() async {
        var q = _db.from('registrations').select();
        if (clubId != null) q = q.eq('club_id', clubId);
        final rows = await readAllRows((from, to) => q.order('created_at', ascending: false).order('id').range(from, to));
        return rows.map(Registration.fromJson).toList();
      });

  @override
  Future<void> saveRegistration(Registration r) => _guard(() => r.id == null
      ? _db.from('registrations').insert(r.toJson())
      : _db.from('registrations').update(r.toJson()).eq('id', r.id!));

  @override
  Future<void> deleteRegistration(Registration r) => _guard(() => _db.from('registrations').delete().eq('id', r.id!));

  @override
  Future<List<AthleteLoan>> athleteLoans({String? tournamentId}) => _guard(() async {
        final rows = await _db.rpc('athlete_loans_list', params: {'p_tournament': tournamentId}) as List;
        return rows.cast<Map<String, dynamic>>().map(AthleteLoan.fromJson).toList();
      });

  @override
  Future<void> requestAthleteLoan({required String tournamentId, required String athleteId, String? toClubId, String? note}) =>
      _guard(() => _db.rpc('request_athlete_loan', params: {
            'p_tournament': tournamentId,
            'p_athlete': athleteId,
            'p_to_club': toClubId,
            'p_note': note,
          }));

  @override
  Future<void> decideAthleteLoan(String loanId, {required bool approve}) =>
      _guard(() => _db.rpc('decide_athlete_loan', params: {'p_loan': loanId, 'p_approve': approve}));

  @override
  Future<void> cancelAthleteLoan(String loanId) => _guard(() => _db.rpc('cancel_athlete_loan', params: {'p_loan': loanId}));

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
    // Portraits of club accounts' own profiles live with their papers in the documents bucket.
    final groups = <String, List<String>>{};
    for (final p in missing) {
      groups.putIfAbsent(isProfileDocumentPath(p) ? documentsBucket : bucket, () => []).add(p);
    }
    for (final MapEntry(key: from, value: paths) in groups.entries) {
      try {
        final signed = await _db.storage.from(from).createSignedUrlsResult(paths, _urlTtl.inSeconds);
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
        final rows = await _db.rpc('list_staff_accounts') as List;
        return rows.cast<Map<String, dynamic>>().map(StaffMember.fromJson).toList();
      });

  @override
  Future<void> createStaff(String login, String password, StaffRole role, {String? zalo, String? tournamentId}) =>
      _guard(() => _staffAction({
            'action': 'create',
            'login': login.trim(),
            'password': password,
            'role': role.value,
            'zalo': zalo?.trim() ?? '',
            'tournament_id': tournamentId ?? '',
          }));

  @override
  Future<void> updateStaff(String userId, {required String? zalo, required String? tournamentId}) =>
      _guard(() => _staffAction({
            'action': 'update',
            'user_id': userId,
            'zalo': zalo?.trim() ?? '',
            'tournament_id': tournamentId ?? '',
          }));

  @override
  Future<void> setStaffRole(String userId, StaffRole role) =>
      _guard(() => _staffAction({'action': 'set_role', 'user_id': userId, 'role': role.value}));

  @override
  Future<void> removeStaff(String userId) => _guard(() => _staffAction({'action': 'remove', 'user_id': userId}));

  @override
  Future<void> resetPassword(String userId, String password) =>
      _guard(() => _staffAction({'action': 'reset_password', 'user_id': userId, 'password': password}));

  // ------------------------------------------------------------ coaches

  @override
  Future<List<Coach>> coaches() => _guard(() async {
        final rows = await _db.rpc('list_member_accounts') as List;
        return rows.cast<Map<String, dynamic>>().map(Coach.fromJson).toList();
      });

  @override
  Future<void> updateCoach(
    String userId, {
    bool? active,
    String? clubId,
    String? fullName,
    String? phone,
    MemberPosition? position,
  }) =>
      _guard(() => _db.from('club_members').update({
            'active': ?active,
            'club_id': ?clubId,
            'full_name': ?fullName?.trim(),
            if (phone != null) 'phone': phone.trim().isEmpty ? null : phone.trim(),
            'position': ?position?.value,
          }).eq('user_id', userId));

  @override
  Future<void> removeCoach(String userId) => _guard(() => _db.from('club_members').delete().eq('user_id', userId));

  @override
  Future<List<Coach>> tournamentAccounts(String tournamentId) => _guard(() async {
        final rows = await _db.rpc('tournament_accounts', params: {'p_tournament': tournamentId}) as List;
        return rows.cast<Map<String, dynamic>>().map(Coach.fromJson).toList();
      });

  @override
  Future<void> setTournamentAccountActive(String userId, bool active) =>
      _guard(() => _db.rpc('set_tournament_account_active', params: {'p_user': userId, 'p_active': active}));

  @override
  Future<void> removeTournamentAccount(String userId) =>
      _guard(() => _db.rpc('remove_tournament_account', params: {'p_user': userId}));

  // ------------------------------------------------------------ unit names per tournament

  @override
  Future<List<TournamentUnit>> tournamentUnits() => _guard(() async {
        final rows = await _db.from('tournament_units').select('tournament_id, club_id, unit_name');
        return rows.map(TournamentUnit.fromJson).toList();
      });

  @override
  Future<String> setTournamentUnitName(String tournamentId, String clubId, String? name) => _guard(() async {
        final v = await _db.rpc('set_tournament_unit_name', params: {'p_tournament': tournamentId, 'p_club': clubId, 'p_name': name});
        return v as String;
      });

  @override
  Future<String> uploadOfficialFile(String clubId, PickedFile file) => _uploadDocumentFile('officials/$clubId', file);

  // ------------------------------------------------------------ board (BCH)

  @override
  Future<List<BoardMember>> boardMembers() => _guard(() async {
        // Masters and the general secretary read the table (everything); others get the public list.
        if (await _keepsBoard()) {
          final rows = await _db.from('board_members').select().order('sort_order').order('full_name');
          return rows.map(BoardMember.fromJson).toList();
        }
        final rows = await _db.rpc('board_list') as List;
        return rows.cast<Map<String, dynamic>>().map(BoardMember.fromJson).toList();
      });

  Future<bool> _keepsBoard() async {
    final user = _db.auth.currentUser;
    if (user == null || user.isAnonymous) return false;
    return await _db.rpc('has_cap', params: {'p_cap': 'board'}) == true;
  }

  @override
  Future<void> saveBoardMember(BoardMember m) => _guard(() => m.id == null
      ? _db.from('board_members').insert(m.toJson())
      : _db.from('board_members').update(m.toJson()).eq('id', m.id!));

  @override
  Future<void> deleteBoardMember(String id) => _guard(() => _db.from('board_members').delete().eq('id', id));

  @override
  Future<String> uploadBoardFile(PickedFile file) => _uploadDocumentFile('board', file);

  static const _refused = AppException('Bạn không có quyền thực hiện thao tác này.');

  @override
  Future<List<Referee>> referees() =>
      _guard(() async => (await _db.from('referees').select().order('full_name').order('id')).map(Referee.fromJson).toList());

  @override
  Future<void> saveReferee(Referee r) => _guard(() async {
        final rows = r.id == null
            ? await _db.from('referees').insert(r.toJson()).select('id')
            : await _db.from('referees').update(r.toJson()).eq('id', r.id!).select('id');
        if (rows.isEmpty) throw _refused;
      });

  @override
  Future<void> deleteReferee(String id) => _guard(() async {
        final rows = await _db.from('referees').delete().eq('id', id).select('id');
        if (rows.isEmpty) throw _refused;
      });

  @override
  Future<Map<String, List<TournamentReferee>>> tournamentReferees() => _guard(() async => {
        for (final row in await _db.from('tournament_referees').select('tournament_id, people'))
          row['tournament_id'] as String: [
            for (final p in row['people'] as List) TournamentReferee.fromJson(Map<String, dynamic>.from(p as Map)),
          ],
      });

  @override
  Future<void> saveTournamentReferees(String tournamentId, List<TournamentReferee> people) => _guard(() async {
        final rows = await _db
            .from('tournament_referees')
            .upsert({'tournament_id': tournamentId, 'people': [for (final p in people) p.toJson()]}).select('tournament_id');
        if (rows.isEmpty) throw _refused;
      });

  @override
  Future<List<TournamentReport>> tournamentReports() =>
      _guard(() async => (await _db.from('tournament_reports').select()).map(TournamentReport.fromJson).toList());

  @override
  Future<void> saveTournamentReport(String tournamentId, ReportContent content, {bool send = false}) => _guard(() async {
        final json = content.toJson();
        final rows = await _db
            .from('tournament_reports')
            .upsert({'tournament_id': tournamentId, 'content': json, if (send) 'sent_content': json})
            .select('tournament_id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<String> uploadReportPhoto(String tournamentId, PickedFile file) =>
      _uploadDocumentFile('tournament-reports/$tournamentId', file);

  @override
  Future<Uint8List?> documentBytes(String path) async {
    try {
      return await _db.storage.from(documentsBucket).download(path);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> removeDocumentFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(documentsBucket).remove(paths);
    } catch (_) {
      // Orphaned files are harmless; never block the main action on cleanup.
    }
  }

  Future<String> _uploadDocumentFile(String folder, PickedFile file) => _guard(() async {
        final dot = file.name.lastIndexOf('.');
        final ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : 'pdf';
        final path = '$folder/${_randomId()}.$ext';
        await _db.storage
            .from(documentsBucket)
            .uploadBinary(path, file.bytes, fileOptions: FileOptions(contentType: file.mimeType));
        return path;
      });

  // ------------------------------------------------------------ legal documents

  @override
  Future<List<LegalDocument>> legalDocuments() => _guard(() async {
        final rows = await _db.from('legal_documents').select().order('sort_order').order('created_at');
        return rows.map(LegalDocument.fromJson).toList();
      });

  @override
  Future<void> saveLegalDocument(LegalDocument d) => _guard(() => d.id == null
      ? _db.from('legal_documents').insert(d.toJson())
      : _db
          .from('legal_documents')
          .update({...d.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', d.id!));

  @override
  Future<void> deleteLegalDocument(LegalDocument d) => _guard(() async {
        await _db.from('legal_documents').delete().eq('id', d.id!);
        await removeDocumentFiles([d.filePath]);
      });

  @override
  Future<String> uploadLegalFile(PickedFile file) => _uploadDocumentFile('legal', file);

  // ------------------------------------------------------------ guide videos

  @override
  Future<FormWording> formWording() => _guard(() async => FormWording.fromRows(await _db.from('form_texts').select('id, text, updated_at')));

  @override
  Future<void> saveFormWording(Map<FormPassage, String?> changes) => _guard(() async {
        final kept = [for (final MapEntry(:key, :value) in changes.entries) if (value != null) {'id': key.id, 'text': value}];
        final dropped = [for (final MapEntry(:key, :value) in changes.entries) if (value == null) key.id];
        if (kept.isNotEmpty) await _db.from('form_texts').upsert(kept);
        if (dropped.isNotEmpty) await _db.from('form_texts').delete().inFilter('id', dropped);
      });

  @override
  Future<List<Sponsor>> sponsors() => _guard(() async {
        final rows = await _db.from('sponsors').select().order('sort_order').order('created_at');
        return rows.map(Sponsor.fromJson).toList();
      });

  @override
  Future<void> saveSponsor(Sponsor s) => _guard(
      () => s.id == null ? _db.from('sponsors').insert(s.toJson()) : _db.from('sponsors').update(s.toJson()).eq('id', s.id!));

  @override
  Future<void> deleteSponsor(String id) => _guard(() => _db.from('sponsors').delete().eq('id', id));

  static const guideVideoBucket = 'guide-videos';

  @override
  Future<List<GuideVideo>> guideVideos() => _guard(() async {
        final rows = await _db.from('guide_videos').select().order('sort_order').order('created_at');
        return rows.map(GuideVideo.fromJson).toList();
      });

  @override
  Future<void> saveGuideVideo(GuideVideo v) => _guard(() => v.id == null
      ? _db.from('guide_videos').insert(v.toJson())
      : _db
          .from('guide_videos')
          .update({...v.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', v.id!));

  @override
  Future<void> deleteGuideVideo(GuideVideo v) => _guard(() async {
        await _db.from('guide_videos').delete().eq('id', v.id!);
        if (v.videoPath != null) await removeGuideVideoFiles([v.videoPath!]);
      });

  @override
  Future<String> uploadGuideVideo(PickedFile file) => _guard(() async {
        final dot = file.name.lastIndexOf('.');
        final ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : 'mp4';
        // The bucket takes mp4, webm, quicktime and (since 2026-12-24) PDF only; m4v is mp4 in another box.
        final type = switch (ext) {
          'mp4' || 'm4v' => 'video/mp4',
          'webm' => 'video/webm',
          'mov' => 'video/quicktime',
          'pdf' => 'application/pdf',
          _ => throw const AppException('Chỉ nhận tệp PDF hoặc video MP4, WEBM, MOV.'),
        };
        final path = '${_randomId()}.$ext';
        await _db.storage.from(guideVideoBucket).uploadBinary(path, file.bytes, fileOptions: FileOptions(contentType: type));
        return path;
      });

  @override
  Future<void> removeGuideVideoFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(guideVideoBucket).remove(paths);
    } catch (_) {
      // Orphaned files are harmless; never block the main action on cleanup.
    }
  }

  @override
  String guideVideoUrl(String path) => _db.storage.from(guideVideoBucket).getPublicUrl(path);

  @override
  Future<List<MemberSearchResult>> searchMembers(String query) => _guard(() async {
        final rows = await _db.rpc('search_members', params: {'p_query': query.trim()}) as List;
        return rows.cast<Map<String, dynamic>>().map(MemberSearchResult.fromJson).toList();
      });

  @override
  Future<List<TournamentAthlete>> searchTournamentAthletes(String query) => _guard(() async {
        final rows = await _db.rpc('search_tournament_athletes', params: {'p_query': query.trim()}) as List;
        return rows.cast<Map<String, dynamic>>().map(TournamentAthlete.fromJson).toList();
      });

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
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) => _guard(() async {
        final path = '$folder/${_randomId()}.${_imageExt(mimeType)}';
        await _db.storage.from(publicBucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mimeType));
        return path;
      });

  @override
  String publicImageUrl(String path) => _db.storage.from(publicBucket).getPublicUrl(path);

  // ------------------------------------------------------------ belt exams

  @override
  Future<List<BeltExam>> beltExams() => _guard(() async {
        final rows = await _db.from('belt_exams').select().order('exam_date', ascending: false);
        // The boards clubs propose are internal: the server gives them to the organizing club and the
        // staff who follow exams.
        final proposed = _db.auth.currentUser == null
            ? const <Map<String, dynamic>>[]
            : await readAllRows((from, to) => _db.from('belt_exam_proposals').select('exam_id, judges').order('exam_id').range(from, to));
        final boards = {for (final p in proposed) p['exam_id']: BeltExam.judgeList(p['judges'])};
        return [for (final e in rows.map(BeltExam.fromJson)) e.copyWith(proposedJudges: boards[e.id])];
      });

  @override
  Future<void> saveBeltExam(BeltExam e) => _guard(() async {
        var id = e.id;
        if (id == null) {
          id = (await _db.from('belt_exams').insert(e.toJson()).select('id').single())['id'] as String;
          if (e.proposedJudges.isEmpty) return;
        } else {
          await _db.from('belt_exams').update(e.toJson()).eq('id', id);
        }
        if (e.clubId == null) return;
        await _db.from('belt_exam_proposals').upsert({'exam_id': id, 'judges': [for (final j in e.proposedJudges) j.toJson()]});
      });

  @override
  Future<void> deleteBeltExam(String id) => _guard(() => _db.from('belt_exams').delete().eq('id', id));

  @override
  Future<List<BeltExamEntry>> beltExamEntries() => _guard(() async {
        // The result column is not readable: the server gives each account only the results it may see
        // (staff who follow exams; clubs once the exam is completed).
        final rows = await readAllRows((from, to) => _db
            .from('belt_exam_entries')
            .select('id, exam_id, club_id, athlete_id, full_name, birth_year, gender, current_belt, target_belt, created_at, added_late')
            .order('full_name')
            .order('id')
            .range(from, to));
        final Map<String, Object?> results;
        try {
          results = {
            for (final r in await _examResultRows()) r['id'] as String: r['result'],
          };
        } on PostgrestException catch (e) {
          // the server from before 20261225090000 has no such function and still lets the column be read
          if (e.code != 'PGRST202') rethrow;
          final all =
              await readAllRows((from, to) => _db.from('belt_exam_entries').select().order('full_name').order('id').range(from, to));
          return all.map(BeltExamEntry.fromJson).toList();
        }
        return [
          for (final r in rows) BeltExamEntry.fromJson({...r, if (results.containsKey(r['id'])) 'result': results[r['id']]}),
        ];
      });

  @override
  Future<void> saveBeltExamEntry(BeltExamEntry e) => _guard(() => e.id == null
      ? _db.from('belt_exam_entries').insert(e.toJson())
      : _db.from('belt_exam_entries').update(e.toJson()).eq('id', e.id!));

  @override
  Future<void> deleteBeltExamEntry(String id) => _guard(() => _db.from('belt_exam_entries').delete().eq('id', id));

  @override
  Future<ExamMarkSheet> examMarks(String examId) => _guard(() async {
        final rows = await _db.from('belt_exam_marks').select().eq('exam_id', examId);
        final sheet = await _db.from('belt_exam_mark_sheets').select('submitted_at').eq('exam_id', examId).maybeSingle();
        return ExamMarkSheet(
          rows: {for (final r in rows.map(ExamMarks.fromJson)) r.entryId: r},
          submittedAt: DateTime.tryParse('${sheet?['submitted_at']}')?.toLocal(),
        );
      });

  @override
  Future<void> saveExamMarks(List<ExamMarks> rows) =>
      _guard(() => _db.from('belt_exam_marks').upsert([for (final r in rows) r.toJson()]));

  @override
  Future<void> submitExamMarks(String examId) => _guard(() => _db.rpc('submit_exam_marks', params: {'p_exam': examId}));

  @override
  Future<void> reopenExamMarks(String examId) => _guard(() => _db.rpc('reopen_exam_marks', params: {'p_exam': examId}));

  @override
  Future<List<ExamJudgeLink>> examJudgeLinks(String examId) => _guard(() async {
        final rows = await _db.from('exam_judge_links').select().eq('exam_id', examId).order('judge');
        return rows.map(ExamJudgeLink.fromJson).toList();
      });

  @override
  Future<List<ExamJudgeLink>> openExamJudgeLinks(String examId, List<String> names, int days, {List<Set<ExamPart>>? parts}) =>
      _guard(() async {
        final rows = await _db.rpc('open_exam_judge_links', params: {
          'p_exam': examId,
          'p_names': names,
          'p_days': days,
          'p_parts': parts == null ? null : [for (final p in parts) examPartsToJson(p)],
        });
        return [for (final r in rows as List) ExamJudgeLink.fromJson((r as Map).cast<String, dynamic>())]..sort((a, b) => a.judge.compareTo(b.judge));
      });

  @override
  Future<ExamJudgeLink> setExamJudgeParts(String token, Set<ExamPart> parts) => _guard(() async {
        final row = await _db.rpc('set_exam_judge_parts', params: {'p_token': token, 'p_parts': examPartsToJson(parts)});
        return ExamJudgeLink.fromJson((row as Map).cast<String, dynamic>());
      });

  @override
  Future<void> closeExamJudgeLinks(String examId) => _guard(() => _db.from('exam_judge_links').delete().eq('exam_id', examId));

  @override
  Future<Map<String, Map<int, Map<ExamPart, ExamMark>>>> examJudgeMarks(String examId) => _guard(() async {
        final rows = await _db.from('exam_judge_marks').select('entry_id, judge, marks').eq('exam_id', examId);
        final out = <String, Map<int, Map<ExamPart, ExamMark>>>{};
        for (final r in rows) {
          (out[r['entry_id'] as String] ??= {})[(r['judge'] as num).toInt()] = examMarksFromJson(r['marks']);
        }
        return out;
      });

  @override
  Future<ExamGrouping> examGrouping(String examId) => _guard(() async {
        final row = await _db.from('exam_groups').select('layout').eq('exam_id', examId).maybeSingle();
        return ExamGrouping.fromJson(row?['layout']);
      });

  @override
  Future<void> saveExamGrouping(String examId, ExamGrouping groups) => _guard(() => _db
      .from('exam_groups')
      .upsert({'exam_id': examId, 'layout': groups.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}));

  @override
  Future<ExamJudgeSheet?> examJudgeSheet(String token) => _guard(() async {
        final j = await _db.rpc('exam_judge_sheet', params: {'p_token': token});
        return j is Map ? ExamJudgeSheet.fromJson(j.cast<String, dynamic>()) : null;
      });

  @override
  Future<void> saveExamJudgeMarks(String token, String entryId, Map<ExamPart, ExamMark> marks, {bool? verdict}) => _guard(() => _db.rpc(
      'exam_judge_save',
      params: {'p_token': token, 'p_entry': entryId, 'p_marks': examMarksToJson(marks), 'p_verdict': verdict}));

  @override
  Future<Map<String, Map<int, bool>>> examJudgeVerdicts(String examId) => _guard(() async {
        final rows = await _db.from('exam_judge_marks').select('entry_id, judge, verdict').eq('exam_id', examId).not('verdict', 'is', null);
        final out = <String, Map<int, bool>>{};
        for (final r in rows) {
          (out[r['entry_id'] as String] ??= {})[(r['judge'] as num).toInt()] = r['verdict'] as bool;
        }
        return out;
      });

  @override
  Future<ExamStats> examStats(String examId) => _guard(() async {
        final j = await _db.rpc('exam_stats', params: {'p_exam': examId});
        return ExamStats.fromJson((j as Map).cast<String, dynamic>());
      });

  @override
  Future<int> publishExamResults(String examId) => _guard(() async {
        final n = await _db.rpc('publish_exam_results', params: {'p_exam': examId});
        return (n as num).toInt();
      });

  @override
  Future<int> unpublishExamResults(String examId) => _guard(() async {
        final n = await _db.rpc('unpublish_exam_results', params: {'p_exam': examId});
        return (n as num).toInt();
      });

  // ------------------------------------------------------------ certificates

  @override
  Future<List<Certificate>> certificates() => _guard(() async {
        final rows = await readAllRows((from, to) => _db.from('certificates').select().order('created_at').order('id').range(from, to));
        return rows.map(Certificate.fromJson).toList();
      });

  @override
  Future<Certificate?> verifyCertificate(String code) => _guard(() async {
        final rows = await _db.rpc('check_certificate', params: {'p_code': code.trim()}) as List;
        return rows.isEmpty ? null : Certificate.fromJson(rows.first as Map<String, dynamic>);
      });

  @override
  Future<CardCheck?> verifyCard(String code) => _guard(() async {
        final j = await _db.rpc('verify_card', params: {'p_code': code.trim()});
        return j is Map ? CardCheck.fromJson(j.cast<String, dynamic>()) : null;
      });

  // ------------------------------------------------------------ fees

  @override
  Future<List<FeeConfirmation>> feeConfirmations() => _guard(() async {
        if (_db.auth.currentUser == null) return const <FeeConfirmation>[];
        final rows = await readAllRows((from, to) => _db.from('fee_confirmations').select().order('id').range(from, to));
        return rows.map(FeeConfirmation.fromJson).toList();
      });

  @override
  Future<void> confirmFee(FeeConfirmation c) =>
      _guard(() => _db.from('fee_confirmations').upsert(c.toJson(), onConflict: 'kind,event_id,club_id'));

  @override
  Future<void> cancelFee(FeeKind kind, String eventId, String clubId) => _guard(() => _db
      .from('fee_confirmations')
      .delete()
      .eq('kind', kind.value)
      .eq('event_id', eventId)
      .eq('club_id', clubId));

  @override
  Future<void> setExamJudgeLinksAllowed(String examId, bool allowed) => _guard(() async {
        final rows = await _db.from('belt_exams').update({'judge_links': allowed}).eq('id', examId).select('judge_links');
        if (rows.isEmpty || rows.first['judge_links'] != allowed) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<void> saveExamEntryFee(String examId, int fee) => _guard(() async {
        final rows = await _db.from('belt_exams').update({'entry_fee': fee}).eq('id', examId).select('entry_fee');
        // the guard trigger keeps the old fee for accounts without the right
        if (rows.isEmpty || rows.first['entry_fee'] != fee) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<List<PaymentAccount>> paymentAccounts() => _guard(() async {
        final rows = await _db.from('payment_accounts').select();
        return rows.map(PaymentAccount.fromJson).toList();
      });

  @override
  Future<void> savePaymentAccount(PaymentAccount a) =>
      _guard(() => _db.from('payment_accounts').upsert(a.toJson(), onConflict: 'tournament_id'));

  @override
  Future<List<FinanceEntry>> financeEntries() => _guard(() async {
        // a response holds at most 1000 rows
        const page = 1000;
        final rows = <Map<String, dynamic>>[];
        while (true) {
          final part =
              await _db.from('finance_entries').select().order('entry_date').order('id').range(rows.length, rows.length + page - 1);
          rows.addAll(part);
          if (part.length < page) return rows.map(FinanceEntry.fromJson).toList();
        }
      });

  @override
  Future<void> saveFinanceEntry(FinanceEntry e) => _guard(() async {
        if (e.id == null) return _db.from('finance_entries').insert(e.toJson());
        final rows = await _db.from('finance_entries').update(e.toJson()).eq('id', e.id!).select('id');
        if (rows.isEmpty) throw const AppException('Khoản này không còn hoặc bạn không có quyền sửa.');
      });

  @override
  Future<void> deleteFinanceEntry(String id) => _guard(() => _db.from('finance_entries').delete().eq('id', id));

  // ------------------------------------------------------------ notifications

  @override
  Future<List<AppNotification>> notifications() => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) return const <AppNotification>[];
        // Read a wider window, then drop the ones this user cleared from the bell.
        final recent = await _db.from('notifications').select().order('created_at', ascending: false).limit(200);
        if (recent.isEmpty) return const <AppNotification>[];
        final hides = await _db
            .from('notification_hides')
            .select('notification_id')
            .inFilter('notification_id', [for (final r in recent) r['id']]);
        final hidden = {for (final r in hides) (r['notification_id'] as num).toInt()};
        final rows = recent.where((r) => !hidden.contains((r['id'] as num).toInt())).take(40).toList();
        if (rows.isEmpty) return const <AppNotification>[];
        final reads = await _db
            .from('notification_reads')
            .select('notification_id')
            .inFilter('notification_id', [for (final r in rows) r['id']]);
        final read = {for (final r in reads) (r['notification_id'] as num).toInt()};
        return [
          for (final r in rows) AppNotification.fromJson(r, read: read.contains((r['id'] as num).toInt())),
        ];
      });

  @override
  Future<void> markNotificationsRead(List<int> ids) => _guard(() async {
        if (ids.isEmpty) return;
        await _db
            .from('notification_reads')
            .upsert([for (final id in ids) {'notification_id': id}], onConflict: 'notification_id,user_id', ignoreDuplicates: true);
      });

  @override
  Future<void> hideNotifications(List<int> ids) => _guard(() async {
        if (ids.isEmpty) return;
        await _db
            .from('notification_hides')
            .upsert([for (final id in ids) {'notification_id': id}], onConflict: 'notification_id,user_id', ignoreDuplicates: true);
      });

  @override
  Future<int> sendNotice(String title, String body, {List<String>? clubIds}) => _guard(() async {
        final n = await _db.rpc('send_notice', params: {'p_title': title, 'p_body': body, 'p_clubs': clubIds});
        return (n as num).toInt();
      });

  @override
  Future<List<AuditEntry>> auditLog({int limit = 500}) => _guard(() async {
        final rows = await _db.from('audit_log').select().order('id', ascending: false).limit(limit);
        return rows.map(AuditEntry.fromJson).toList();
      });

  // ------------------------------------------------------------ achievements

  @override
  Future<List<Achievement>> achievements() => _guard(() async {
        final rows = await readAllRows(
            (from, to) => _db.from('achievements').select().order('achieved_on', ascending: false).order('id').range(from, to));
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
        final rows = await readAllRows(
            (from, to) => _db.from('documents').select().order('created_at', ascending: false).order('id').range(from, to));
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
        final clubs = rows.cast<Map<String, dynamic>>().map(ClubContact.fromJson).toList();
        // each club's verified Trưởng CLB, shown while the club leaves the person and phone empty
        final heads = <String, (String?, String?)>{};
        try {
          for (final r in (await _db.rpc('club_head_contacts') as List).cast<Map<String, dynamic>>()) {
            heads.putIfAbsent(r['club_id'] as String, () => (r['full_name'] as String?, r['phone'] as String?));
          }
        } on PostgrestException catch (e) {
          // the server from before 20261227110000 has no such function
          if (e.code != 'PGRST202') rethrow;
        }
        return [for (final c in clubs) heads[c.id] == null ? c : c.withHead(heads[c.id]!.$1, heads[c.id]!.$2)];
      });

  @override
  Future<void> updateClubContact(ClubContact c) => _guard(() => _db.rpc('update_club_contact', params: c.toParams()));

  @override
  Future<String?> setClubLogo(String clubId, String? path) =>
      _guard(() async => await _db.rpc('set_club_logo', params: {'p_club': clubId, 'p_path': path}) as String?);

  @override
  Future<String?> setClubBackground(String clubId, String? path) =>
      _guard(() async => await _db.rpc('set_club_background', params: {'p_club': clubId, 'p_path': path}) as String?);

  @override
  Future<void> removePublicImages(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(publicBucket).remove(paths);
    } catch (_) {
      // A leftover image is harmless; never block the main action on cleanup.
    }
  }

  @override
  Future<FederationInfo> federationInfo() => _guard(() async {
        final row = await _db.from('federation_info').select().eq('id', 1).maybeSingle();
        return row == null ? FederationInfo.empty : FederationInfo.fromJson(row);
      });

  @override
  Future<void> saveFederationInfo(FederationInfo info) => _guard(() => _db
      .from('federation_info')
      .update({...info.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1));

  @override
  Future<void> saveFederationImage(FederationImage which, String? path) => _guard(() => which == FederationImage.boardBackground
      // the general secretary changes the board background too, through its own RPC
      ? _db.rpc('set_board_background', params: {'p_path': path})
      : _db
          .from('federation_info')
          .update({which.column: path, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1));

  @override
  Future<void> saveZaloBusiness(String? number) => _guard(() => _db.from('federation_info').update({
        'zalo_business': (number?.trim().isEmpty ?? true) ? null : number!.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveGateBackground(String? key) => _guard(() => _db.from('federation_info').update({
        'gate_bg': key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveExamPhotos(bool allowed) => _guard(() => _db.from('federation_info').update({
        'exam_photos': allowed,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveFederationColor(FederationColor which, String? hex) => _guard(() => _db.from('federation_info').update({
        which.column: hex,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveHomeSlogan(HomeSlogan? slogan) => _guard(() => _db.from('federation_info').update({
        'slogan': slogan?.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveHeroPhotos(List<String> paths, {required bool autoplay}) => _guard(() => _db.from('federation_info').update({
        'hero_paths': paths,
        'hero_path': paths.firstOrNull,
        'hero_autoplay': autoplay,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  @override
  Future<void> saveHomeClip(String? path) => _guard(() => _db.from('federation_info').update({
        'home_clip_path': path,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', 1));

  // ------------------------------------------------------------ Trưởng CLB of several clubs

  @override
  Future<List<HeadClub>> myHeadClubs() => _guard(() async {
        final rows = await _db.rpc('my_head_clubs') as List;
        return rows.cast<Map<String, dynamic>>().map(HeadClub.fromJson).toList();
      });

  @override
  Future<void> requestHeadClub(String name, String? decisionPath, {String? commune}) => _guard(() => _db.rpc(
        'request_head_club',
        params: {
          'p_name': name.trim(),
          'p_decision_path': decisionPath,
          if (commune != null && commune.trim().isNotEmpty) 'p_commune': commune.trim(),
        },
      ));

  @override
  Future<String?> setHeadClubDecision(String linkId, String decisionPath) => _guard(() async =>
      await _db.rpc('set_head_club_decision', params: {'p_link': linkId, 'p_decision_path': decisionPath}) as String?);

  @override
  Future<String?> removeHeadClub(String linkId) =>
      _guard(() async => await _db.rpc('remove_head_club', params: {'p_link': linkId}) as String?);

  @override
  Future<void> switchHeadClub(String clubId) => _guard(() => _db.rpc('switch_head_club', params: {'p_club': clubId}));

  @override
  Future<List<HeadClub>> headClubRequests() => _guard(() async {
        final rows = await _db.rpc('list_head_clubs') as List;
        return rows.cast<Map<String, dynamic>>().map(HeadClub.fromJson).toList();
      });

  @override
  Future<void> reviewHeadClub(String linkId, {required bool approve, String? clubId, String? name, String? note}) =>
      _guard(() => _db.rpc('review_head_club', params: {
            'p_link': linkId,
            'p_approve': approve,
            'p_club': clubId,
            'p_name': name?.trim(),
            'p_note': note?.trim(),
          }));

  @override
  Future<void> confirmHeadDecision(String linkId, {required bool confirm, String? note}) => _guard(() =>
      _db.rpc('confirm_head_decision', params: {'p_link': linkId, 'p_confirm': confirm, 'p_note': note?.trim()}));

  // ------------------------------------------------------------ club accounts' own profiles

  @override
  Future<AccountProfile?> myProfile() => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) return null;
        final row = await _db.from('account_profiles').select().eq('user_id', user.id).maybeSingle();
        return row == null ? null : AccountProfile.fromJson(row);
      });

  @override
  Future<String> uploadProfileFile(PickedFile file) async {
    final user = _db.auth.currentUser;
    if (user == null) throw const AppException('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
    // documents/profiles/<user id>/ (storage policy documents_profiles_insert)
    return _uploadDocumentFile('profiles/${user.id}', file);
  }

  /// The own signature files, newest first (their names carry the time they were saved).
  Future<List<String>> _mySignaturePaths() async {
    final user = _db.auth.currentUser;
    if (user == null) return const [];
    final folder = 'profiles/${user.id}';
    final files = await _db.storage.from(documentsBucket).list(path: folder, searchOptions: const SearchOptions(search: 'signature-'));
    final names = [for (final f in files) if (f.name.startsWith('signature-') && f.name.endsWith('.png')) f.name]..sort();
    return [for (final n in names.reversed) '$folder/$n'];
  }

  @override
  Future<Uint8List?> mySignature() => _guard(() async {
        final paths = await _mySignaturePaths();
        return paths.isEmpty ? null : await _db.storage.from(documentsBucket).download(paths.first);
      });

  @override
  Future<void> saveMySignature(Uint8List png) => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) throw const AppException('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
        final old = await _mySignaturePaths();
        final stamp = DateTime.now().toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0');
        // documents/profiles/<user id>/ (storage policy documents_profiles_insert); never
        // overwritten (no update policy): a new name, then the old files go
        await _db.storage
            .from(documentsBucket)
            .uploadBinary('profiles/${user.id}/signature-$stamp.png', png, fileOptions: const FileOptions(contentType: 'image/png'));
        if (old.isNotEmpty) await _db.storage.from(documentsBucket).remove(old);
      });

  @override
  Future<void> deleteMySignature() => _guard(() async {
        final old = await _mySignaturePaths();
        if (old.isNotEmpty) await _db.storage.from(documentsBucket).remove(old);
      });

  @override
  Future<List<String>> saveMyProfile(AccountProfile profile) => _guard(() async {
        final unused = await _db.rpc('save_my_profile', params: {'p_profile': profile.toJson()});
        return [for (final p in (unused as List?) ?? const []) p as String];
      });

  // table account_profile_drafts, the account's own row only (RLS); updated_at is the server's
  @override
  Future<ProfileDraft?> myProfileDraft() => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) return null;
        final row = await _db.from('account_profile_drafts').select().eq('user_id', user.id).maybeSingle();
        return row == null ? null : ProfileDraft.fromRow(row);
      });

  @override
  Future<ProfileDraft> saveMyProfileDraft(AccountProfile draft) => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) throw const AppException('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
        final row = await _db
            .from('account_profile_drafts')
            .upsert({'user_id': user.id, 'data': draft.toJson()})
            .select()
            .single();
        return ProfileDraft.fromRow(row);
      });

  @override
  Future<void> deleteMyProfileDraft() => _guard(() async {
        final user = _db.auth.currentUser;
        if (user == null) return;
        await _db.from('account_profile_drafts').delete().eq('user_id', user.id);
      });

  @override
  Future<List<ClubPerson>> clubPeople() => _guard(() async {
        final rows = await _db.rpc('club_people') as List;
        return rows.cast<Map<String, dynamic>>().map(ClubPerson.fromJson).toList();
      });

  @override
  Future<void> reviewProfile(String userId, {required bool approve, String? note}) => _guard(() =>
      _db.rpc('review_account_profile', params: {'p_user': userId, 'p_approve': approve, 'p_note': note?.trim()}));

  @override
  Future<List<HeadPaperCopy>> headPaperCopies() => _guard(() async {
        final rows = await _db.rpc('head_paper_copies') as List;
        return rows.cast<Map<String, dynamic>>().map(HeadPaperCopy.fromJson).toList();
      });

  // storage policy documents_head_records_insert (cap head_records)
  @override
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file) => _uploadDocumentFile('head-records/heads/$userId', file);

  @override
  Future<List<String>> saveHeadPaperCopy(HeadPaperCopy copy) => _guard(() async {
        final unused = await _db.rpc('save_head_paper_copy', params: {
          'p_user': copy.userId,
          for (final f in ProfileFile.values) _paperParam[f]!: copy.files[f],
          'p_note': copy.note,
        });
        return [for (final p in (unused as List? ?? const [])) p as String];
      });

  /// The RPC parameter of each paper (save_head_paper_copy, save_head_invite).
  static const _paperParam = {
    ProfileFile.idFront: 'p_id_front',
    ProfileFile.idBack: 'p_id_back',
    ProfileFile.application: 'p_application',
    ProfileFile.decision: 'p_decision',
  };

  @override
  Future<List<HeadInvite>> headInvites() => _guard(() async {
        final rows = await _db.rpc('head_records_list') as List;
        return rows.cast<Map<String, dynamic>>().map(HeadInvite.fromJson).toList();
      });

  // same storage policy: cap head_records, which masters and the kế toán hold
  @override
  Future<String> uploadHeadInviteFile(PickedFile file) => _uploadDocumentFile('head-records/invites', file);

  @override
  Future<HeadInviteSaved> saveHeadInvite({
    String? id,
    required String fullName,
    required String phone,
    Map<ProfileFile, String> files = const {},
    String? note,
  }) =>
      _guard(() async {
        final row = await _db.rpc('save_head_invite', params: {
          'p_id': id,
          'p_name': fullName.trim(),
          'p_phone': phone.trim(),
          for (final f in ProfileFile.values) _paperParam[f]!: files[f],
          'p_note': note?.trim(),
        });
        final j = (row as Map).cast<String, dynamic>();
        return (
          id: j['id'] as String,
          unused: [for (final p in (j['unused'] as List? ?? const [])) p as String],
          linkedEmail: j['linked_email'] as String?,
        );
      });

  @override
  Future<void> deleteHeadInvite(String id) => _guard(() => _db.rpc('delete_head_invite', params: {'p_id': id}));

  @override
  Future<List<ClubPerson>> myClubStaff() => _guard(() async {
        final rows = await _db.rpc('my_club_staff') as List;
        return rows.cast<Map<String, dynamic>>().map(ClubPerson.fromJson).toList();
      });

  Future<void> _clubStaff(Map<String, dynamic> body) => _guard(() => _db.functions.invoke('club-staff', body: body));

  @override
  Future<void> createClubStaff({
    required String clubId,
    required MemberPosition position,
    required String username,
    required String password,
    required String fullName,
    required String phone,
  }) =>
      _clubStaff({
        'action': 'create',
        'club_id': clubId,
        'position': position.value,
        'username': username.trim().toLowerCase(),
        'password': password,
        'full_name': fullName.trim(),
        'phone': phone.trim(),
      });

  @override
  Future<void> resetClubStaffPassword(String userId, String password) =>
      _clubStaff({'action': 'reset_password', 'user_id': userId, 'password': password});

  @override
  Future<void> removeClubStaff(String userId) => _clubStaff({'action': 'remove', 'user_id': userId});

  // ------------------------------------------------------------ club management (VIP)

  @override
  Future<DateTime?> clubVipUntil(String clubId) => _guard(() async {
        final v = await _db.rpc('club_vip_until', params: {'p_club': clubId});
        return v == null ? null : DateTime.parse(v as String);
      });

  @override
  Future<List<ClubVip>> clubVips() => _guard(() async {
        final rows = await _db.from('club_vip').select('user_id, expires_at, plan');
        return rows.map(ClubVip.fromJson).toList();
      });

  @override
  Future<VipPlan?> clubVipPlan(String clubId) => _guard(() async {
        final v = await _db.rpc('club_vip_plan', params: {'p_club': clubId});
        return v == null ? null : VipPlan.of(v);
      });

  @override
  Future<DateTime?> setClubVip(String userId, int months, {VipPlan plan = VipPlan.basic}) => _guard(() async {
        final v = await _db.rpc('set_club_vip', params: {'p_user': userId, 'p_months': months, 'p_plan': plan.id});
        return v == null ? null : DateTime.parse(v as String);
      });

  static const webBillBucket = 'web-bills';

  @override
  Future<PaymentAccount?> webPaymentAccount() => _guard(() async {
        final row = await _db.from('web_payment_account').select().maybeSingle();
        return row == null ? null : PaymentAccount.fromJson(row);
      });

  @override
  Future<void> saveWebPaymentAccount(PaymentAccount a) =>
      _guard(() => _db.from('web_payment_account').upsert({...a.toJson()..remove('tournament_id'), 'id': true}));

  @override
  Future<WebPrices> webPrices() => _guard(() async => WebPrices.fromJson(await _db.from('web_prices').select().single()));

  // `select` makes a change that RLS let nothing through an error
  @override
  Future<void> saveWebPrices(WebPrices p) => _guard(() => _db.from('web_prices').update(p.toJson()).eq('id', true).select().single());

  @override
  Future<List<WebPayment>> webPayments() => _guard(() async {
        final rows = await readAllRows(
            (from, to) => _db.from('web_payments').select().order('created_at', ascending: false).order('id').range(from, to));
        return rows.map(WebPayment.fromJson).toList();
      });

  @override
  Future<void> sendWebPayment(WebPaymentKind kind,
          {required String clubId, required PickedFile bill, required int amount, VipPlan? plan, int? months, String? requestId}) =>
      _guard(() async {
        final id = List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        final path = '$clubId/$id.${bill.mimeType == 'image/png' ? 'png' : bill.mimeType == 'image/webp' ? 'webp' : 'jpg'}';
        final files = _db.storage.from(webBillBucket);
        await files.uploadBinary(path, bill.bytes, fileOptions: FileOptions(contentType: bill.mimeType));
        try {
          await _db.rpc('send_web_payment',
              params: {'p_kind': kind.name, 'p_bill': path, 'p_amount': amount, 'p_plan': plan?.id, 'p_months': months, 'p_request': requestId});
        } catch (_) {
          // the server keeps the picture when the payment did get through
          await files.remove([path]).catchError((_) => <FileObject>[]);
          rethrow;
        }
      });

  @override
  Future<void> recordWebPayment(WebPaymentKind kind,
          {required int amount, String? userId, VipPlan? plan, int? months, String? requestId, String? note}) =>
      _guard(() => _db.rpc('record_web_payment', params: {
            'p_kind': kind.name,
            'p_amount': amount,
            'p_user': userId,
            'p_plan': plan?.id,
            'p_months': months,
            'p_request': requestId,
            'p_note': note,
          }));

  @override
  Future<void> decideWebPayment(String id, {required bool confirm, String? reason}) =>
      _guard(() => _db.rpc('decide_web_payment', params: {'p_id': id, 'p_confirm': confirm, 'p_reason': reason}));

  @override
  Future<Uint8List> webBillBytes(String path) => _guard(() => _db.storage.from(webBillBucket).download(path));

  static const clubPhotoBucket = 'club-photos';

  @override
  Future<ClubPhotoBox> clubPhotos(String clubId) => _guard(() async =>
      ClubPhotoBox.fromJson((await _db.rpc('club_photos', params: {'p_club': clubId}) as Map).cast<String, dynamic>()));

  @override
  Future<void> uploadClubPhoto(String clubId, {required PickedFile photo, required PickedFile thumb}) => _guard(() async {
        final id = List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        final path = '$clubId/$id.${photo.mimeType == 'image/png' ? 'png' : photo.mimeType == 'image/webp' ? 'webp' : 'jpg'}';
        final files = _db.storage.from(clubPhotoBucket);
        try {
          await files.uploadBinary(clubPhotoThumb(path), thumb.bytes, fileOptions: FileOptions(contentType: thumb.mimeType));
          try {
            await files.uploadBinary(path, photo.bytes, fileOptions: FileOptions(contentType: photo.mimeType));
          } catch (_) {
            await files.remove([clubPhotoThumb(path)]).catchError((_) => <FileObject>[]);
            rethrow;
          }
        } on StorageException catch (e) {
          if (e.message.contains('row-level security')) {
            throw const AppException('Kho ảnh đã đầy, hoặc câu lạc bộ không còn VIP Gói 2.');
          }
          rethrow;
        }
      });

  @override
  Future<int> deleteClubPhotos(List<String> paths) => _guard(() async {
        var gone = 0;
        for (var i = 0; i < paths.length; i += 100) {
          final part = paths.skip(i).take(100).toList();
          final removed = await _db.storage.from(clubPhotoBucket).remove([...part, ...part.map(clubPhotoThumb)]);
          gone += removed.where((f) => part.contains(f.name)).length;
        }
        return gone;
      });

  @override
  Future<Map<String, String>> clubPhotoUrls(List<String> paths) => _guard(() async {
        final urls = <String, String>{};
        for (var i = 0; i < paths.length; i += 500) {
          final signed =
              await _db.storage.from(clubPhotoBucket).createSignedUrlsResult(paths.skip(i).take(500).toList(), _urlTtl.inSeconds);
          for (final s in signed) {
            if (s case SignedUrlSuccess(:final path, :final signedUrl)) urls[path] = signedUrl;
          }
        }
        return urls;
      });

  @override
  Future<Uint8List> clubPhotoBytes(String path) => _guard(() => _db.storage.from(clubPhotoBucket).download(path));

  /// Every row of [table] for [clubId], 1000 at a time (the API's row limit).
  Future<List<Map<String, dynamic>>> _allRows(String table, String clubId, String columns, String order) async {
    const page = 1000;
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final part = await _db.from(table).select(columns).eq('club_id', clubId).order(order).range(rows.length, rows.length + page - 1);
      rows.addAll(part);
      if (part.length < page) return rows;
    }
  }

  @override
  Future<List<AttendanceEntry>> attendance(String clubId) => _guard(() async =>
      (await _allRows('attendance_marks', clubId, 'club_id, athlete_id, day, mark', 'day')).map(AttendanceEntry.fromJson).toList());

  @override
  Future<void> setAttendance(String clubId, List<String> athleteIds, DateTime day, AttendanceMark? mark) => _guard(() async {
        if (athleteIds.isEmpty) return;
        if (mark == null) {
          await _db.from('attendance_marks').delete().inFilter('athlete_id', athleteIds).eq('day', toSqlDate(day));
        } else {
          final now = DateTime.now().toUtc().toIso8601String();
          await _db.from('attendance_marks').upsert([
            for (final id in athleteIds)
              {...AttendanceEntry(clubId: clubId, athleteId: id, day: day, mark: mark).toJson(), 'updated_at': now},
          ], onConflict: 'athlete_id,day');
        }
      });

  @override
  Future<List<DateTime>> offDays(String clubId) => _guard(() async => [
        for (final r in await _allRows('attendance_off_days', clubId, 'day', 'day')) DateTime.parse(r['day'] as String),
      ]);

  @override
  Future<void> setOffDay(String clubId, DateTime day, bool off) => _guard(() async {
        final d = toSqlDate(day);
        if (off) {
          await _db.from('attendance_off_days').upsert({'club_id': clubId, 'day': d}, onConflict: 'club_id,day');
        } else {
          await _db.from('attendance_off_days').delete().eq('club_id', clubId).eq('day', d);
        }
      });

  @override
  Future<List<StudentTerm>> studentTerms(String clubId) => _guard(() async =>
      (await _db.from('student_terms').select().eq('club_id', clubId)).map(StudentTerm.fromJson).toList());

  @override
  Future<void> saveStudentTerm(StudentTerm term) => _guard(() async {
        if (term.isEmpty) {
          await _db.from('student_terms').delete().eq('athlete_id', term.athleteId);
        } else {
          await _db.from('student_terms').upsert(term.toJson(), onConflict: 'athlete_id');
        }
      });

  @override
  Future<List<TuitionRate>> tuitionRates(String clubId) => _guard(() async =>
      (await _db.from('tuition_rates').select().eq('club_id', clubId).order('from_month')).map(TuitionRate.fromJson).toList());

  @override
  Future<void> saveTuitionRate(TuitionRate rate) => _guard(() => _db.from('tuition_rates').upsert({
        ...rate.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'club_id,from_month'));

  @override
  Future<void> deleteTuitionRate(String clubId, DateTime fromMonth) =>
      _guard(() => _db.from('tuition_rates').delete().eq('club_id', clubId).eq('from_month', toSqlDate(monthOf(fromMonth))));

  @override
  Future<List<TuitionPayment>> tuitionPayments(String clubId) => _guard(() async =>
      (await _allRows('tuition_payments', clubId, '*', 'from_month')).map(TuitionPayment.fromJson).toList());

  @override
  Future<void> saveTuitionPayment(TuitionPayment payment) => _guard(() async {
        final row = payment.toJson();
        if (payment.id == null) {
          await _db.from('tuition_payments').insert(row);
        } else {
          await _db.from('tuition_payments').update(row).eq('id', payment.id!);
        }
      });

  @override
  Future<void> addTuitionPayments(List<TuitionPayment> payments) =>
      _guard(() => _db.from('tuition_payments').insert([for (final p in payments) p.toJson()]));

  @override
  Future<void> deleteTuitionPayment(String id) => _guard(() => _db.from('tuition_payments').delete().eq('id', id));

  @override
  Future<PaymentAccount?> clubPaymentAccount(String clubId) => _guard(() async {
        final row = await _db.from('club_payment_accounts').select().eq('club_id', clubId).maybeSingle();
        return row == null ? null : PaymentAccount.fromJson(row);
      });

  @override
  Future<void> saveClubPaymentAccount(String clubId, PaymentAccount a) =>
      _guard(() => _db.from('club_payment_accounts').upsert({...a.toJson()..remove('tournament_id'), 'club_id': clubId}));

  @override
  Future<Map<String, int>> clubExamFees(String clubId) => _guard(() async => {
        for (final r in await _allRows('club_exam_fees', clubId, 'exam_id, amount', 'exam_id')) r['exam_id'] as String: (r['amount'] as num).toInt(),
      });

  @override
  Future<void> saveClubExamFee(String clubId, String examId, int amount) => _guard(() => _db.from('club_exam_fees').upsert({
        'club_id': clubId,
        'exam_id': examId,
        'amount': amount,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'club_id,exam_id'));

  @override
  Future<List<ClubExamPayment>> clubExamPayments(String clubId) => _guard(() async =>
      (await _allRows('club_exam_payments', clubId, '*', 'entry_id')).map(ClubExamPayment.fromJson).toList());

  @override
  Future<void> saveClubExamPayment(ClubExamPayment payment) => _guard(() => _db
      .from('club_exam_payments')
      .upsert({...payment.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}, onConflict: 'entry_id'));

  @override
  Future<void> deleteClubExamPayment(String entryId) =>
      _guard(() => _db.from('club_exam_payments').delete().eq('entry_id', entryId));

  String _randomId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  static String _imageExt(String mimeType) => switch (mimeType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'jpg',
      };

  // ------------------------------------------------------------ weigh-in

  @override
  Future<List<WeighIn>> weighIns(String tournamentId) => _guard(() async {
        final rows = await readAllRows((from, to) =>
            _db.from('weigh_ins').select().eq('tournament_id', tournamentId).order('registration_id').range(from, to));
        return rows.map(WeighIn.fromJson).toList();
      });

  @override
  Future<void> setWeighIn(WeighIn weighIn) =>
      _guard(() => _db.from('weigh_ins').upsert(weighIn.toJson(), onConflict: 'registration_id'));

  @override
  Future<void> clearWeighIn(String registrationId) =>
      _guard(() => _db.from('weigh_ins').delete().eq('registration_id', registrationId));

  @override
  Future<void> moveRegistration(String registrationId, String category) =>
      _guard(() => _db.from('registrations').update({'category': category}).eq('id', registrationId));

  @override
  Future<void> setCategoryMinimums(String tournamentId, int entries, int units) => _guard(() async {
        final rows = await _db
            .from('tournaments')
            .update({'min_category_entries': entries, 'min_category_units': units})
            .eq('id', tournamentId)
            .select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<void> setWeighTolerance(String tournamentId, double? kg, {bool female = false}) => _guard(() async {
        final rows = await _db
            .from('tournaments')
            .update({female ? 'weigh_tolerance_female' : 'weigh_tolerance': female ? kg : (kg ?? 0)})
            .eq('id', tournamentId)
            .select('id');
        if (rows.isEmpty) throw const AppException('Bạn không có quyền thực hiện thao tác này.');
      });

  @override
  Future<SetExportSnapshot?> setExport(String tournamentId) => _guard(() async {
        final row = await _db
            .from('set_exports')
            .select('lines, exported_at')
            .eq('tournament_id', tournamentId)
            .eq('kind', 'athletes')
            .maybeSingle();
        return row == null ? null : SetExportSnapshot.fromJson(row);
      });

  @override
  Future<void> saveSetExport(String tournamentId, List<List<String>> lines) => _guard(() async {
        await _db
            .from('set_exports')
            .upsert({'tournament_id': tournamentId, 'kind': 'athletes', 'lines': lines}, onConflict: 'tournament_id,kind');
      });

  @override
  Future<Map<String, DateTime>> weighInConfirmedAt(String tournamentId) => _guard(() async {
        final rows = await _db.from('weigh_in_confirmations').select('club_id, confirmed_at').eq('tournament_id', tournamentId);
        return {for (final r in rows) r['club_id'] as String: DateTime.parse(r['confirmed_at'] as String).toLocal()};
      });

  @override
  Future<WeighLink?> weighLink(String tournamentId) => _guard(() async {
        final row = await _db.from('weigh_links').select().eq('tournament_id', tournamentId).maybeSingle();
        return row == null ? null : WeighLink.fromJson(row);
      });

  @override
  Future<WeighLink> openWeighLink(String tournamentId, int days) => _guard(() async {
        final row = await _db.rpc('open_weigh_link', params: {'p_tournament': tournamentId, 'p_days': days});
        return WeighLink.fromJson((row as Map).cast<String, dynamic>());
      });

  @override
  Future<void> closeWeighLink(String tournamentId) => _guard(() => _db.from('weigh_links').delete().eq('tournament_id', tournamentId));

  @override
  Future<WeighStation?> weighStation(String token) => _guard(() async {
        final j = await _db.rpc('weigh_station', params: {'p_token': token});
        return j is Map ? WeighStation.fromJson(j.cast<String, dynamic>()) : null;
      });

  @override
  Future<void> saveStationWeight(String token, Registration r, double? kg, WeighResult? result) => _guard(() => _db.rpc('weigh_station_save', params: {
        'p_token': token,
        'p_registration': r.id,
        'p_category': r.category,
        'p_weight': kg,
        'p_result': result?.value,
      }));

  @override
  Future<void> confirmStationUnit(String token, String clubId, String signerName, Uint8List signature, {String? card}) => _guard(() => _db.rpc('weigh_station_confirm',
      params: {'p_token': token, 'p_club': clubId, 'p_signer': signerName.trim(), 'p_signature': base64Encode(signature), 'p_card': card}));

  @override
  Future<List<WeighInConfirmation>> weighInConfirmations(String tournamentId) => _guard(() async {
        final rows = await _db.from('weigh_in_confirmations').select().eq('tournament_id', tournamentId);
        return rows.map(WeighInConfirmation.fromJson).toList();
      });

  @override
  Future<void> saveWeighInConfirmation(WeighInConfirmation c) => _guard(() async {
        // a new confirmation is stamped by the server
        await _db.from('weigh_in_confirmations').delete().eq('tournament_id', c.tournamentId).eq('club_id', c.clubId);
        await _db.from('weigh_in_confirmations').insert(c.toJson());
      });

  @override
  Future<void> deleteWeighInConfirmation(String tournamentId, String clubId) => _guard(
      () => _db.from('weigh_in_confirmations').delete().eq('tournament_id', tournamentId).eq('club_id', clubId));

  // ------------------------------------------------------------ SET seeds

  @override
  Future<List<EntrySeed>> entrySeeds(String tournamentId) => _guard(() async {
        final rows = await readAllRows((from, to) =>
            _db.from('entry_seeds').select().eq('tournament_id', tournamentId).order('registration_id').range(from, to));
        return rows.map(EntrySeed.fromJson).toList();
      });

  @override
  Future<void> setEntrySeeds(List<EntrySeed> seeds, {List<String> clear = const []}) => _guard(() async {
        if (clear.isNotEmpty) await _db.from('entry_seeds').delete().inFilter('registration_id', clear);
        if (seeds.isNotEmpty) {
          await _db.from('entry_seeds').upsert([for (final s in seeds) s.toJson()], onConflict: 'registration_id');
        }
      });
}
