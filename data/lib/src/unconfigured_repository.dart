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
import 'package:data/src/repository.dart';
import 'package:data/src/schedule.dart';
import 'package:data/src/form_wording.dart';
import 'package:data/src/sponsors.dart';
import 'package:data/src/referees.dart';
import 'package:data/src/tournament_report.dart';
import 'package:data/src/tournament_request.dart';
import 'package:data/src/web_payment.dart';
import 'package:data/src/set_changes.dart';
import 'package:data/src/weigh_in.dart';
import 'package:data/src/weigh_station.dart';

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
  Future<List<Map<String, dynamic>>> backupRows(String table) => _fail();
  @override
  Future<ClubAccess> claimClub(String code) => _fail();
  @override
  Future<void> releaseClub() async {}
  @override
  Future<SessionInfo> signIn(String login, String password) => _fail();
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
      _fail();
  @override
  Future<SignupCode> signupCodeInfo(String code) => _fail();
  @override
  Future<SignupCode> headSignupMatch(String fullName, String phone) => _fail();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> changePassword(String password) => _fail();
  @override
  Future<void> sendPasswordReset(String email, String redirectTo) => _fail();
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<void> setTournamentCode(String id, String code, DateTime expiresAt) => _fail();
  @override
  Future<void> revokeTournamentCode(String id) => _fail();
  @override
  Future<String> uploadRegulation(PickedFile file) => _fail();
  @override
  Future<String?> regulationUrl(String path) async => null;
  @override
  Future<void> saveCertificateSetup(String tournamentId, CertificatePrintLayout layout, String? formPath) => _fail();
  @override
  Future<void> setMedalTallyHidden(String tournamentId, bool hidden) => _fail();

  @override
  Future<TournamentSchedule?> tournamentSchedule(String tournamentId) async => null;

  @override
  Future<void> saveTournamentSchedule(TournamentSchedule schedule) => _fail();

  @override
  Future<void> setSchedulePublished(String tournamentId, bool published) => _fail();
  @override
  Future<String> uploadCertificateForm(String tournamentId, PickedFile file) => _fail();
  @override
  Future<List<CertificateFormSetting>> certificateForms() async => const [];
  @override
  Future<void> saveCertificateForm(CertificateFormKind kind, CertificatePrintLayout layout, String? formPath) => _fail();
  @override
  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file) => _fail();
  @override
  Future<int?> certificateSeriesNext(int year) async => null;
  @override
  Future<void> setCertificateSeries(int year, int next) => _fail();

  @override
  Future<List<Referee>> referees() async => const [];
  @override
  Future<void> saveReferee(Referee r) => _fail();
  @override
  Future<void> deleteReferee(String id) => _fail();
  @override
  Future<Map<String, List<TournamentReferee>>> tournamentReferees() async => const {};
  @override
  Future<void> saveTournamentReferees(String tournamentId, List<TournamentReferee> people) => _fail();
  @override
  Future<List<TournamentReport>> tournamentReports() async => const [];
  @override
  Future<void> saveTournamentReport(String tournamentId, ReportContent content, {bool send = false}) => _fail();
  @override
  Future<String> uploadReportPhoto(String tournamentId, PickedFile file) => _fail();
  @override
  Future<Uint8List?> documentBytes(String path) async => null;
  @override
  Future<List<DecisionNumber>> decisionNumbers() async => const [];
  @override
  Future<int?> decisionSeriesNext(int year) async => null;
  @override
  Future<int?> storageUsedBytes() async => null;
  @override
  Future<DecisionNumber> issueDecisionNumber(String kind, String? refId, String title, int year) => _fail();
  @override
  Future<void> setDecisionSeries(int year, int next) => _fail();
  @override
  Future<DecisionNumber> renumberDecision(String id, int number) => _fail();
  @override
  Future<List<TournamentRequest>> tournamentRequests() async => const [];
  @override
  Future<void> saveTournamentRequest(TournamentRequest r) => _fail();
  @override
  Future<void> deleteTournamentRequest(String id) => _fail();
  @override
  Future<TournamentRequest> decideTournamentRequest(String id, {required bool approve, String? reason, DateTime? date}) => _fail();
  @override
  Future<void> linkTournamentRequest(String id, String tournamentId) => _fail();
  @override
  Future<TournamentDecisions> tournamentDecisions(String tournamentId) => _fail();
  @override
  Future<void> saveTournamentDecisions(String tournamentId, TournamentDecisions d) => _fail();
  @override
  Future<Map<String, int>> numberBeltCertificates(List<String> codes, int year) => _fail();
  @override
  Future<void> saveExamRecognition(String examId, String? number, DateTime? date) => _fail();
  @override
  Future<void> saveExamBoard(String examId, List<ExamJudge> judges, String? decisionNo) => _fail();
  @override
  Future<ExamMarkSheet> examMarks(String examId) => _fail();
  @override
  Future<void> saveExamMarks(List<ExamMarks> rows) => _fail();
  @override
  Future<void> submitExamMarks(String examId) => _fail();
  @override
  Future<List<ExamJudgeLink>> examJudgeLinks(String examId) => _fail();
  @override
  Future<List<ExamJudgeLink>> openExamJudgeLinks(String examId, List<String> names, int days, {List<Set<ExamPart>>? parts}) => _fail();

  @override
  Future<ExamJudgeLink> setExamJudgeParts(String token, Set<ExamPart> parts) => _fail();
  @override
  Future<void> closeExamJudgeLinks(String examId) => _fail();
  @override
  Future<Map<String, Map<int, Map<ExamPart, ExamMark>>>> examJudgeMarks(String examId) => _fail();
  @override
  Future<ExamGrouping> examGrouping(String examId) => _fail();
  @override
  Future<void> saveExamGrouping(String examId, ExamGrouping groups) => _fail();
  @override
  Future<ExamJudgeSheet?> examJudgeSheet(String token) => _fail();
  @override
  Future<void> saveExamJudgeMarks(String token, String entryId, Map<ExamPart, ExamMark> marks, {bool? verdict}) => _fail();
  @override
  Future<Map<String, Map<int, bool>>> examJudgeVerdicts(String examId) => _fail();
  @override
  Future<void> reopenExamMarks(String examId) => _fail();
  @override
  Future<List<TournamentResult>> tournamentResults() async => const [];
  @override
  Future<void> saveTournamentResult(TournamentResult result, {String? id}) => _fail();
  @override
  Future<void> deleteTournamentResult(String id) => _fail();
  @override
  Future<int> publishTournamentResults(String tournamentId) => _fail();
  @override
  Future<int> unpublishTournamentResults(String tournamentId) => _fail();
  @override
  Future<Map<String, DateTime>> certificatePrints(String tournamentId) => _fail();
  @override
  Future<void> markCertificatesPrinted(String tournamentId, Iterable<String> keys) => _fail();
  @override
  Future<void> unmarkCertificatesPrinted(String tournamentId, Iterable<String> keys) => _fail();
  @override
  Future<List<BracketInfo>> bracketInfos() async => const [];
  @override
  Future<List<TournamentBracket>> tournamentBrackets(String tournamentId) async => const [];
  @override
  Future<String> drawBracket(String tournamentId, String category, BracketMode mode) => _fail();
  @override
  Future<void> arrangeBracket(String bracketId, List<int?>? slots) => _fail();
  @override
  Future<String> importSetBracket(String tournamentId, String category, List<String?> registrationIds) => _fail();
  @override
  Future<void> setBracketBout(String bracketId, String bout, BoutResult? result) => _fail();
  @override
  Future<void> setBracketMode(String bracketId, BracketMode mode) => _fail();
  @override
  Future<void> deleteBracket(String bracketId) => _fail();
  @override
  Future<void> setBracketsPublished(String tournamentId, bool published) => _fail();

  @override
  Future<List<int>> syncBracketPodium(String bracketId, Map<int, int> places, {bool force = false}) => _fail();

  @override
  Future<List<MatAccount>> matAccounts(String tournamentId) => _fail();

  @override
  Future<String> createMatAccount(String tournamentId, int mat, String password) => _fail();

  @override
  Future<void> resetMatAccountPassword(String userId, String password) => _fail();

  @override
  Future<void> removeMatAccount(String userId) => _fail();
  @override
  Future<void> resetPassword(String userId, String password) => _fail();
  @override
  Future<List<BoardMember>> boardMembers() async => const [];
  @override
  Future<void> saveBoardMember(BoardMember member) => _fail();
  @override
  Future<void> deleteBoardMember(String id) => _fail();
  @override
  Future<List<MemberSearchResult>> searchMembers(String query) => _fail();
  @override
  Future<List<TournamentAthlete>> searchTournamentAthletes(String query) => _fail();
  @override
  Future<ExamStats> examStats(String examId) => _fail();
  @override
  Future<int> publishExamResults(String examId) => _fail();
  @override
  Future<int> unpublishExamResults(String examId) => _fail();
  @override
  Future<List<Certificate>> certificates() async => const [];
  @override
  Future<Certificate?> verifyCertificate(String code) => _fail();
  @override
  Future<CardCheck?> verifyCard(String code) => _fail();
  @override
  Future<List<FeeConfirmation>> feeConfirmations() async => const [];
  @override
  Future<void> confirmFee(FeeConfirmation confirmation) => _fail();
  @override
  Future<void> cancelFee(FeeKind kind, String eventId, String clubId) => _fail();
  @override
  Future<void> saveExamEntryFee(String examId, int fee) => _fail();

  @override
  Future<void> setExamJudgeLinksAllowed(String examId, bool allowed) => _fail();
  @override
  Future<List<PaymentAccount>> paymentAccounts() async => const [];
  @override
  Future<void> savePaymentAccount(PaymentAccount account) => _fail();
  @override
  Future<List<FinanceEntry>> financeEntries() async => const [];
  @override
  Future<void> saveFinanceEntry(FinanceEntry entry) => _fail();
  @override
  Future<void> deleteFinanceEntry(String id) => _fail();
  @override
  Future<void> saveFederationImage(FederationImage which, String? path) => _fail();
  @override
  Future<void> saveZaloBusiness(String? number) => _fail();
  @override
  Future<void> saveGateBackground(String? key) => _fail();
  @override
  Future<void> saveExamPhotos(bool allowed) => _fail();

  @override
  Future<void> saveFederationColor(FederationColor which, String? hex) => _fail();
  @override
  Future<void> saveHomeSlogan(HomeSlogan? slogan) => _fail();
  @override
  Future<void> saveHeroPhotos(List<String> paths, {required bool autoplay}) => _fail();
  @override
  Future<void> saveHomeClip(String? path) => _fail();
  @override
  Future<List<HeadClub>> myHeadClubs() async => const [];
  @override
  Future<void> requestHeadClub(String name, String? decisionPath, {String? commune}) => _fail();
  @override
  Future<String?> setHeadClubDecision(String linkId, String decisionPath) => _fail();
  @override
  Future<String?> removeHeadClub(String linkId) => _fail();
  @override
  Future<void> switchHeadClub(String clubId) => _fail();
  @override
  Future<List<HeadClub>> headClubRequests() async => const [];
  @override
  Future<void> reviewHeadClub(String linkId, {required bool approve, String? clubId, String? name, String? note}) => _fail();
  @override
  Future<void> confirmHeadDecision(String linkId, {required bool confirm, String? note}) => _fail();
  @override
  Future<AccountProfile?> myProfile() async => null;
  @override
  Future<String> uploadProfileFile(PickedFile file) => _fail();

  @override
  Future<Uint8List?> mySignature() => _fail();

  @override
  Future<void> saveMySignature(Uint8List png) => _fail();

  @override
  Future<void> deleteMySignature() => _fail();
  @override
  Future<List<String>> saveMyProfile(AccountProfile profile) => _fail();
  @override
  Future<ProfileDraft?> myProfileDraft() async => null;
  @override
  Future<ProfileDraft> saveMyProfileDraft(AccountProfile draft) => _fail();
  @override
  Future<void> deleteMyProfileDraft() async {}
  @override
  Future<List<ClubPerson>> clubPeople() async => const [];
  @override
  Future<void> reviewProfile(String userId, {required bool approve, String? note}) => _fail();
  @override
  Future<List<HeadPaperCopy>> headPaperCopies() async => const [];
  @override
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file) => _fail();
  @override
  Future<List<String>> saveHeadPaperCopy(HeadPaperCopy copy) => _fail();
  @override
  Future<List<HeadInvite>> headInvites() async => const [];
  @override
  Future<String> uploadHeadInviteFile(PickedFile file) => _fail();
  @override
  Future<HeadInviteSaved> saveHeadInvite({
    String? id,
    required String fullName,
    required String phone,
    Map<ProfileFile, String> files = const {},
    String? note,
  }) =>
      _fail();
  @override
  Future<void> deleteHeadInvite(String id) => _fail();
  @override
  Future<List<ClubPerson>> myClubStaff() async => const [];
  @override
  Future<void> createClubStaff({
    required String clubId,
    required MemberPosition position,
    required String username,
    required String password,
    required String fullName,
    required String phone,
  }) =>
      _fail();
  @override
  Future<void> resetClubStaffPassword(String userId, String password) => _fail();
  @override
  Future<void> removeClubStaff(String userId) => _fail();
  @override
  Future<String> uploadBoardFile(PickedFile file) => _fail();
  @override
  Future<void> removeDocumentFiles(List<String> paths) async {}
  @override
  Future<List<LegalDocument>> legalDocuments() async => const [];
  @override
  Future<void> saveLegalDocument(LegalDocument doc) => _fail();
  @override
  Future<void> deleteLegalDocument(LegalDocument doc) => _fail();
  @override
  Future<String> uploadLegalFile(PickedFile file) => _fail();
  @override
  Future<List<GuideVideo>> guideVideos() async => const [];
  @override
  Future<void> saveGuideVideo(GuideVideo video) => _fail();
  @override
  Future<void> deleteGuideVideo(GuideVideo video) => _fail();
  @override
  Future<FormWording> formWording() async => const FormWording();
  @override
  Future<void> saveFormWording(Map<FormPassage, String?> changes) => _fail();
  @override
  Future<List<Sponsor>> sponsors() async => const [];
  @override
  Future<void> saveSponsor(Sponsor sponsor) => _fail();
  @override
  Future<void> deleteSponsor(String id) => _fail();
  @override
  Future<String> uploadGuideVideo(PickedFile file) => _fail();
  @override
  Future<void> removeGuideVideoFiles(List<String> paths) async {}
  @override
  String guideVideoUrl(String path) => '';
  @override
  Future<List<AppNotification>> notifications() async => const [];
  @override
  Future<void> markNotificationsRead(List<int> ids) async {}
  @override
  Future<void> hideNotifications(List<int> ids) async {}
  @override
  Future<int> sendNotice(String title, String body, {List<String>? clubIds}) => _fail();
  @override
  Future<List<AuditEntry>> auditLog({int limit = 500}) => _fail();
  @override
  Future<OverviewStats> overviewStats() => _fail();
  @override
  Future<TournamentStats> tournamentStats(String tournamentId) => _fail();
  @override
  Future<List<Club>> clubs() => _fail();
  @override
  Future<Club> createClub(String name) => _fail();
  @override
  Future<String> createTournamentUnit(String tournamentId, String name) => _fail();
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
  Future<void> saveTournament(Tournament tournament, {Map<String, String> renames = const {}}) => _fail();
  @override
  Future<void> deleteTournament(String id) => _fail();
  @override
  Future<Map<String, TournamentAccessLevel>> myTournamentGrants() async => const {};
  @override
  Future<List<TournamentAccess>> tournamentAccessList(String tournamentId) async => const [];
  @override
  Future<void> setTournamentAccess(String tournamentId, String userId, TournamentAccessLevel? level) => _fail();
  @override
  Future<List<Registration>> registrations({String? clubId}) => _fail();
  @override
  Future<void> saveRegistration(Registration registration) => _fail();
  @override
  Future<void> deleteRegistration(Registration registration) => _fail();
  @override
  Future<List<AthleteLoan>> athleteLoans({String? tournamentId}) => _fail();
  @override
  Future<void> requestAthleteLoan({required String tournamentId, required String athleteId, String? toClubId, String? note}) =>
      _fail();
  @override
  Future<void> decideAthleteLoan(String loanId, {required bool approve}) => _fail();
  @override
  Future<void> cancelAthleteLoan(String loanId) => _fail();
  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) => _fail();
  @override
  Future<void> removeImages(List<String> paths) async {}

  @override
  Future<Uint8List?> athleteImageBytes(String path) async => null;

  @override
  Future<List<GuestFile>> guestUnitFiles(String tournamentId) async => const [];

  @override
  Future<int> deleteGuestUnitFiles(List<String> paths) => _fail();

  @override
  Future<void> setAthletePortrait(String athleteId, String path) => _fail();

  @override
  Future<void> setAthleteBirthDate(String athleteId, DateTime date) => _fail();

  @override
  Future<void> putAthleteFile(String path, Uint8List bytes, String mimeType) => _fail();
  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {};
  @override
  Future<List<StaffMember>> staff() => _fail();
  @override
  Future<void> createStaff(String login, String password, StaffRole role, {String? zalo, String? tournamentId}) =>
      _fail();
  @override
  Future<void> updateStaff(String userId, {required String? zalo, required String? tournamentId}) => _fail();
  @override
  Future<void> setStaffRole(String userId, StaffRole role) => _fail();
  @override
  Future<void> removeStaff(String userId) => _fail();
  @override
  Future<List<Coach>> coaches() => _fail();
  @override
  Future<void> updateCoach(
    String userId, {
    bool? active,
    String? clubId,
    String? fullName,
    String? phone,
    MemberPosition? position,
  }) =>
      _fail();
  @override
  Future<void> removeCoach(String userId) => _fail();
  @override
  Future<List<Coach>> tournamentAccounts(String tournamentId) async => const [];
  @override
  Future<void> setTournamentAccountActive(String userId, bool active) => _fail();
  @override
  Future<void> removeTournamentAccount(String userId) => _fail();
  @override
  Future<List<TournamentUnit>> tournamentUnits() async => const [];
  @override
  Future<String> setTournamentUnitName(String tournamentId, String clubId, String? name) => _fail();
  @override
  Future<String> uploadOfficialFile(String clubId, PickedFile file) => _fail();
  @override
  Future<List<Post>> posts() async => const [];
  @override
  Future<void> savePost(Post post) => _fail();
  @override
  Future<void> deletePost(Post post) => _fail();
  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) => _fail();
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
  Future<String?> setClubLogo(String clubId, String? path) => _fail();

  @override
  Future<String?> setClubBackground(String clubId, String? path) => _fail();
  @override
  Future<void> removePublicImages(List<String> paths) async {}
  @override
  Future<FederationInfo> federationInfo() async => FederationInfo.empty;
  @override
  Future<void> saveFederationInfo(FederationInfo info) => _fail();
  @override
  Future<DateTime?> clubVipUntil(String clubId) async => null;
  @override
  Future<List<ClubVip>> clubVips() async => const [];
  @override
  Future<VipPlan?> clubVipPlan(String clubId) async => null;
  @override
  Future<DateTime?> setClubVip(String userId, int months, {VipPlan plan = VipPlan.basic}) => _fail();
  @override
  Future<PaymentAccount?> webPaymentAccount() => _fail();

  @override
  Future<void> saveWebPaymentAccount(PaymentAccount account) => _fail();

  @override
  Future<WebPrices> webPrices() => _fail();

  @override
  Future<void> saveWebPrices(WebPrices prices) => _fail();

  @override
  Future<List<WebPayment>> webPayments() => _fail();

  @override
  Future<void> sendWebPayment(WebPaymentKind kind, {required String clubId, required PickedFile bill, required int amount, VipPlan? plan, int? months, String? requestId}) => _fail();

  @override
  Future<void> recordWebPayment(WebPaymentKind kind, {required int amount, String? userId, VipPlan? plan, int? months, String? requestId, String? note}) => _fail();

  @override
  Future<void> decideWebPayment(String id, {required bool confirm, String? reason}) => _fail();

  @override
  Future<Uint8List> webBillBytes(String path) => _fail();

  @override
  Future<ClubPhotoBox> clubPhotos(String clubId) => _fail();
  @override
  Future<void> uploadClubPhoto(String clubId, {required PickedFile photo, required PickedFile thumb}) => _fail();
  @override
  Future<int> deleteClubPhotos(List<String> paths) => _fail();
  @override
  Future<Map<String, String>> clubPhotoUrls(List<String> paths) => _fail();
  @override
  Future<Uint8List> clubPhotoBytes(String path) => _fail();
  @override
  Future<List<AttendanceEntry>> attendance(String clubId) => _fail();
  @override
  Future<void> setAttendance(String clubId, List<String> athleteIds, DateTime day, AttendanceMark? mark) => _fail();
  @override
  Future<List<DateTime>> offDays(String clubId) => _fail();
  @override
  Future<void> setOffDay(String clubId, DateTime day, bool off) => _fail();
  @override
  Future<List<StudentTerm>> studentTerms(String clubId) => _fail();
  @override
  Future<void> saveStudentTerm(StudentTerm term) => _fail();
  @override
  Future<List<TuitionRate>> tuitionRates(String clubId) => _fail();
  @override
  Future<void> saveTuitionRate(TuitionRate rate) => _fail();
  @override
  Future<void> deleteTuitionRate(String clubId, DateTime fromMonth) => _fail();
  @override
  Future<List<TuitionPayment>> tuitionPayments(String clubId) => _fail();
  @override
  Future<void> saveTuitionPayment(TuitionPayment payment) => _fail();
  @override
  Future<void> addTuitionPayments(List<TuitionPayment> payments) => _fail();
  @override
  Future<void> deleteTuitionPayment(String id) => _fail();
  @override
  Future<PaymentAccount?> clubPaymentAccount(String clubId) => _fail();
  @override
  Future<void> saveClubPaymentAccount(String clubId, PaymentAccount account) => _fail();
  @override
  Future<Map<String, int>> clubExamFees(String clubId) => _fail();
  @override
  Future<void> saveClubExamFee(String clubId, String examId, int amount) => _fail();
  @override
  Future<List<ClubExamPayment>> clubExamPayments(String clubId) => _fail();
  @override
  Future<void> saveClubExamPayment(ClubExamPayment payment) => _fail();
  @override
  Future<void> deleteClubExamPayment(String entryId) => _fail();

  @override
  Future<List<WeighIn>> weighIns(String tournamentId) => _fail();
  @override
  Future<void> setWeighIn(WeighIn weighIn) => _fail();
  @override
  Future<void> clearWeighIn(String registrationId) => _fail();
  @override
  Future<void> setWeighTolerance(String tournamentId, double? kg, {bool female = false}) => _fail();
  @override
  Future<SetExportSnapshot?> setExport(String tournamentId) => _fail();
  @override
  Future<void> saveSetExport(String tournamentId, List<List<String>> lines) => _fail();
  @override
  Future<Map<String, DateTime>> weighInConfirmedAt(String tournamentId) => _fail();
  @override
  Future<WeighLink?> weighLink(String tournamentId) => _fail();
  @override
  Future<WeighLink> openWeighLink(String tournamentId, int days) => _fail();
  @override
  Future<void> closeWeighLink(String tournamentId) => _fail();
  @override
  Future<WeighStation?> weighStation(String token) => _fail();
  @override
  Future<void> saveStationWeight(String token, Registration r, double? kg, WeighResult? result) => _fail();
  @override
  Future<void> confirmStationUnit(String token, String clubId, String signerName, Uint8List signature, {String? card}) => _fail();
  @override
  Future<List<WeighInConfirmation>> weighInConfirmations(String tournamentId) => _fail();
  @override
  Future<void> saveWeighInConfirmation(WeighInConfirmation c) => _fail();
  @override
  Future<void> deleteWeighInConfirmation(String tournamentId, String clubId) => _fail();
  @override
  Future<void> moveRegistration(String registrationId, String category) => _fail();
  @override
  Future<void> setCategoryMinimums(String tournamentId, int entries, int units) => _fail();

  @override
  Future<List<EntrySeed>> entrySeeds(String tournamentId) => _fail();
  @override
  Future<void> setEntrySeeds(List<EntrySeed> seeds, {List<String> clear = const []}) => _fail();
}
