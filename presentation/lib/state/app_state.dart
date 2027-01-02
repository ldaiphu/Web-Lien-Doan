import 'dart:async';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/page_history.dart';
import 'package:presentation/utils/activity_store.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/local_store.dart';
import 'package:ui_kit/ui_kit.dart' show UIColor;

/// Pages reachable from the sidebar.
enum AppPage { home, overview, athletes, tournaments, exams, documents, contact, admin }

/// Image chosen in a form, not uploaded yet.
class PickedImage {
  final Uint8List bytes;
  final String mimeType;
  const PickedImage(this.bytes, this.mimeType);

  /// This picture no larger than [kind] needs (`fitPicture`), or itself when it already is or
  /// cannot be read.
  PickedImage fitted(PictureKind kind) {
    final f = fitPicture(bytes, kind);
    return f == null ? this : PickedImage(f.bytes, f.mimeType);
  }
}

/// Single app-wide state: session, cached lists and every mutation.
class AppState extends ChangeNotifier {
  final LienDoanRepository repo;

  /// How often a signed-in account asks for new notifications; one that came in reloads the data.
  static const newsInterval = Duration(seconds: 20);

  /// How often live statistics are refreshed; null disables all polling (tests).
  final Duration? pollInterval;

  /// A signed-in account is signed out after this long without a click, tap, scroll or key press
  /// in any tab (brief "điều chỉnh lần 5"); null turns it off (tests).
  final Duration? idleLimit;

  /// The clock the idle sign-out reads (tests move it by hand).
  final DateTime Function() clock;

  AppState(this.repo, {this.pollInterval, this.idleLimit, DateTime Function()? clock, HistoryBackend? history})
      : clock = clock ?? DateTime.now,
        history = PageHistory(history);

  /// The pages in the browser history: back and forward buttons, "Quay lại", the page a link names.
  final PageHistory history;

  /// The warning before the automatic sign-out starts this long before it.
  static const idleWarning = Duration(minutes: 1);

  /// Seconds left before the automatic sign-out while the warning shows, else null. A notifier of
  /// its own, so the countdown repaints only the warning.
  final idleCountdown = ValueNotifier<int?>(null);
  DateTime? _lastActivity;
  DateTime? _storedActivity;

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
  List<TournamentResult> results = [];

  /// Drawn categories of every tournament, without entrants and bouts (public).
  List<BracketInfo> bracketInfos = [];

  /// Brackets read so far, by tournament id ([loadBrackets]).
  Map<String, List<TournamentBracket>> brackets = {};
  List<BoardMember> board = [];

  /// "Hồ sơ pháp lý" on the overview page (public).
  List<LegalDocument> legalDocuments = [];

  /// "Tài liệu hướng dẫn sử dụng website" (PDF documents and videos) on the overview page (public; masters keep them).
  List<GuideVideo> guideVideos = [];

  /// Sponsors' banners: every one for masters, those shown today for everyone else.
  List<Sponsor> sponsors = [];

  /// Section the page just opened should scroll to (see [openSection]); taken once by that section.
  String? scrollTarget;
  List<Club> clubs = [];
  List<Athlete> athletes = [];
  List<Registration> registrations = [];

  /// Athlete loans the user may see (both clubs, the tournament's staff).
  List<AthleteLoan> athleteLoans = [];

  /// "Tên đơn vị tham gia" per tournament, keyed by `tournamentId|clubId` ([TournamentUnit.key]).
  Map<String, String> tournamentUnits = {};
  List<BeltExamEntry> examEntries = [];
  List<Achievement> achievements = [];
  List<ClubDocument> documents = [];
  List<Coach> coaches = [];
  List<StaffMember> staffMembers = [];
  List<Certificate> certificates = [];
  List<AppNotification> notifications = [];

  /// Fees the federation confirmed (tournament fees per club, belt-exam fees per club).
  List<FeeConfirmation> feeConfirmations = [];

  /// Receiving bank accounts by tournament id; null = the office's, for belt exams.
  Map<String?, PaymentAccount> paymentAccounts = {};

  /// The office's income and expense book.
  List<FinanceEntry> financeEntries = [];

  /// Clubs' requests to hold a tournament (a club sees its own), and the book of decision numbers.
  List<TournamentRequest> tournamentRequests = [];
  List<DecisionNumber> decisionNumbers = [];

  /// The organisers' reports to the federation this account may read.
  List<TournamentReport> tournamentReports = [];

  /// The federation's referees, and those of each tournament (staff who run tournaments).
  /// The site's papers as the federation's office worded them.
  FormWording formWording = const FormWording();
  List<Referee> referees = [];
  Map<String, List<TournamentReferee>> tournamentReferees = {};

  /// Clubs of a Trưởng CLB account (it works on one of them at a time).
  List<HeadClub> headClubs = [];

  /// Clubs of every Trưởng CLB account: masters and the accountant review typed-in clubs,
  /// the president views them.
  List<HeadClub> headClubRequests = [];

  /// The own profile of a club account (Trưởng CLB, HLV, trợ giảng); null: not filled in yet.
  AccountProfile? myProfile;

  /// Whether [myProfile] was read (the profile page is asked for only then).
  bool myProfileLoaded = false;

  /// The own profile kept with "Lưu tạm" and not sent yet (only when newer than [myProfile]).
  ProfileDraft? myProfileDraft;

  /// Every full club account with its profile (staff from kế toán up, the president).
  List<ClubPerson> clubPeople = [];

  /// The federation's own copy of each Trưởng CLB's papers, by account (same viewers).
  Map<String, HeadPaperCopy> headPaperCopies = {};

  /// Personal Trưởng CLB codes the federation issued.
  List<HeadInvite> headInvites = [];

  /// HLV / trợ giảng accounts of the clubs a Trưởng CLB heads.
  List<ClubPerson> myClubStaff = [];

  /// End of the VIP period of the club a club account works on (null: not VIP).
  DateTime? clubVipUntil;

  /// Plan of that VIP (null: not VIP).
  VipPlan? clubVipPlan;

  /// The club has photos left in "Kho ảnh" (only looked up when its plan has no album).
  bool clubHasPhotos = false;

  /// VIP of Trưởng CLB accounts by user id (masters).
  Map<String, ClubVip> clubVips = {};

  /// Where clubs pay VIP plans and the website fee of tournaments; null while no master entered it.
  PaymentAccount? webPaymentAccount;

  /// What VIP plans and tournaments on the website cost.
  WebPrices webPrices = WebPrices.standard;

  /// Bills and sales of VIP plans and website fees, newest first: the own club's, or all for masters.
  List<WebPayment> webPayments = [];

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

  /// Set when the page was opened from a password reset email: the shell asks for a new password.
  bool recoveringPassword = false;

  /// Increases on every poll; live statistics widgets reload when it changes.
  int pollTick = 0;
  Timer? _poll, _newsPoll;

  /// The latest notification the loaded data already covers; null before the first load.
  int? _lastNews;
  bool _checkingNews = false;

  /// Counts the reloads: one in the background gives way to any started after it.
  int _refreshes = 0;

  /// The admin tab shown ([adminTabSlug]; null: the first), part of the page's address, so a
  /// reload, a bookmark and the browser's back button open the same tab.
  String? adminTab;
  StreamSubscription<void>? _recovery;

  void openExam(String id) {
    focusExamId = id;
    go(AppPage.exams);
  }

  // ------------------------------------------------------------ roles

  /// Federation account of any role.
  bool get isStaff => session.role == SessionRole.staff;
  StaffRole? get staffRole => session.staffRole;
  bool get isMaster => staffRole == StaffRole.master;

  /// Chủ tịch liên đoàn: sees and downloads everything, edits nothing.
  bool get isPresident => staffRole == StaffRole.president;
  bool _role(Set<StaffRole> roles) => isMaster || roles.contains(staffRole);
  bool _view(Set<StaffRole> roles) => isPresident || _role(roles);

  /// Clubs, codes, club accounts and staff accounts.
  bool get canManageClubs => isMaster;

  /// Masters and the thư ký giải: every right on "Giải đấu", fees and grants included (SQL cap
  /// tournaments). Other staff reach a tournament only through [tournamentGrants].
  bool get canManageTournaments => _role({StaffRole.tournamentSecretary});

  /// The one tournament a thư ký giải works on (null: every tournament).
  String? get staffTournamentId => isMaster ? null : session.staffTournamentId;

  /// Tournaments a master or the thư ký giải granted this staff account (SQL
  /// tournament_staff_access).
  Map<String, TournamentAccessLevel> tournamentGrants = {};

  /// Masters and the thư ký giải of [tournamentId] (a bound one: only theirs): settings, entries,
  /// results, fees and grants (SQL tournament_owner).
  bool ownsTournament(String? tournamentId) =>
      canManageTournaments && (staffTournamentId == null || staffTournamentId == tournamentId);

  /// May change [tournamentId]: its settings (not the fees), entries and results.
  bool canManageTournament(String? tournamentId) =>
      ownsTournament(tournamentId) || tournamentGrants[tournamentId] == TournamentAccessLevel.edit;

  /// Staff who see [tournamentId]'s registrations, cards and signed lists.
  bool canViewTournament(String? tournamentId) => ownsTournament(tournamentId) || tournamentGrants.containsKey(tournamentId);

  /// Any tournament on the admin "Giải đấu" tab.
  bool get hasTournamentAccess => canManageTournaments || tournamentGrants.isNotEmpty;

  /// Gives other staff accounts access to [tournamentId].
  bool canGrantTournament(String? tournamentId) => ownsTournament(tournamentId);

  /// May create or delete tournaments (not a secretary bound to one tournament).
  bool get canCreateTournaments => canManageTournaments && staffTournamentId == null;

  /// Tổng thư ký and masters keep the legal documents.
  bool get canManageLegalDocuments => _role({StaffRole.generalSecretary});

  /// Only masters upload the guide videos (SQL has_cap('guide_videos') gives an unlisted cap to masters only).
  bool get canManageGuideVideos => isMaster;

  /// Masters, tổng thư ký and kế toán keep the executive board on "Tổng quan" (SQL cap board).
  bool get canManageBoard => _role({StaffRole.generalSecretary, StaffRole.accountant});

  /// The whole board profile (residence, background, qualification and its files): the
  /// keepers, and the chủ tịch who only views (SQL cap view_board).
  bool get canSeeBoardDetails => _view({StaffRole.generalSecretary, StaffRole.accountant});

  /// Download the board list with chosen fields: the keepers only (the user's choice).
  bool get canExportBoard => canManageBoard;
  bool get canManageExams => _role({StaffRole.accountant});

  /// Masters and the office decide clubs' tournament requests and give decision numbers; the
  /// office's viewers read them, and the thư ký giải reads the requests to create the tournament.
  bool get canDecideTournamentRequests => canManageExams;
  bool get canViewTournamentRequests => canViewExams || canManageTournaments;
  bool get canViewDecisionBook => canViewExams;

  /// Masters and the office keep the federation's list of referees; whoever runs a tournament reads it.
  bool get canManageReferees => canManageExams;
  bool get canViewReferees =>
      canManageReferees || canManageTournaments || tournamentGrants.values.contains(TournamentAccessLevel.edit);

  /// A full account of a federation club asks to hold a tournament.
  bool get canRequestTournament => clubFullAccess && activeClubId != null && !isGuestClub(activeClubId);
  bool get canManageNews => _role({StaffRole.media});
  bool get canEditAchievements => _role({StaffRole.tournamentSecretary});
  bool get canExport => _view({StaffRole.accountant, StaffRole.generalSecretary});

  /// Tournament fees (the fee settings, each club's fees and their confirmation, which makes the
  /// card QR codes valid): masters and the tournament's thư ký giải only.
  /// The federation's office controls them too (SQL office_controls_fees), without setting the amounts.
  bool canConfirmFeesOf(String? tournamentId) =>
      ownsTournament(tournamentId) || (canConfirmExamFees && !isClubTournament(tournamentId));

  /// A tournament a club holds, made from its approved request: its fees are not the office's.
  bool isClubTournament(String? tournamentId) =>
      tournamentId != null && tournamentRequests.any((r) => r.approved && r.tournamentId == tournamentId);

  /// Sees the "Giải đấu" admin tab for the fees alone: no entries, cards or results.
  bool onlyFeesOf(String? tournamentId) => canConfirmFeesOf(tournamentId) && !canViewTournament(tournamentId);

  /// Fees on the "Giải đấu" page: a club sees its own, staff only as [canConfirmFeesOf].
  bool canSeeTournamentFees(String? tournamentId) => isClub || canConfirmFeesOf(tournamentId);

  /// Kế toán confirms a club's belt-exam fees (belt certificate QR codes become valid).
  bool get canConfirmExamFees => _role({StaffRole.accountant});

  /// The bank account of [tournamentId], or the office's for belt exams (SQL can_edit_payment_account).
  bool canEditPaymentAccount(String? tournamentId) => tournamentId == null ? canConfirmExamFees : canConfirmFeesOf(tournamentId);

  /// Income and expenses: the kế toán and masters keep them, the chủ tịch reads (SQL can_view_finance).
  bool get canManageFinance => _role({StaffRole.accountant});
  bool get canViewFinance => _view({StaffRole.accountant});

  /// Club accounts and staff accounts lists (read-only for the president).
  bool get canViewAccounts => isMaster || isPresident;

  /// Masters and the accountant verify Trưởng CLB profiles, their clubs and founding decisions,
  /// and issue the personal Trưởng CLB codes (SQL cap club_heads).
  bool get canReviewHeadClubs => _role({StaffRole.accountant});
  bool get canViewHeadClubs => canViewClubPeople;
  bool get canManageHeadInvites => canReviewHeadClubs;
  bool get canViewHeadInvites => canReviewHeadClubs || isPresident;
  int get pendingHeadClubs =>
      headClubRequests.where((h) => h.pending || (h.approved && h.decisionPath != null && !h.decisionConfirmed)).length +
      clubPeople.where((p) => p.profileState == ProfileState.pending).length;

  /// Trưởng CLB, their clubs, HLV and trợ giảng with their profiles: masters, kế toán, tổng thư
  /// ký and the president (SQL caps club_heads / view_head_records / view_accounts).
  bool get canViewClubPeople => _view({StaffRole.accountant, StaffRole.generalSecretary});

  /// The federation's own copy of the Trưởng CLB papers, to compare with what each person sent:
  /// kept by masters, the kế toán and the tổng thư ký, viewed by the president (SQL caps
  /// head_records / view_head_records).
  bool get canEditHeadPaperCopies => _role({StaffRole.accountant, StaffRole.generalSecretary});

  /// The electronic copy of a belt certificate, and of a Thủ khoa's certificate of merit: kế toán
  /// and above only (masters, kế toán, tổng thư ký, the chủ tịch), so clubs get no ready-made
  /// picture of a certificate to alter (the user's choice). They check a certificate by its QR page.
  bool get canDownloadECertificates => _view({StaffRole.accountant, StaffRole.generalSecretary});

  /// Bulk card export of a tournament.
  bool canExportCards(String? tournamentId) => canViewTournament(tournamentId);

  /// Read-only access to every club's member profiles (not a secretary bound to one tournament).
  bool get canViewProfiles =>
      _view({StaffRole.board, StaffRole.generalSecretary, StaffRole.accountant, StaffRole.tournamentSecretary}) &&
      staffTournamentId == null;
  bool get canViewExams => _view({StaffRole.accountant, StaffRole.generalSecretary});
  bool get canViewDocuments =>
      _view({StaffRole.generalSecretary, StaffRole.accountant, StaffRole.tournamentSecretary}) && staffTournamentId == null;

  /// Ban chấp hành: profiles and overview, plus live statistics of tournaments and exams.
  bool get isBoard => staffRole == StaffRole.board;

  /// Any management tab in "Quản trị viên".
  bool get hasAdminPage =>
      canManageClubs ||
      hasTournamentAccess ||
      canManageExams ||
      canManageNews ||
      canExport ||
      canViewClubPeople;

  /// Masters delete any file. Files sent to the federation are deleted only by the club
  /// that sent them; staff who manage exams / tournaments delete the federation's own files.
  bool canDeleteDocument(ClubDocument d) {
    if (isMaster) return true;
    if (d.toFederation) return isClub && d.clubId == session.club?.clubId;
    if (!isStaff) return false;
    return switch (d.kind) {
      DocumentKind.examApplication || DocumentKind.examPlan || DocumentKind.examResult || DocumentKind.examDecision =>
        canManageExams,
      DocumentKind.tournamentList => canManageTournaments,
      DocumentKind.other => false,
    };
  }

  /// Whether the federation confirmed [clubId]'s fees for [eventId].
  bool feeConfirmed(FeeKind kind, String? eventId, String? clubId) =>
      feeConfirmations.any((f) => f.kind == kind && f.eventId == eventId && f.clubId == clubId);

  FeeConfirmation? feeConfirmation(FeeKind kind, String? eventId, String? clubId) {
    for (final f in feeConfirmations) {
      if (f.kind == kind && f.eventId == eventId && f.clubId == clubId) return f;
    }
    return null;
  }

  /// Coach account or access-code session acting for one club.
  bool get isClub => session.role == SessionRole.club;
  bool get isCoach => isClub && session.club?.coachName != null;

  /// Club account with the full club code (a tournament code only opens "Giải đấu").
  bool get clubFullAccess => isClub && (session.club?.fullAccess ?? false);
  bool get isTournamentOnly => isClub && !clubFullAccess && !isClubless;

  /// Trưởng CLB account whose first club is not verified yet: it only sees its profile page.
  bool get isClubless => isClub && session.clubless;

  /// Trưởng CLB account: may head several clubs and switch between the approved ones.
  bool get isClubHead => isCoach && clubFullAccess && session.club?.position == MemberPosition.clubHead;
  bool get isHeadAccount => isClubHead || isClubless;

  /// Full club accounts keep a profile of their own (HLV / trợ giảng like the board, the Trưởng
  /// CLB also with the papers the federation checks).
  bool get keepsOwnProfile => isClubless || (isCoach && clubFullAccess);

  /// The profile page replaces every page: an account without a club, or one that has not
  /// filled its profile in (only once the profile was read, so a failed read never locks it).
  bool get profileGate => isClubless || (keepsOwnProfile && myProfileLoaded && myProfile == null);

  /// Approved clubs of a Trưởng CLB account, the current one first.
  List<HeadClub> get approvedHeadClubs => [for (final h in headClubs) if (h.approved && h.clubId != null) h];
  bool get hasDataAccess => isStaff || isClub;

  /// A "Thư ký sàn" account: it sees only the brackets of its mat ([matCategories]).
  bool get isMat => session.role == SessionRole.mat;

  /// The categories "Lịch thi đấu" puts on the mat account's mat, in their order there.
  List<String> get matCategories {
    final slots = [
      for (final s in scheduleOf(session.matTournamentId)?.slots ?? const <ScheduleSlot>[])
        if (s.mat == session.mat) s,
    ]..sort((a, b) => a.order.compareTo(b.order));
    return [for (final s in slots) s.category];
  }

  /// May record the bouts of [tournamentId]'s brackets: its managers, and its mat accounts (the
  /// server allows each only its mat's categories, until the results go into profiles).
  bool canScoreBrackets(String? tournamentId) => canManageTournament(tournamentId) || (isMat && session.matTournamentId == tournamentId);

  /// May add / edit / delete club member data.
  bool get canEdit => clubFullAccess || isMaster;

  /// A unit outside the federation (guest unit, "ngoài LĐ").
  bool isGuestClub(String? id) => clubById(id)?.guest ?? false;

  /// The tournament account of a guest unit: it also keeps its people in "Hồ sơ thành viên", deleted
  /// with the unit 7 days after its tournament (SQL purge_finished_tournament_accounts).
  bool get isGuestUnitAccount => isTournamentOnly && isGuestClub(activeClubId);

  /// May add, edit and delete the profiles of [clubId]: [canEdit], or a guest unit for its own
  /// tournament account and for whoever manages its tournament (SQL can_edit_guest_athletes).
  bool canEditAthletesOf(String? clubId) {
    if (canEdit) return true;
    final c = clubById(clubId);
    if (c == null || !c.guest) return false;
    if (isTournamentOnly) return clubId == activeClubId;
    return isStaff && c.guestTournamentId != null && canManageTournament(c.guestTournamentId);
  }

  /// May add / edit registrations for [tournamentId].
  bool canEditRegistrationsOf(String? tournamentId) => isClub || canManageTournament(tournamentId);

  /// The name [clubId] competes under in [tournamentId] ("tên đơn vị tham gia"), else the club's name.
  String unitName(String? tournamentId, String? clubId) => tournamentUnits['$tournamentId|$clubId'] ?? clubName(clubId);

  /// The club itself while [t]'s registrations are open, staff who manage [t] at any time (SQL
  /// set_tournament_unit_name).
  bool canRenameUnit(Tournament t, String? clubId) =>
      clubId != null && (canManageTournament(t.id) || (isClub && session.club?.clubId == clubId && t.isOpen));

  /// Tournament-only accounts bound to [tournamentId] (admin tab "Giải đấu"): its owners manage
  /// them, the chủ tịch views them (SQL tournament_accounts / can_manage_tournament_account).
  bool canSeeTournamentAccounts(String? tournamentId) => ownsTournament(tournamentId) || isPresident;
  bool canManageTournamentAccounts(String? tournamentId) => ownsTournament(tournamentId);

  /// "CLB & tài khoản" lists the club accounts; the tournament-only accounts bound to a tournament
  /// this account owns are in the tab "Giải đấu" instead (the chủ tịch keeps them here).
  List<Coach> get clubAccounts => [for (final c in coaches) if (!(c.boundToTournament && ownsTournament(c.tournamentId))) c];

  /// May add / edit exam entries.
  bool get canEditExamEntries => clubFullAccess || canManageExams;

  /// Phone numbers of club members (club accounts and staff).
  bool get canSeePhones => isStaff || clubFullAccess;

  /// Phone numbers of the executive board: Trưởng CLB accounts and staff. The rest of the
  /// profile (residence, background, qualification) only for [canSeeBoardDetails].
  bool get canSeeBoardPhone => isStaff || (clubFullAccess && session.club?.position == MemberPosition.clubHead);

  /// The club account's club is VIP now (its Trưởng CLB's VIP, granted by a master).
  bool get clubIsVip => clubVipUntil?.isAfter(DateTime.now()) ?? false;

  /// "Quản lý" on the member page: masters, and the accounts (Trưởng CLB, HLV, trợ giảng) of a
  /// VIP club. No other staff role (SQL can_take_attendance).
  bool get canOpenManagement => isMaster || (isCoach && clubFullAccess && clubIsVip);

  /// Adding to "Kho ảnh": masters and clubs on the plan with the album (SQL can_add_club_photo).
  bool get canAddPhotos => isMaster || (canOpenManagement && clubVipPlan == VipPlan.album);

  /// "Kho ảnh": as [canAddPhotos], and a club whose VIP or album ended still reaches the photos it
  /// has, to see, download or delete them (SQL club_photos).
  bool get canOpenPhotos => canAddPhotos || (isCoach && clubFullAccess && clubHasPhotos);

  /// Tuition: masters and the VIP Trưởng CLB (SQL can_manage_tuition).
  bool get canManageTuition => isMaster || (isClubHead && clubIsVip);

  /// VIP of one Trưởng CLB account, for masters (null: none or expired).
  ClubVip? vipOf(String userId) {
    final vip = clubVips[userId];
    return vip != null && vip.active ? vip : null;
  }

  /// Whether the session may open [p] (others are hidden from the sidebar).
  bool canOpen(AppPage p) => switch (p) {
        AppPage.home || AppPage.overview || AppPage.contact => !isTournamentOnly,
        AppPage.tournaments => true,
        AppPage.exams => !isTournamentOnly,
        AppPage.athletes => !hasDataAccess || clubFullAccess || canViewProfiles || isGuestUnitAccount,
        AppPage.documents => !hasDataAccess || clubFullAccess || canViewDocuments,
        AppPage.admin => !hasDataAccess || hasAdminPage,
      };

  /// Club whose data the club pages act on.
  String? get activeClubId => isStaff ? adminClubId : session.club?.clubId;

  /// Short label of the signed-in account for the sidebar.
  String get sessionLabel {
    if (isStaff) {
      final me = staffMembers.where((s) => s.email == session.email).firstOrNull;
      final role = me == null ? (staffRole?.label ?? 'Quản trị') : staffLabel(me);
      return '$role: ${loginName(session.email ?? '')}';
    }
    if (isClubless) return 'Trưởng CLB ${session.memberName ?? loginName(session.email ?? '')} · chưa có CLB';
    final club = session.club;
    if (club == null) return '';
    final who = club.coachName == null
        ? club.clubName
        : '${club.position?.label ?? (club.fullAccess ? 'HLV' : 'Tài khoản giải đấu')} ${club.coachName} · ${club.clubName}';
    return who;
  }

  /// "Master 1" / "Master 2" or the role name. Masters created before slots existed have
  /// none on the server; they are numbered by creation order while there are at most two.
  String staffLabel(StaffMember m) {
    if (m.role != StaffRole.master || m.masterSlot != null) return m.roleLabel;
    final masters = staffMembers.where((s) => s.role == StaffRole.master).toList();
    if (masters.length > 2) return m.roleLabel;
    final taken = {for (final s in masters) ?s.masterSlot};
    final free = [for (final n in const [1, 2]) if (!taken.contains(n)) n];
    final unslotted = masters.where((s) => s.masterSlot == null).toList()
      ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
    final i = unslotted.indexWhere((s) => s.userId == m.userId);
    return i >= 0 && i < free.length ? 'Admin Liên đoàn ${free[i]}' : m.roleLabel;
  }

  int get unreadNotifications => notifications.where((n) => !n.read).length;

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
    if (club == null) return examEntries;
    // The organizing club also sees the candidates of the clubs it invited.
    final organized = {for (final e in beltExams) if (e.clubId == club) e.id};
    return examEntries.where((e) => e.clubId == club || organized.contains(e.examId)).toList();
  }

  List<ClubDocument> get visibleDocuments {
    final club = activeClubId;
    if (club == null) return documents;
    return documents.where((d) => d.clubId == club || d.clubId == null).toList();
  }

  /// Exams the session sees: published ones plus the club's own proposals (or all for staff).
  List<BeltExam> get visibleExams => [
        for (final e in beltExams)
          if (e.status == ExamStatus.confirmed || e.status == ExamStatus.completed || isStaff || e.clubId == session.club?.clubId ||
              e.invites(session.club?.clubId))
            e,
      ];

  String publicImageUrl(String path) => repo.publicImageUrl(path);

  Club? clubById(String? id) => id == null ? null : clubs.where((c) => c.id == id).firstOrNull;

  /// A unit outside the federation whose tournament ended more than 7 days ago. Its entries and fees
  /// stay for that tournament's totals, but nobody needs to pick it any more.
  bool isRetiredGuest(Club c) => c.guest && (tournamentById(c.guestTournamentId)?.resultsArchivedAt(clock()) ?? false);

  /// The clubs to choose from: without retired units, except the one chosen now ([keep]) and those of
  /// [tournamentId].
  List<Club> pickableClubs({String? keep, String? tournamentId}) => [
        for (final c in clubs)
          if (c.id == keep || (tournamentId != null && c.guestTournamentId == tournamentId) || !isRetiredGuest(c)) c,
      ];

  /// Tournaments that ended more than 7 days ago with units outside the federation: a master may clear
  /// the pictures those units sent.
  bool canClearGuestFiles(Tournament t) =>
      isMaster && t.resultsArchivedAt(clock()) && clubs.any((c) => c.guest && c.guestTournamentId == t.id);

  Future<List<GuestFile>> guestUnitFiles(String tournamentId) => repo.guestUnitFiles(tournamentId);
  Future<int> deleteGuestUnitFiles(List<String> paths) => repo.deleteGuestUnitFiles(paths);

  String clubName(String? id) {
    if (id == null) return '—';
    if (session.club?.clubId == id) return session.club!.clubName;
    for (final c in clubs) {
      if (c.id == id) return c.name;
    }
    for (final c in directory) {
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

  Certificate? certificateFor({required bool forBelt, required String? sourceId}) {
    for (final c in certificates) {
      if (c.forBelt == forBelt && c.sourceId == sourceId && sourceId != null) return c;
    }
    return null;
  }

  /// In the order of the tournament's categories ([sortCategories]), then by place; results under a
  /// category the tournament no longer lists come last, by name.
  List<TournamentResult> resultsOf(String? tournamentId) {
    final order = tournamentById(tournamentId)?.categories ?? const <String>[];
    int rank(String c) {
      final i = order.indexOf(c);
      return i < 0 ? order.length : i;
    }

    // kept for the award ceremony: the server gives them only to the tournament's staff
    final t = tournamentById(tournamentId);
    if (t != null && (!canSeeMedalTally(t) || resultsArchived(t))) return [];
    return results.where((r) => r.tournamentId == tournamentId).toList()
      ..sort((a, b) {
        var c = rank(a.category).compareTo(rank(b.category));
        if (c == 0) c = compareVi(a.category, b.category);
        return c != 0 ? c : a.place.compareTo(b.place);
      });
  }

  /// Medal standings of [t] by unit ("tổng sắp huy chương"), under the names units compete under.
  MedalTally medalTallyOf(Tournament t) => MedalTally.compute(
        resultsOf(t.id),
        unitName: (r) {
          final renamed = r.clubId == null ? null : tournamentUnits['${t.id}|${r.clubId}'];
          final printed = r.clubName?.trim() ?? '';
          return renamed ?? (printed.isNotEmpty ? printed : clubName(r.clubId));
        },
        compareNames: compareVi,
      );

  /// Members for the club pages, honoring the admin's club picker, in list order
  /// (trưởng CLB, HLV, trợ giảng, võ sinh).
  List<Athlete> get visibleAthletes {
    final club = activeClubId;
    final list = club == null ? [...athletes] : athletes.where((a) => a.clubId == club).toList();
    return list..sort((a, b) => compareMembers(a, b, compareVi));
  }

  /// Candidates of a belt exam: one club after the other, each by [sort] on the level they try for
  /// and the birth year.
  int compareExamEntries(BeltExamEntry a, BeltExamEntry b, {PersonSort sort = PersonSort.beltUp}) {
    var c = compareVi(clubName(a.clubId), clubName(b.clubId));
    if (c == 0) c = a.clubId.compareTo(b.clubId);
    if (c == 0) c = sort.compare(examLevelIndex(a.targetBelt), a.birthYear, examLevelIndex(b.targetBelt), b.birthYear);
    return c != 0 ? c : compareVi(a.fullName, b.fullName);
  }

  List<Registration> get visibleRegistrations {
    final club = activeClubId;
    return club == null ? registrations : registrations.where((r) => r.clubId == club).toList();
  }

  void go(AppPage p) {
    if (page == p || !canOpen(p)) return;
    history.push(addressOf(p));
    page = p;
    notice = null;
    notifyListeners();
  }

  // ------------------------------------------------------------ browser history

  /// The address of each page, so a link opens it and the browser's buttons move between pages.
  static const _paths = {
    AppPage.home: '/',
    AppPage.overview: '/tong-quan',
    AppPage.tournaments: '/giai-dau',
    AppPage.exams: '/thi-thang-dai',
    AppPage.contact: '/lien-he',
    AppPage.athletes: '/ho-so-thanh-vien',
    AppPage.documents: '/van-ban',
    AppPage.admin: '/quan-tri',
  };

  static String pagePath(AppPage p) => _paths[p]!;

  /// [pagePath], with the tab on the admin page.
  String addressOf(AppPage p) => p == AppPage.admin && adminTab != null ? '${pagePath(p)}/$adminTab' : pagePath(p);

  /// The admin tab named in [path] ('/quan-tri/thi-thang-dai'), if any.
  static String? _adminTabAt(String path) {
    final parts = Uri.parse(path).pathSegments;
    return parts.length > 1 && '/${parts.first}' == _paths[AppPage.admin] && parts[1].isNotEmpty ? parts[1] : null;
  }

  /// The page at [path] ('/giai-dau', '/giai-dau/'); null for any other address.
  static AppPage? pageAt(String path) {
    final clean = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    if (_adminTabAt(clean) != null) return AppPage.admin;
    return _paths.entries.where((e) => e.value == clean).firstOrNull?.key;
  }

  /// "Quay lại" shows: there is a page before this one, or the site was opened on a page other
  /// than Trang chủ.
  bool get canGoBack => history.started && !profileGate && (history.hasPrevious || page != AppPage.home);

  /// "Quay lại": the page before this one in the tab's history, as it was left (scroll position,
  /// filters). Opened by link in a new tab or from another site, there is none: Trang chủ takes
  /// this page's place instead of the browser leaving the site.
  void goBack() {
    if (history.hasPrevious) {
      history.back();
    } else if (page != AppPage.home) {
      history.replace(pagePath(AppPage.home));
      page = AppPage.home;
      notice = null;
      notifyListeners();
    }
  }

  /// The shell opens on [path] (the address bar): its page shows at once. Called while the shell
  /// is first built, so nothing is notified.
  void openAt(String path) {
    final p = pageAt(path);
    if (p != null && canOpen(p)) page = p;
    if (page == AppPage.admin) adminTab = _adminTabAt(path);
  }

  /// The shell is up: from now on every page opened gets its own browser entry.
  Future<void> startHistory() async {
    await history.start(() => addressOf(page), (location, state) => browserMoved(location, state));
    // "Quay lại" shows from here on
    notifyListeners();
  }

  /// The browser went back or forward ([location], [state] of that entry): its back and forward
  /// buttons, a phone's back gesture, or "Quay lại".
  Future<void> browserMoved(String location, Object? state) async {
    final navigator = history.navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      // a dialog or menu is open: back closes it and the page stays where it is
      final to = HistoryEntry.fromState(state);
      final forward = to != null && to.index > history.entry.index;
      await navigator.maybePop();
      if (!forward) {
        history.stay(addressOf(page));
        return;
      }
    }
    history.moved(state);
    final p = pageAt(Uri.parse(location).path) ?? AppPage.home;
    if (canOpen(p)) {
      page = p;
      if (p == AppPage.admin) adminTab = _adminTabAt(Uri.parse(location).path);
    } else {
      // the account changed since: this entry shows Trang chủ
      history.replace(pagePath(AppPage.home));
      page = AppPage.home;
    }
    notice = null;
    notifyListeners();
  }

  /// Opens [p] and scrolls it to [section] (a key such as [guideVideosSection]).
  void openSection(AppPage p, String section) {
    if (!canOpen(p)) return;
    scrollTarget = section;
    if (page == p) {
      notifyListeners();
    } else {
      go(p);
    }
  }

  /// Returns true once if the page should scroll to [section], then forgets it.
  bool takeScrollTarget(String section) {
    if (scrollTarget != section) return false;
    scrollTarget = null;
    return true;
  }

  static const guideVideosSection = 'guide-videos';
  static const adminTabsSection = 'admin-tabs';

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
    _recovery = repo.passwordRecovery.listen((_) {
      recoveringPassword = true;
      notifyListeners();
    });
    try {
      session = await repo.restoreSession();
    } catch (_) {
      session = SessionInfo.none;
    }
    // the site was closed (every tab) for longer than the idle limit: the old session ends here
    final limit = idleLimit, last = readLastActivity();
    if (limit != null && session.role != SessionRole.none && last != null && clock().difference(last) >= limit) {
      await signOutIdle();
    }
    noteActivity();
    restoring = false;
    notifyListeners();
    await refresh();
    final every = pollInterval;
    if (every != null) {
      _poll = Timer.periodic(every, (_) {
        pollTick++;
        notifyListeners();
      });
      _newsPoll = Timer.periodic(newsInterval, (_) => checkNews());
    }
  }

  /// Something was clicked, tapped, scrolled or typed: the idle clock starts again.
  void noteActivity() {
    final at = clock();
    _lastActivity = at;
    // other tabs read it; pointer moves come in streams, so it is written at most every 10 s
    final stored = _storedActivity;
    if (stored == null || at.difference(stored) >= const Duration(seconds: 10) || at.isBefore(stored)) {
      _storedActivity = at;
      writeLastActivity(at);
    }
    idleCountdown.value = null;
  }

  /// Called every second while the site is open (IdleGuard): warns in the last minute, then signs
  /// the account out. The latest activity of any tab counts.
  Future<void> checkIdle() async {
    final limit = idleLimit;
    if (limit == null || session.role == SessionRole.none) {
      idleCountdown.value = null;
      return;
    }
    final shared = readLastActivity();
    var last = _lastActivity ?? clock();
    if (shared != null && shared.isAfter(last)) last = shared;
    final left = limit - clock().difference(last);
    if (left <= Duration.zero) {
      await signOutIdle();
      notifyListeners();
      return;
    }
    idleCountdown.value = left <= idleWarning ? (left.inMilliseconds / 1000).ceil() : null;
  }

  /// The automatic sign-out, with a notice saying why.
  Future<void> signOutIdle() async {
    idleCountdown.value = null;
    try {
      await repo.signOut();
    } catch (_) {} // offline: the session still ends here
    session = SessionInfo.none;
    _clearPrivate();
    final minutes = idleLimit?.inMinutes ?? 0;
    notice = 'Bạn đã được đăng xuất vì không sử dụng trang trong $minutes phút. Vui lòng đăng nhập lại.';
    noticeIsError = false;
  }

  @override
  void dispose() {
    idleCountdown.dispose();
    _poll?.cancel();
    _newsPoll?.cancel();
    _recovery?.cancel();
    super.dispose();
  }

  /// Asks for new notifications (every [newsInterval], when the window gets the focus back, when
  /// the bell opens). One that came in means the data changed on the server, so what the page
  /// shows is reloaded in the background.
  Future<void> checkNews() async {
    if (!hasDataAccess || _checkingNews) return;
    _checkingNews = true;
    final before = session;
    try {
      // an account without a club gets no notification: its profile and clubs are read instead
      if (isClubless) {
        final (profile, links) = await (repo.myProfile(), repo.myHeadClubs()).wait;
        if (!identical(session, before)) return;
        String clubStates(List<HeadClub> list) => [for (final h in list) '${h.id}:${h.status.name}'].join(',');
        if (profile?.status != myProfile?.status || clubStates(links) != clubStates(headClubs)) {
          await refresh(quiet: true);
        }
        return;
      }
      final latest = await repo.notifications();
      if (!identical(session, before)) return; // signed out or reloaded meanwhile
      final known = _lastNews;
      final fresh = known != null && _newestOf(latest) > known;
      notifications = latest;
      notifyListeners();
      if (fresh) unawaited(refresh(quiet: true));
    } catch (_) {
      // Keep the last list; the bell is not worth an error banner.
    } finally {
      _checkingNews = false;
    }
  }

  static int _newestOf(List<AppNotification> list) => list.fold(0, (top, n) => n.id > top ? n.id : top);

  /// Reloads everything the session may see. Detects a revoked/expired club code. [quiet]: in the
  /// background, without a spinner or an error; it gives way to a reload started after it and to
  /// a sign-in or sign-out.
  Future<void> refresh({bool quiet = false}) async {
    final turn = ++_refreshes;
    if (!quiet) {
      loading = true;
      loadError = null;
      notifyListeners();
    }
    var seen = session;
    bool overtaken() => quiet && (turn != _refreshes || !identical(session, seen));
    try {
      if (hasDataAccess) {
        final latest = await repo.restoreSession();
        if (overtaken()) return;
        if (latest.role != session.role) {
          session = SessionInfo.none;
          _clearPrivate();
          showNotice('Phiên làm việc đã hết hạn hoặc quyền truy cập đã bị thu hồi. Vui lòng đăng nhập lại.', error: true);
        } else {
          session = latest;
        }
        seen = session;
      }
      // Grants decide whether the admin page opens, so they come before that check (absent
      // before the migration).
      tournamentGrants = isStaff && !canManageTournaments
          ? await repo.myTournamentGrants().catchError((_) => <String, TournamentAccessLevel>{})
          : {};
      if (!canOpen(page)) {
        page = AppPage.tournaments;
        history.replace(pagePath(page));
      }
      final public = await Future.wait([
        repo.tournaments(),
        repo.posts(),
        repo.beltExams(),
        repo.clubDirectory(),
        repo.federationInfo(),
        repo.tournamentResults(),
        repo.boardMembers(),
        repo.legalDocuments().catchError((_) => <LegalDocument>[]),
        repo.guideVideos().catchError((_) => <GuideVideo>[]),
        // absent before migration 20261229090000
        repo.sponsors().catchError((_) => <Sponsor>[]),
        // absent before migration 20261214090000
        repo.bracketInfos().catchError((_) => <BracketInfo>[]),
      ]);
      if (overtaken()) return;
      tournaments = public[0] as List<Tournament>;
      posts = public[1] as List<Post>;
      beltExams = public[2] as List<BeltExam>;
      // by name, with the clubs of one Trưởng CLB next to each other
      directory = orderByHead(public[3] as List<ClubContact>, compareVi);
      federation = public[4] as FederationInfo;
      results = public[5] as List<TournamentResult>;
      board = (public[6] as List<BoardMember>)
        ..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : compareVi(a.fullName, b.fullName));
      legalDocuments = public[7] as List<LegalDocument>;
      guideVideos = public[8] as List<GuideVideo>;
      sponsors = public[9] as List<Sponsor>;
      bracketInfos = public[10] as List<BracketInfo>;
      if (hasDataAccess) {
        final seesCertificates = canViewProfiles || hasTournamentAccess || canViewExams || clubFullAccess;
        final data = await Future.wait([
          repo.clubs(),
          repo.athletes(),
          repo.registrations(),
          isTournamentOnly ? Future.value(<BeltExamEntry>[]) : repo.beltExamEntries(),
          isTournamentOnly ? Future.value(<Achievement>[]) : repo.achievements(),
          repo.documents(),
          canViewAccounts ? repo.coaches() : Future.value(<Coach>[]),
          canViewAccounts ? repo.staff() : Future.value(<StaffMember>[]),
          seesCertificates ? repo.certificates() : Future.value(<Certificate>[]),
          repo.notifications(),
          _loadFees(),
          isHeadAccount ? repo.myHeadClubs().catchError((_) => <HeadClub>[]) : Future.value(<HeadClub>[]),
          canViewHeadClubs ? repo.headClubRequests().catchError((_) => <HeadClub>[]) : Future.value(<HeadClub>[]),
          // VIP: the own club's end date, or every head's for masters (absent before the migration)
          isCoach && clubFullAccess && session.club != null
              ? _loadVip(session.club!.clubId)
              : Future.value((null, null, false)),
          isMaster ? repo.clubVips().catchError((_) => <ClubVip>[]) : Future.value(<ClubVip>[]),
          canViewClubPeople ? repo.clubPeople().catchError((_) => <ClubPerson>[]) : Future.value(<ClubPerson>[]),
          repo.athleteLoans().catchError((_) => <AthleteLoan>[]),
          // absent before migration 20261212090000
          repo.tournamentUnits().catchError((_) => <TournamentUnit>[]),
          // absent before migration 20261213090000
          _loadMyProfile(),
          canViewHeadInvites ? repo.headInvites().catchError((_) => <HeadInvite>[]) : Future.value(<HeadInvite>[]),
          isClubHead ? repo.myClubStaff().catchError((_) => <ClubPerson>[]) : Future.value(<ClubPerson>[]),
          // the application, decision and note columns come with migration 20261213150000
          canViewClubPeople ? repo.headPaperCopies().catchError((_) => <HeadPaperCopy>[]) : Future.value(<HeadPaperCopy>[]),
          // absent before migration 20261223090000
          repo.paymentAccounts().catchError((_) => <PaymentAccount>[]),
          canViewFinance ? repo.financeEntries().catchError((_) => <FinanceEntry>[]) : Future.value(<FinanceEntry>[]),
          // absent before migration 20261226090000
          canViewTournamentRequests || canRequestTournament
              ? repo.tournamentRequests().catchError((_) => <TournamentRequest>[])
              : Future.value(<TournamentRequest>[]),
          canViewDecisionBook ? repo.decisionNumbers().catchError((_) => <DecisionNumber>[]) : Future.value(<DecisionNumber>[]),
          // absent before migration 20261228100000
          isStaff ? repo.tournamentReports().catchError((_) => <TournamentReport>[]) : Future.value(<TournamentReport>[]),
          // absent before migration 20261228110000
          isStaff ? repo.referees().catchError((_) => <Referee>[]) : Future.value(<Referee>[]),
          isStaff
              ? repo.tournamentReferees().catchError((_) => <String, List<TournamentReferee>>{})
              : Future.value(<String, List<TournamentReferee>>{}),
          // absent before migration 20261230090000
          repo.formWording().catchError((_) => formWording),
          // absent before migration 20270106090000
          repo.webPaymentAccount().catchError((_) => null),
          repo.webPayments().catchError((_) => <WebPayment>[]),
          repo.webPrices().catchError((_) => webPrices),
        ]);
        if (overtaken()) return;
        clubs = (data[0] as List<Club>)..sort((a, b) => compareVi(a.name, b.name));
        athletes = data[1] as List<Athlete>;
        registrations = data[2] as List<Registration>;
        examEntries = data[3] as List<BeltExamEntry>;
        achievements = data[4] as List<Achievement>;
        documents = data[5] as List<ClubDocument>;
        coaches = data[6] as List<Coach>;
        staffMembers = data[7] as List<StaffMember>;
        certificates = data[8] as List<Certificate>;
        notifications = data[9] as List<AppNotification>;
        _lastNews = _newestOf(notifications);
        feeConfirmations = data[10] as List<FeeConfirmation>;
        headClubs = data[11] as List<HeadClub>;
        headClubRequests = data[12] as List<HeadClub>;
        final vip = data[13] as (DateTime?, VipPlan?, bool);
        clubVipUntil = vip.$1;
        clubVipPlan = vip.$2;
        clubHasPhotos = vip.$3;
        clubVips = {for (final v in data[14] as List<ClubVip>) v.userId: v};
        clubPeople = (data[15] as List<ClubPerson>)..sort((a, b) => compareVi(a.name, b.name));
        athleteLoans = data[16] as List<AthleteLoan>;
        tournamentUnits = {for (final u in data[17] as List<TournamentUnit>) u.key: u.unitName};
        final own = data[18] as (AccountProfile?, bool, ProfileDraft?);
        myProfile = own.$1;
        myProfileLoaded = own.$2;
        myProfileDraft = own.$3;
        headInvites = data[19] as List<HeadInvite>;
        myClubStaff = (data[20] as List<ClubPerson>)..sort((a, b) => compareVi(a.name, b.name));
        headPaperCopies = {for (final c in data[21] as List<HeadPaperCopy>) c.userId: c};
        paymentAccounts = {for (final a in data[22] as List<PaymentAccount>) a.tournamentId: a};
        financeEntries = data[23] as List<FinanceEntry>;
        tournamentRequests = data[24] as List<TournamentRequest>;
        decisionNumbers = data[25] as List<DecisionNumber>;
        tournamentReports = data[26] as List<TournamentReport>;
        referees = (data[27] as List<Referee>)..sort((a, b) => compareVi(a.fullName, b.fullName));
        tournamentReferees = data[28] as Map<String, List<TournamentReferee>>;
        formWording = data[29] as FormWording;
        webPaymentAccount = data[30] as PaymentAccount?;
        webPayments = data[31] as List<WebPayment>;
        webPrices = data[32] as WebPrices;
        if (adminClubId != null && !clubs.any((c) => c.id == adminClubId)) adminClubId = null;
        if (!canSetSeeds) _seeds.clear();
        // schedules are read again for this account (an unpublished one is the staff's)
        _schedules.clear();
        // Signed URLs expire; re-sign (the repository keeps still-valid ones).
        // In the background the pictures on screen stay; only new ones are signed.
        if (!quiet) imageUrls.clear();
        _failedUrls.clear();
        await loadImageUrls([
          for (final a in athletes) ...a.imagePaths,
          for (final r in registrations) ?r.portraitPath,
          for (final r in results) ?r.portraitPath,
          for (final l in athleteLoans) ?l.portraitPath,
          ?myProfile?.portraitPath,
          for (final p in clubPeople) ?p.profile?.portraitPath,
          for (final p in myClubStaff) ?p.profile?.portraitPath,
        ]);
      } else {
        _clearPrivate();
        await loadImageUrls([for (final r in results) ?r.portraitPath]);
        // a "Thư ký sàn" account: its mat's schedule and brackets
        final matTournament = session.matTournamentId;
        if (isMat && matTournament != null) {
          await loadSchedule(matTournament).catchError((_) => null);
          await loadBrackets(matTournament).catchError((_) => <TournamentBracket>[]);
        }
      }
    } catch (e) {
      if (!quiet) loadError = AppException.from(e).message;
    } finally {
      if (!quiet) loading = false;
      notifyListeners();
    }
  }

  /// End and plan of the club's VIP and, without the album, whether photos are left in its "Kho ảnh".
  Future<(DateTime?, VipPlan?, bool)> _loadVip(String clubId) async {
    final until = await repo.clubVipUntil(clubId).catchError((_) => null);
    final plan = until == null ? null : await repo.clubVipPlan(clubId).catchError((_) => null) ?? VipPlan.basic;
    if (plan == VipPlan.album) return (until, plan, false);
    // absent before migration 20270103090000
    return (until, plan, await repo.clubPhotos(clubId).then((b) => b.photos.isNotEmpty, onError: (_) => false));
  }

  /// The own profile of a full club account, whether it could be read, and its "Lưu tạm" when
  /// that is newer than the profile sent (a draft that cannot be read is left out).
  Future<(AccountProfile?, bool, ProfileDraft?)> _loadMyProfile() async {
    if (!keepsOwnProfile) return (null, false, null);
    try {
      final (profile, draft) = await (repo.myProfile(), repo.myProfileDraft().catchError((_) => null)).wait;
      return (profile, true, draft != null && draft.newerThan(profile) ? draft : null);
    } catch (_) {
      return (null, false, null);
    }
  }

  void _clearPrivate() {
    clubs = [];
    athletes = [];
    registrations = [];
    athleteLoans = [];
    tournamentUnits = {};
    examEntries = [];
    achievements = [];
    documents = [];
    coaches = [];
    staffMembers = [];
    certificates = [];
    notifications = [];
    _lastNews = null;
    feeConfirmations = [];
    paymentAccounts = {};
    webPaymentAccount = null;
    webPayments = [];
    financeEntries = [];
    tournamentRequests = [];
    decisionNumbers = [];
    tournamentReports = [];
    referees = [];
    tournamentReferees = {};
    headClubs = [];
    headClubRequests = [];
    myProfile = null;
    myProfileLoaded = false;
    myProfileDraft = null;
    clubPeople = [];
    headInvites = [];
    myClubStaff = [];
    headPaperCopies = {};
    clubVipUntil = null;
    clubVipPlan = null;
    clubHasPhotos = false;
    clubVips = {};
    tournamentGrants = {};
    directory = [for (final c in directory) if (c.listed) c];
    // board phones, qualifications and personal details belong to the signed-out account
    board = [for (final b in board) b.publicView];
    // SET seeds are for masters only
    _seeds.clear();
    _schedules.clear();
    // draws are read by the tournament's staff and its units only
    bracketInfos = [];
    brackets.clear();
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

  /// Sign-in with an email or a username (staff accounts made by a master).
  Future<void> signIn(String login, String password) async {
    session = await repo.signIn(login, password);
    noteActivity();
    notice = null;
    adminClubId = null;
    await refresh();
  }

  /// Creates the club account, then signs in with it. Returns the club (unit) name.
  /// The account signs in with [username]; [email] is only a contact address. [headByName]: a
  /// Trưởng CLB found in the federation's list by [fullName] and [phone]. Without that or a
  /// [clubCode], [tournamentId] and [unitName] create a tournament-only guest unit.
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
  }) async {
    final club = await repo.registerCoach(
      username: username,
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
      headByName: headByName,
      clubCode: clubCode,
      position: position,
      tournamentId: tournamentId,
      unitName: unitName,
    );
    await signIn(username, password);
    return club;
  }

  /// What a sign-up code opens, checked before the sign-up form asks for the rest.
  Future<SignupCode> signupCodeInfo(String code) => repo.signupCodeInfo(code);

  /// Step 1 of a Trưởng CLB sign-up: the federation's list has this name and phone.
  Future<SignupCode> headSignupMatch(String fullName, String phone) => repo.headSignupMatch(fullName, phone);

  Future<void> signOut() async {
    await repo.signOut();
    pickAdminTab(null); // another account starts at its first tab
    session = SessionInfo.none;
    _clearPrivate();
    notifyListeners();
  }

  Future<void> changePassword(String password) async {
    await repo.changePassword(password);
    recoveringPassword = false;
    notifyListeners();
  }

  void cancelPasswordRecovery() {
    recoveringPassword = false;
    notifyListeners();
  }

  /// Emails a reset link that brings the person back to this site.
  Future<void> sendPasswordReset(String email) => repo.sendPasswordReset(email, '${siteOrigin()}/');

  void selectAdminClub(String? id) {
    adminClubId = id;
    notifyListeners();
  }

  // ------------------------------------------------------------ notifications

  Future<void> markNotificationsRead([Iterable<AppNotification>? which]) async {
    final ids = [for (final n in which ?? notifications) if (!n.read) n.id];
    if (ids.isEmpty) return;
    notifications = [for (final n in notifications) ids.contains(n.id) ? n.markRead() : n];
    notifyListeners();
    try {
      await repo.markNotificationsRead(ids);
    } catch (_) {}
  }

  /// Removes notifications from this account's bell; others still see them.
  Future<void> hideNotifications(Iterable<int> ids) async {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    final before = notifications;
    notifications = [for (final n in notifications) if (!drop.contains(n.id)) n];
    notifyListeners();
    try {
      await repo.hideNotifications(drop.toList());
    } catch (_) {
      notifications = before;
      notifyListeners();
      rethrow;
    }
  }

  /// A notice in the bell of [clubIds], or of every federation club (null); returns how many clubs got it.
  Future<int> sendNotice(String title, String body, {List<String>? clubIds}) => repo.sendNotice(title, body, clubIds: clubIds);
  Future<List<AuditEntry>> auditLog() => repo.auditLog();

  /// Opens the page a notification points to, on the admin page the tab it is about.
  void openNotification(AppNotification n) {
    final target = AppPage.values.where((p) => p.name == n.page).firstOrNull;
    markNotificationsRead([n]);
    final tab = adminTabOf(n);
    if (tab != null) {
      openAdminTab(tab);
    } else if (target != null) {
      go(target);
    }
  }

  /// Shows the admin tab called [label] (null: the first) and names it in the address.
  void pickAdminTab(String? label) {
    adminTab = label == null ? null : adminTabSlug(label);
    if (page == AppPage.admin) history.rename(addressOf(page));
    notifyListeners();
  }

  /// Opens the admin page on the tab called [label], with the tabs scrolled into view.
  void openAdminTab(String label) {
    if (!canOpen(AppPage.admin)) return;
    pickAdminTab(label);
    openSection(AppPage.admin, adminTabsSection);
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
    } catch (_) {
      _failedUrls.addAll(missing);
    } finally {
      _pendingUrls.removeAll(missing);
    }
  }

  Future<String> _upload(String clubId, PickedImage img) =>
      repo.uploadImage(clubId: clubId, bytes: img.bytes, mimeType: img.mimeType);

  // ------------------------------------------------------------ members

  /// Saves [athlete]; uploads new images first, removes replaced ones afterwards.
  /// [certificates] holds up to three slots, each an existing storage path (`String`),
  /// a new [PickedImage] or null (empty slot); null keeps the saved ones.
  /// `athlete.certificatePortrait` gives each slot's frame (true = A4 portrait), and
  /// `athlete.certificateDetails` what each slot's paper says; [certificateDecisions] holds a new
  /// decision photo per slot (null keeps the detail's own path).
  /// [clubDecision] is the federation's decision founding the club (Trưởng CLB only).
  /// [federationCert] is the photo of the federation certificate ([removeFederationCert] drops it).
  Future<void> saveAthlete(
    Athlete athlete, {
    PickedImage? portrait,
    bool removePortrait = false,
    List<Object?>? certificates,
    List<PickedImage?> certificateDecisions = const [],
    PickedImage? clubDecision,
    bool removeClubDecision = false,
    PickedImage? federationCert,
    bool removeFederationCert = false,
    List<PickedFile> addFiles = const [],
  }) async {
    final old = athleteById(athlete.id);
    final uploaded = <String>[];
    // qualification files of an official (documents bucket), added to the paths the form kept
    final uploadedFiles = <String>[];
    try {
      final portraitPath = portrait != null
          ? (uploaded..add(await _upload(athlete.clubId, portrait))).last
          : (removePortrait ? null : old?.portraitPath);
      final certificatePaths = <String>[];
      final certificatePortrait = <bool>[];
      final certificateDetails = <CertificateDetail>[];
      final slots = certificates ?? old?.certificatePaths ?? const <Object?>[];
      final flags = certificates == null ? (old?.certificatePortrait ?? const <bool>[]) : athlete.certificatePortrait;
      final details = certificates == null ? (old?.certificateDetails ?? const <CertificateDetail>[]) : athlete.certificateDetails;
      for (final (i, c) in slots.indexed) {
        String? path;
        if (c is PickedImage) {
          path = (uploaded..add(await _upload(athlete.clubId, c))).last;
        } else if (c is String) {
          path = c;
        }
        if (path == null) continue;
        certificatePaths.add(path);
        certificatePortrait.add(i < flags.length && flags[i]);
        var detail = i < details.length ? details[i] : const CertificateDetail();
        final decision = i < certificateDecisions.length ? certificateDecisions[i] : null;
        if (decision != null) detail = detail.withDecision((uploaded..add(await _upload(athlete.clubId, decision))).last);
        certificateDetails.add(detail);
      }
      final head = athlete.position == MemberPosition.clubHead;
      final decisionPath = !head
          ? null
          : clubDecision != null
              ? (uploaded..add(await _upload(athlete.clubId, clubDecision))).last
              : (removeClubDecision ? null : old?.clubDecisionPath);
      final certPath = federationCert != null
          ? (uploaded..add(await _upload(athlete.clubId, federationCert))).last
          : (removeFederationCert ? null : old?.federationCertPath);
      for (final f in addFiles) {
        uploadedFiles.add(await repo.uploadOfficialFile(athlete.clubId, f));
      }
      final saved = Athlete(
        id: athlete.id,
        clubId: athlete.clubId,
        fullName: athlete.fullName,
        birthYear: athlete.birthYear,
        birthDate: athlete.birthDate,
        phone: athlete.phone,
        gender: athlete.gender,
        beltRank: athlete.beltRank,
        beltCertificateNo: athlete.beltCertificateNo,
        beltCertificateDate: athlete.beltCertificateDate,
        portraitPath: portraitPath,
        certificatePaths: certificatePaths.take(3).toList(),
        certificatePortrait: certificatePortrait.take(3).toList(),
        certificateDetails: certificateDetails.take(3).toList(),
        clubDecisionPath: decisionPath,
        position: athlete.position,
        positionOther: athlete.positionOther,
        residence: athlete.residence,
        hometown: athlete.hometown,
        ethnicity: athlete.ethnicity,
        religion: athlete.religion,
        education: athlete.education,
        occupation: athlete.occupation,
        workplace: athlete.workplace,
        qualification: athlete.qualification,
        qualificationPaths: [...athlete.qualificationPaths, ...uploadedFiles].take(5).toList(),
        federationCertNo: athlete.federationCertNo,
        federationCertDate: athlete.federationCertDate,
        federationCertPath: certPath,
      );
      await repo.saveAthlete(saved);
      await repo.removeDocumentFiles([...?old?.qualificationPaths.where((p) => !saved.qualificationPaths.contains(p))]);
      final stale = [
        if (old?.portraitPath != null && old!.portraitPath != portraitPath) old.portraitPath!,
        ...?old?.certificatePaths.where((p) => !saved.certificatePaths.contains(p)),
        for (final d in old?.certificateDetails ?? const <CertificateDetail>[])
          if (d.decisionPath != null && !saved.certificateDetails.any((s) => s.decisionPath == d.decisionPath)) d.decisionPath!,
        if (old?.clubDecisionPath != null && old!.clubDecisionPath != decisionPath) old.clubDecisionPath!,
        if (old?.federationCertPath != null && old!.federationCertPath != certPath) old.federationCertPath!,
      ].where((p) => !registrations.any((r) => r.portraitPath == p) && !results.any((r) => r.portraitPath == p)).toList();
      if (stale.isNotEmpty) await repo.removeImages(stale);
    } catch (e) {
      if (uploaded.isNotEmpty) await repo.removeImages(uploaded);
      await repo.removeDocumentFiles(uploadedFiles);
      rethrow;
    }
    await refresh();
  }

  /// Saves the profiles read from an Excel file ("Nhập từ Excel"), one after the other, then reloads
  /// once. A row's portrait is fitted and uploaded with it, and a row whose profile exists without a
  /// portrait or full birth date only gets those ([MemberImportRow.addsPortrait],
  /// [MemberImportRow.addsBirthDate]). Rows in [withoutPicture] (their numbers)
  /// leave the picture out. A picture that fails never stops its profile.
  Future<MemberImportResult> importAthletes(String clubId, List<MemberImportRow> rows,
      {Set<int> withoutPicture = const {}, void Function(int done)? onProgress}) async {
    var saved = 0, portraits = 0, birthDates = 0;
    final failed = <String, Object>{};
    final noPicture = <String>[];
    for (final (i, r) in rows.indexed) {
      final who = '${r.fullName} (${r.birthYear})';
      final picture = withoutPicture.contains(r.row) ? null : r.picture;
      if (!r.ready && !r.addsBirthDate && (picture == null || !r.addsPortrait)) continue;
      String? path;
      if (picture != null) {
        try {
          final fitted = picture.portrait();
          if (fitted != null) path = await repo.uploadImage(clubId: clubId, bytes: fitted.bytes, mimeType: fitted.mimeType);
        } catch (_) {
          // named below; the profile is saved without it
        }
        if (path == null) noPicture.add(who);
      }
      try {
        if (r.ready) {
          await repo.saveAthlete(r.toAthlete(clubId, portraitPath: path));
          saved++;
        } else {
          if (path != null) await repo.setAthletePortrait(r.portraitFor!, path);
          if (r.addsBirthDate) {
            try {
              await repo.setAthleteBirthDate(r.birthDateFor!, r.birthDate!);
              birthDates++;
            } catch (e) {
              // the picture, if any, is already in the profile
              failed[who] = e;
            }
          }
        }
        if (path != null) portraits++;
      } catch (e) {
        failed[who] = e;
        if (path != null) await repo.removeImages([path]);
      }
      onProgress?.call(i + 1);
      // let the progress show between two pictures
      if (picture != null) await Future<void>.delayed(Duration.zero);
    }
    if (saved > 0 || portraits > 0 || birthDates > 0) await refresh();
    return (saved: saved, portraits: portraits, birthDates: birthDates, failed: failed, noPicture: noPicture);
  }

  /// Member portraits the master tool "Thu nhỏ ảnh chân dung" looks at: every profile picture in
  /// the athletes' bucket.
  List<Athlete> get shrinkablePortraits => [
        for (final a in athletes)
          if (a.id != null && a.portraitPath != null && !isProfileDocumentPath(a.portraitPath!)) a,
      ];

  /// Masters' "Thu nhỏ ảnh chân dung" (2026-12-25): each member portrait heavier than a portrait needs
  /// is fitted to 900 × 1200 and saved as a new file, and the profile points at it. The old file stays:
  /// registrations, cards and certificates made from it may still show it. Reloads once at the end.
  Future<PortraitShrink> shrinkPortraits({void Function(PortraitShrink progress)? onProgress, bool Function()? stop}) async {
    final targets = shrinkablePortraits;
    var r = PortraitShrink(total: targets.length);
    for (final a in targets) {
      if (stop?.call() ?? false) break;
      try {
        final bytes = await repo.athleteImageBytes(a.portraitPath!);
        final fitted = bytes == null ? null : fitPicture(bytes, PictureKind.portrait);
        if (bytes == null) {
          r = r.next(failed: true);
        } else if (fitted == null) {
          r = r.next(light: true);
        } else {
          final path = await repo.uploadImage(clubId: a.clubId, bytes: fitted.bytes, mimeType: fitted.mimeType);
          await repo.setAthletePortrait(a.id!, path);
          r = r.next(shrunk: true, before: bytes.length, after: fitted.bytes.length);
        }
      } catch (_) {
        r = r.next(failed: true);
      }
      onProgress?.call(r);
      // let the progress show between two pictures
      await Future<void>.delayed(Duration.zero);
    }
    if (r.shrunk > 0) await refresh();
    return r;
  }

  Future<void> deleteAthlete(Athlete athlete) async {
    bool shown(String? p) => registrations.any((r) => r.portraitPath == p) || results.any((r) => r.portraitPath == p);
    // Keep images that a registration or a podium still shows.
    await repo.deleteAthlete(shown(athlete.portraitPath) ? athlete.copyWith(clearPortrait: true) : athlete);
    await repo.removeDocumentFiles(athlete.qualificationPaths);
    await refresh();
  }

  Future<List<MemberSearchResult>> searchMembers(String query) async {
    final found = await repo.searchMembers(query);
    await loadImageUrls([for (final m in found) ?m.portraitPath]);
    return found;
  }

  /// Everyone who competed in the federation's tournaments matching [query], with their published results.
  Future<List<TournamentAthlete>> searchTournamentAthletes(String query) async {
    final found = await repo.searchTournamentAthletes(query);
    await loadImageUrls([for (final a in found) ?a.portraitPath]);
    return found;
  }

  // ------------------------------------------------------------ registrations

  Future<void> saveRegistration(Registration r, {PickedImage? portrait}) =>
      saveRegistrations([(r, portrait)]);

  /// Saves several registrations (e.g. every member of a team) and reloads once.
  /// Stops at the first failure; the ones saved before it stay.
  Future<void> saveRegistrations(List<(Registration, PickedImage?)> items) async {
    // one person entered in several categories at once: the same photo is uploaded once
    final uploads = <PickedImage, String>{};
    final used = <String>{};
    try {
      for (final (r, portrait) in items) {
        String? uploaded;
        try {
          if (portrait != null) uploaded = uploads[portrait] ??= await _upload(r.clubId, portrait);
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
            isCoach: r.isCoach,
            teamNo: r.teamNo,
          ));
          if (uploaded != null) used.add(uploaded);
        } catch (e) {
          // a photo an entry saved before already shows stays
          if (uploaded != null && !used.contains(uploaded)) await repo.removeImages([uploaded]);
          rethrow;
        }
      }
    } finally {
      await refresh();
    }
  }

  /// Registrations of one team ([teamKey] of any member).
  List<Registration> teamMembers(String teamKey) =>
      registrations.where((r) => !r.isCoach && r.teamKey == teamKey).toList();

  /// Team numbers a club already has in a team category.
  List<int> clubTeams(String? tournamentId, String clubId, String category) => {
        for (final r in registrations)
          if (r.tournamentId == tournamentId && r.clubId == clubId && r.category == category && !r.isCoach) r.teamNo ?? 1,
      }.toList()
        ..sort();

  // ------------------------------------------------------------ fees

  Future<List<FeeConfirmation>> _loadFees() async {
    try {
      return await repo.feeConfirmations();
    } catch (_) {
      // Older servers without fee confirmations: keep the page working.
      return const [];
    }
  }

  Future<void> confirmFee(FeeKind kind, String eventId, String clubId, {int? amount, String? note}) => _run(() => repo.confirmFee(
      FeeConfirmation(kind: kind, eventId: eventId, clubId: clubId, amount: amount, note: note)));

  Future<void> cancelFee(FeeKind kind, String eventId, String clubId) => _run(() => repo.cancelFee(kind, eventId, clubId));

  Future<void> saveExamEntryFee(String examId, int fee) => _run(() => repo.saveExamEntryFee(examId, fee));
  Future<void> setExamJudgeLinksAllowed(String examId, bool allowed) => _run(() => repo.setExamJudgeLinksAllowed(examId, allowed));
  Future<void> savePaymentAccount(PaymentAccount account) => _run(() => repo.savePaymentAccount(account));

  /// Belt exam fee of [clubId]: every candidate it entered times the exam's fee.
  int examFeeOf(BeltExam exam, String clubId) =>
      examEntries.where((x) => x.examId == exam.id && x.clubId == clubId).length * exam.entryFee;

  /// What [clubId] still owes out of [total]: nothing once confirmed, unless the total grew since.
  int feeDue(FeeKind kind, String eventId, String clubId, int total) {
    final paid = feeConfirmation(kind, eventId, clubId);
    if (paid == null) return total;
    final left = total - (paid.amount ?? total);
    return left > 0 ? left : 0;
  }

  // ------------------------------------------------------------ income and expenses

  Future<void> saveFinanceEntry(FinanceEntry entry) => _run(() => repo.saveFinanceEntry(entry));
  Future<void> deleteFinanceEntry(String id) => _run(() => repo.deleteFinanceEntry(id));

  /// The office's entries plus the confirmed belt exam fees, dated the day they were confirmed.
  List<FinanceLine> get financeLines => [
        for (final e in financeEntries) FinanceLine(e),
        for (final f in feeConfirmations)
          if (f.kind == FeeKind.exam && f.confirmedAt != null) ?_examFeeLine(f),
      ];

  FinanceLine? _examFeeLine(FeeConfirmation f) {
    final exam = examById(f.eventId);
    // confirmations made before amounts were kept: the fee of the present list
    final amount = f.amount ?? (exam == null ? 0 : examFeeOf(exam, f.clubId));
    if (amount <= 0) return null;
    final day = f.confirmedAt!.toLocal();
    return FinanceLine(
      FinanceEntry(
        kind: FinanceKind.income,
        date: DateTime(day.year, day.month, day.day),
        category: kExamFeeCategory,
        description: exam == null ? 'Lệ phí thi thăng đai' : 'Lệ phí ${exam.name}',
        party: clubName(f.clubId),
        amount: amount,
      ),
      auto: true,
    );
  }

  Future<void> deleteRegistration(Registration r) async {
    await repo.deleteRegistration(r);
    await refresh();
  }

  // ------------------------------------------------------------ athlete loans

  /// Approved loans that let [clubId] enter another club's athletes in [tournamentId].
  List<AthleteLoan> borrowedAthletes(String? tournamentId, String? clubId) => [
        for (final l in athleteLoans)
          if (l.isApproved && l.tournamentId == tournamentId && l.toClubId == clubId) l,
      ];

  /// The home club's full accounts decide a loan; so do the tournament's owners.
  bool canDecideLoan(AthleteLoan l) => (clubFullAccess && session.club?.clubId == l.fromClubId) || ownsTournament(l.tournamentId);

  /// The borrowing club may withdraw its request too.
  bool canCancelLoan(AthleteLoan l) => (isClub && session.club?.clubId == l.toClubId) || canDecideLoan(l);

  /// Asks to borrow [athleteId] for [tournamentId]: for the user's club, or for [toClubId] when
  /// staff enter it for a club.
  Future<void> requestAthleteLoan(String tournamentId, String athleteId, {String? toClubId, String? note}) => _run(
      () => repo.requestAthleteLoan(tournamentId: tournamentId, athleteId: athleteId, toClubId: isStaff ? toClubId : null, note: note));
  Future<void> decideAthleteLoan(String loanId, {required bool approve}) => _run(() => repo.decideAthleteLoan(loanId, approve: approve));
  Future<void> cancelAthleteLoan(String loanId) => _run(() => repo.cancelAthleteLoan(loanId));

  // ------------------------------------------------------------ admin: clubs

  Future<void> _run(Future<void> Function() action) async {
    await action();
    await refresh();
  }

  Future<void> createClub(String name) => _run(() => repo.createClub(name));

  /// Adds a unit that sent its list straight to the organisers of [tournamentId], and picks it in
  /// the club bar so its people can be entered at once.
  Future<void> createTournamentUnit(String tournamentId, String name) async {
    final id = await repo.createTournamentUnit(tournamentId, name);
    await refresh();
    selectAdminClub(id);
  }
  Future<void> renameClub(String id, String name) => _run(() => repo.renameClub(id, name));
  Future<void> setClubCode(String id, String code, DateTime expiresAt) => _run(() => repo.setClubCode(id, code, expiresAt));
  Future<void> revokeClubCode(String id) => _run(() => repo.revokeClubCode(id));
  Future<void> deleteClub(String id) => _run(() => repo.deleteClub(id));

  // ------------------------------------------------------------ admin: tournaments

  Future<void> saveTournament(Tournament t, {Map<String, String> renames = const {}}) =>
      _run(() => repo.saveTournament(t, renames: renames));
  Future<void> deleteTournament(String id) => _run(() => repo.deleteTournament(id));

  /// Staff accounts a tournament's owner may grant, with their current level.
  Future<List<TournamentAccess>> tournamentAccessList(String tournamentId) => repo.tournamentAccessList(tournamentId);

  /// Grants (null: removes) another staff account's access to a tournament.
  Future<void> setTournamentAccess(String tournamentId, String userId, TournamentAccessLevel? level) =>
      repo.setTournamentAccess(tournamentId, userId, level);
  Future<String> uploadRegulation(PickedFile file) => repo.uploadRegulation(file);
  Future<String?> regulationUrl(Tournament t) async =>
      t.regulationPath == null ? null : repo.regulationUrl(t.regulationPath!);

  /// Card background (public image) for a tournament's athlete or coach cards.
  Future<String> uploadCardTemplate(PickedImage img) => repo.uploadPublicImage(img.bytes, img.mimeType, folder: 'cards');

  /// Photo on a tournament's card on the "Giải đấu" page (public image).
  Future<String> uploadTournamentCover(PickedImage img) => repo.uploadPublicImage(img.bytes, img.mimeType, folder: 'covers');

  /// Tournament logo for the podium screen (public-media `tournament-logos/`).
  Future<String> uploadTournamentLogo(PickedImage img) => repo.uploadPublicImage(img.bytes, img.mimeType, folder: 'tournament-logos');

  Future<void> saveResult(TournamentResult r, {String? id}) => _run(() => repo.saveTournamentResult(r, id: id));
  Future<void> deleteResult(String id) => _run(() => repo.deleteTournamentResult(id));

  // ------------------------------------------------------------ draws and brackets

  /// Whether [tournamentId] has a drawn category.
  bool hasBrackets(String? tournamentId) => bracketInfos.any((b) => b.tournamentId == tournamentId);

  /// Only masters arrange a bracket by hand, draw again once bouts are recorded, and delete
  /// brackets; the thư ký giải and edit grantees draw and record bouts (SQL draw_bracket).
  bool get canArrangeBrackets => isMaster;

  /// The brackets of [tournamentId], read again from the server.
  Future<List<TournamentBracket>> loadBrackets(String tournamentId) async {
    final list = await repo.tournamentBrackets(tournamentId);
    brackets[tournamentId] = list;
    notifyListeners();
    return list;
  }

  TournamentBracket? bracketOf(String? tournamentId, String category) =>
      brackets[tournamentId]?.where((b) => b.category == category).firstOrNull;

  /// Registrations that enter [category] of [t] now: one per athlete, or per team of a club.
  List<List<Registration>> bracketCandidates(Tournament t, String category) {
    final byEntrant = <String, List<Registration>>{};
    for (final r in registrations) {
      if (r.tournamentId != t.id || r.category != category || r.isCoach) continue;
      byEntrant.putIfAbsent(t.isTeam(category) ? r.teamKey : r.id ?? r.personKey, () => []).add(r);
    }
    return byEntrant.values.toList();
  }

  /// Someone entered or left [category] since [b] was drawn (only for those who read the
  /// tournament's registrations).
  bool bracketOutdated(Tournament t, TournamentBracket b) {
    if (!canViewTournament(t.id)) return false;
    final now = {for (final e in bracketCandidates(t, b.category)) for (final r in e) ?r.id};
    final drawn = {for (final e in b.entrants) ...e.registrationIds};
    return now.length != drawn.length || !now.containsAll(drawn);
  }

  Future<void> drawBracket(Tournament t, String category, BracketMode mode) async {
    final before = bracketOf(t.id, category);
    await repo.drawBracket(t.id!, category, mode);
    await _afterBracketChange(t.id!, category, before);
  }

  /// Takes over the categories of SET's draw, one by one; an error stops it, the ones before stay.
  Future<int> importSetDraws(Tournament t, List<SetDrawCategory> categories) async {
    final before = {for (final c in categories) c.category: bracketOf(t.id, c.category)};
    var done = 0;
    try {
      for (final c in categories) {
        await repo.importSetBracket(t.id!, c.category, c.registrationIds);
        done++;
      }
    } finally {
      await loadBrackets(t.id!);
      bracketInfos = await repo.bracketInfos().catchError((_) => bracketInfos);
      try {
        // medals a reset bracket had written come out again
        for (final c in categories.take(done)) {
          await _syncPodium(t.id!, c.category, before[c.category], bracketOf(t.id, c.category));
        }
      } finally {
        notifyListeners();
      }
    }
    return done;
  }

  /// Records bout [bout] (null clears it). Returns the medal places the bracket did not write
  /// because they were entered by hand ([forceBracketPodium] replaces them).
  Future<List<int>> setBracketBout(TournamentBracket b, String bout, BoutResult? result) async {
    await repo.setBracketBout(b.id, bout, result);
    return _afterBracketChange(b.tournamentId, b.category, b);
  }

  /// "Thư ký sàn" accounts of [tournamentId], for those who manage it.
  Future<List<MatAccount>> matAccounts(String tournamentId) => repo.matAccounts(tournamentId);
  Future<String> createMatAccount(String tournamentId, int mat, String password) => repo.createMatAccount(tournamentId, mat, password);
  Future<void> resetMatAccountPassword(String userId, String password) => repo.resetMatAccountPassword(userId, password);
  Future<void> removeMatAccount(String userId) => repo.removeMatAccount(userId);

  /// Replaces results entered by hand with the medals of [b]'s bracket (its managers).
  Future<void> forceBracketPodium(TournamentBracket b) async {
    final now = bracketOf(b.tournamentId, b.category) ?? b;
    await repo.syncBracketPodium(now.id, _podiumOf(now), force: true);
    results = await repo.tournamentResults().catchError((_) => results);
    notifyListeners();
  }

  /// A master's own first-round positions; null goes back to the draw.
  Future<void> arrangeBracket(TournamentBracket b, List<int?>? slots) async {
    await repo.arrangeBracket(b.id, slots);
    await _afterBracketChange(b.tournamentId, b.category, b);
  }

  Future<void> setBracketMode(TournamentBracket b, BracketMode mode) async {
    await repo.setBracketMode(b.id, mode);
    await _afterBracketChange(b.tournamentId, b.category, b);
  }

  /// Whether [tournamentId]'s brackets are shown to its units.
  bool bracketsPublished(String? tournamentId) =>
      bracketInfos.any((b) => b.tournamentId == tournamentId && b.publishedAt != null);

  /// "Công bố sơ đồ" / "Ẩn sơ đồ" for every bracket of [tournamentId].
  Future<void> setBracketsPublished(String tournamentId, bool published) async {
    await repo.setBracketsPublished(tournamentId, published);
    await loadBrackets(tournamentId);
    bracketInfos = await repo.bracketInfos().catchError((_) => bracketInfos);
    notifyListeners();
  }

  Future<void> deleteBracket(TournamentBracket b) async {
    // the medals it wrote go first, while the bracket is still there
    if (b.play.finalDecided) {
      await repo.syncBracketPodium(b.id, const {});
      results = await repo.tournamentResults().catchError((_) => results);
    }
    await repo.deleteBracket(b.id);
    await loadBrackets(b.tournamentId);
    bracketInfos = await repo.bracketInfos().catchError((_) => bracketInfos);
    notifyListeners();
  }

  Future<List<int>> _afterBracketChange(String tournamentId, String category, TournamentBracket? before) async {
    await loadBrackets(tournamentId);
    bracketInfos = await repo.bracketInfos().catchError((_) => bracketInfos);
    try {
      return await _syncPodium(tournamentId, category, before, bracketOf(tournamentId, category));
    } finally {
      notifyListeners();
    }
  }

  /// Place → entrant index of a decided bracket's podium; empty while the final is not decided.
  Map<int, int> _podiumOf(TournamentBracket b) {
    final play = b.play;
    if (!play.finalDecided) return const {};
    return {
      for (var place = 1; place <= 4; place++) place: ?play.podium[place],
    };
  }

  /// Writes the medals of a bracket into its category's results once the final has a winner, and
  /// takes them out when the final is undone or the bracket drawn again (the server,
  /// sync_bracket_podium, so a mat account's final writes them too). Results entered by hand stay:
  /// the places kept are returned. Categories whose final was never decided are left alone.
  Future<List<int>> _syncPodium(String tournamentId, String category, TournamentBracket? before, TournamentBracket? after) async {
    final decided = after?.play.finalDecided ?? false;
    if (after == null || (!decided && !(before?.play.finalDecided ?? false))) return const [];
    final kept = await repo.syncBracketPodium(after.id, _podiumOf(after));
    results = await repo.tournamentResults().catchError((_) => results);
    return kept;
  }

  /// Writes medals into member profiles and issues QR certificates; returns how many.
  Future<int> publishTournamentResults(String tournamentId) async {
    final n = await repo.publishTournamentResults(tournamentId);
    await refresh();
    return n;
  }

  /// Undoes [publishTournamentResults] (a mistaken update): medals out of the profiles, certificates
  /// revoked; the results stay. Returns how many certificates were revoked.
  Future<int> unpublishTournamentResults(String tournamentId) async {
    final n = await repo.unpublishTournamentResults(tournamentId);
    await refresh();
    return n;
  }

  /// When each achievement certificate was printed onto the forms, per tournament and print key.
  /// Loaded when "In lên phôi" opens; null for a tournament not loaded yet.
  final Map<String, Map<String, DateTime>> _certificatePrints = {};

  Map<String, DateTime>? certificatePrintsOf(String? tournamentId) => _certificatePrints[tournamentId];

  Future<void> loadCertificatePrints(String tournamentId) async {
    _certificatePrints[tournamentId] = await repo.certificatePrints(tournamentId);
    notifyListeners();
  }

  /// A print run was sent to the printer (or downloaded): [keys] are no longer ticked by default.
  Future<void> markCertificatesPrinted(String tournamentId, Iterable<String> keys) async {
    await repo.markCertificatesPrinted(tournamentId, keys);
    await loadCertificatePrints(tournamentId);
  }

  Future<void> unmarkCertificatesPrinted(String tournamentId, Iterable<String> keys) async {
    await repo.unmarkCertificatesPrinted(tournamentId, keys);
    await loadCertificatePrints(tournamentId);
  }

  Future<TournamentStats> tournamentStats(String id) => repo.tournamentStats(id);

  // ------------------------------------------------------------ tournament requests and decision numbers

  DecisionNumber? decisionById(String? id) => id == null ? null : decisionNumbers.where((d) => d.id == id).firstOrNull;

  Future<void> _reloadRequests() async {
    tournamentRequests = await repo.tournamentRequests();
    if (canViewDecisionBook) decisionNumbers = await repo.decisionNumbers();
    notifyListeners();
  }

  Future<void> saveTournamentRequest(TournamentRequest r) async {
    await repo.saveTournamentRequest(r);
    await _reloadRequests();
  }

  Future<void> deleteTournamentRequest(String id) async {
    await repo.deleteTournamentRequest(id);
    await _reloadRequests();
  }

  Future<TournamentRequest> decideTournamentRequest(String id, {required bool approve, String? reason, DateTime? date}) async {
    final r = await repo.decideTournamentRequest(id, approve: approve, reason: reason, date: date);
    await _reloadRequests();
    return r;
  }

  Future<void> linkTournamentRequest(String id, String tournamentId) async {
    await repo.linkTournamentRequest(id, tournamentId);
    await _reloadRequests();
  }

  Future<int?> decisionSeriesNext(int year) => repo.decisionSeriesNext(year);

  List<TournamentReferee> refereesOf(String? tournamentId) => tournamentReferees[tournamentId] ?? const [];

  Future<void> _reloadReferees() async {
    referees = (await repo.referees())..sort((a, b) => compareVi(a.fullName, b.fullName));
    notifyListeners();
  }

  Future<void> saveReferee(Referee r) async {
    await repo.saveReferee(r);
    await _reloadReferees();
  }

  Future<void> deleteReferee(Referee r) async {
    await repo.deleteReferee(r.id!);
    await _reloadReferees();
  }

  Future<void> saveTournamentReferees(String tournamentId, List<TournamentReferee> people) async {
    await repo.saveTournamentReferees(tournamentId, people);
    tournamentReferees = {...tournamentReferees, tournamentId: people};
    notifyListeners();
  }

  TournamentReport? reportOf(String? tournamentId) => tournamentReports.where((r) => r.tournamentId == tournamentId).firstOrNull;

  /// Reports the federation received, the latest first.
  List<TournamentReport> get sentReports =>
      [for (final r in tournamentReports) if (r.sent != null) r]..sort((a, b) => (b.sentAt ?? DateTime(0)).compareTo(a.sentAt ?? DateTime(0)));

  /// Keeps the draft of a report, or also sends it to the federation, then deletes the pictures
  /// neither copy uses any more ([uploaded]: those added since the last save).
  Future<void> saveTournamentReport(String tournamentId, ReportContent content, {bool send = false, Set<String> uploaded = const {}}) async {
    final before = {...?reportOf(tournamentId)?.photoPaths, ...uploaded};
    await repo.saveTournamentReport(tournamentId, content, send: send);
    tournamentReports = await repo.tournamentReports();
    notifyListeners();
    final kept = reportOf(tournamentId);
    if (kept != null) await repo.removeDocumentFiles(before.difference(kept.photoPaths).toList());
  }

  Future<String> uploadReportPhoto(String tournamentId, PickedFile file) => repo.uploadReportPhoto(tournamentId, file);
  Future<Uint8List?> documentBytes(String path) => repo.documentBytes(path);
  Future<void> discardReportPhotos(Iterable<String> paths) => repo.removeDocumentFiles(paths.toList());

  Future<TournamentDecisions> tournamentDecisionsOf(String tournamentId) => repo.tournamentDecisions(tournamentId);

  /// Saves a federation tournament's decisions; its "Số quyết định tổ chức" follows.
  Future<void> saveTournamentDecisions(String tournamentId, TournamentDecisions d) async {
    await repo.saveTournamentDecisions(tournamentId, d);
    tournaments = await repo.tournaments();
    notifyListeners();
  }

  /// The next number of [year] for a decision; a decision numbered before keeps its number.
  Future<DecisionNumber> issueDecisionNumber(String kind, String? refId, String title, int year) async {
    final d = await repo.issueDecisionNumber(kind, refId, title, year);
    decisionNumbers = await repo.decisionNumbers();
    notifyListeners();
    return d;
  }

  Future<void> setDecisionSeries(int year, int next) async {
    await repo.setDecisionSeries(year, next);
    notifyListeners();
  }

  Future<void> renumberDecision(String id, int number) async {
    await repo.renumberDecision(id, number);
    decisionNumbers = await repo.decisionNumbers();
    notifyListeners();
  }

  // ------------------------------------------------------------ backup

  static const _backupKey = 'karatelamdong.lastBackup';

  /// Only masters back up the data: they read every table.
  bool get canBackup => isMaster;

  /// When this computer last downloaded a backup (kept on the computer, like the printer offset).
  DateTime? get lastBackup => DateTime.tryParse(readLocal(_backupKey) ?? '');

  /// Reads every table of [kBackupTables], one after the other; a table that cannot be read is
  /// kept with its error, so the rest still make the backup.
  Future<List<BackupTable>> readBackup({void Function(int done, int total)? onProgress}) async {
    final out = <BackupTable>[];
    for (final name in kBackupTables) {
      try {
        out.add(BackupTable(name, await repo.backupRows(name)));
      } catch (e) {
        out.add(BackupTable(name, const [], error: '$e'));
      }
      onProgress?.call(out.length, kBackupTables.length);
    }
    return out;
  }

  /// Notes that this computer downloaded a backup at [at].
  void markBackedUp(DateTime at) {
    writeLocal(_backupKey, at.toIso8601String());
    notifyListeners();
  }

  // ------------------------------------------------------------ certificate forms

  static const _printOffsetKey = 'karatelamdong.certificateOffset';

  /// How far this computer's printer shifts the page, in mm to the right and down; kept on the
  /// computer, since every printer feeds the paper a little differently.
  (double, double) get certificateOffset {
    final parts = (readLocal(_printOffsetKey) ?? '').split(';');
    double read(int i) => parts.length == 2 ? (double.tryParse(parts[i]) ?? 0).clamp(-30.0, 30.0) : 0;
    return (read(0), read(1));
  }

  set certificateOffset((double, double) v) {
    writeLocal(_printOffsetKey, '${v.$1};${v.$2}');
    notifyListeners();
  }

  /// Saves where the site prints on [t]'s certificate forms, and the form picture; a picture
  /// replaced or removed is deleted.
  Future<void> saveCertificateSetup(Tournament t, CertificatePrintLayout layout, String? formPath) async {
    await repo.saveCertificateSetup(t.id!, layout, formPath);
    final old = t.certificateFormPath;
    if (old != null && old != formPath) await repo.removeDocumentFiles([old]);
    tournaments = [
      for (final x in tournaments)
        x.id == t.id
            ? x.copyWith(certificatePrint: layout, certificateFormPath: formPath, clearCertificateForm: formPath == null)
            : x,
    ];
    notifyListeners();
  }

  /// Whether this session sees [t]'s results and medal standings: always, unless the tournament's staff
  /// keep them for the award ceremony; its owners, edit and view grantees still see them.
  bool canSeeMedalTally(Tournament t) => !t.medalTallyHidden || canViewTournament(t.id);

  /// 7 days after [t] ended its results are kept from everyone but masters (the server keeps them back
  /// too); profiles, certificates and the member search keep the medals.
  bool resultsArchived(Tournament t) => !isMaster && t.resultsArchivedAt(clock());

  /// Keeps [t]'s medal standings from visitors and clubs, or shows them again.
  /// "Lịch thi đấu" by tournament, read when shown: null when none is saved or this account may not see
  /// it yet (not published, and not the tournament's staff).
  final Map<String, TournamentSchedule?> _schedules = {};

  TournamentSchedule? scheduleOf(String? tournamentId) => tournamentId == null ? null : _schedules[tournamentId];
  bool scheduleLoaded(String? tournamentId) => _schedules.containsKey(tournamentId);

  Future<TournamentSchedule?> loadSchedule(String tournamentId) async {
    final TournamentSchedule? s;
    try {
      s = await repo.tournamentSchedule(tournamentId);
    } catch (_) {
      // read as "no schedule", so the page does not wait for it (also while the table is missing)
      _schedules[tournamentId] = null;
      notifyListeners();
      rethrow;
    }
    _schedules[tournamentId] = s;
    notifyListeners();
    return s;
  }

  /// Entries per category of [t] as this account reads them (the whole tournament for its staff).
  Map<String, int> scheduleEntriesOf(Tournament t) => scheduleEntries(t, registrations);

  /// Categories of [t] that share athletes, which may not run at the same time.
  Map<String, Set<String>> scheduleClashesOf(Tournament t) => scheduleClashes(t, registrations);

  /// Saves [s] with the figures and times of now, so visitors see what the staff see.
  Future<void> saveSchedule(Tournament t, TournamentSchedule s) async {
    final snapshot = s.withSnapshot(scheduleTimeline(t, scheduleEntriesOf(t), s, clashes: scheduleClashesOf(t)));
    await repo.saveTournamentSchedule(snapshot);
    _schedules[t.id!] = snapshot.copyWith(publishedAt: _schedules[t.id]?.publishedAt);
    notifyListeners();
  }

  Future<void> setSchedulePublished(Tournament t, bool published) async {
    await repo.setSchedulePublished(t.id!, published);
    await loadSchedule(t.id!);
  }

  Future<void> setMedalTallyHidden(Tournament t, bool hidden) async {
    await repo.setMedalTallyHidden(t.id!, hidden);
    tournaments = [for (final x in tournaments) x.id == t.id ? x.copyWith(medalTallyHidden: hidden) : x];
    notifyListeners();
  }

  /// Picture of [t]'s blank certificate form, private; returns its path (saved with the layout).
  Future<String> uploadCertificateForm(Tournament t, PickedFile file) => repo.uploadCertificateForm(t.id!, file);

  /// Deletes a form picture uploaded but not saved.
  Future<void> discardCertificateForm(String path) => repo.removeDocumentFiles([path]);

  Future<String?> certificateFormUrl(String path) => repo.documentUrl(path);

  /// The federation's own forms as saved (belt certificate, Thủ khoa certificate of merit).
  Map<CertificateFormKind, CertificateFormSetting> certificateForms = {};

  CertificateFormSetting certificateFormOf(CertificateFormKind kind) =>
      certificateForms[kind] ?? CertificateFormSetting.standard(kind);

  /// Reads the federation's forms; called when a print window opens.
  Future<void> loadCertificateForms() async {
    certificateForms = {for (final f in await repo.certificateForms()) f.kind: f};
    notifyListeners();
  }

  /// Saves where the site prints on one of the federation's forms, and its picture; a picture
  /// replaced or removed is deleted.
  Future<void> saveCertificateForm(CertificateFormKind kind, CertificatePrintLayout layout, String? formPath) async {
    await repo.saveCertificateForm(kind, layout, formPath);
    final old = certificateFormOf(kind).formPath;
    if (old != null && old != formPath) await repo.removeDocumentFiles([old]);
    certificateForms = {...certificateForms, kind: CertificateFormSetting(kind: kind, layout: layout, formPath: formPath)};
    notifyListeners();
  }

  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file) =>
      repo.uploadFederationCertificateForm(kind, file);

  /// Next number of the federation's belt certificate series in [year] (null: not set yet).
  Future<int?> certificateSeriesNext(int year) => repo.certificateSeriesNext(year);

  Future<void> setCertificateSeries(int year, int next) => repo.setCertificateSeries(year, next);

  /// Numbers the belt certificates [codes] printed for the first time, in that order; returns the
  /// number of every code, and reloads the certificates.
  Future<Map<String, int>> numberBeltCertificates(List<String> codes, int year) async {
    final numbers = await repo.numberBeltCertificates(codes, year);
    certificates = await repo.certificates();
    notifyListeners();
    return numbers;
  }

  /// The decision recognising [exam]'s results, as printed on its certificates.
  Future<void> saveExamRecognition(BeltExam exam, String? number, DateTime? date) async {
    final no = number?.trim();
    if ((no ?? '') == (exam.recognitionNo ?? '') && date == exam.recognitionDate) return;
    await repo.saveExamRecognition(exam.id!, no, date);
    beltExams = [
      for (final e in beltExams)
        e.id == exam.id
            ? BeltExam(
                id: e.id,
                name: e.name,
                examDate: e.examDate,
                location: e.location,
                examTime: e.examTime,
                commune: e.commune,
                decisionNo: e.decisionNo,
                registrationDeadline: e.registrationDeadline,
                note: e.note,
                clubId: e.clubId,
                guestClubIds: e.guestClubIds,
                status: e.status,
                resultsDue: e.resultsDue,
                confirmedAt: e.confirmedAt,
                adminNote: e.adminNote,
                recognitionNo: no == null || no.isEmpty ? null : no,
                recognitionDate: date,
                judges: e.judges,
                proposedJudges: e.proposedJudges,
                entryFee: e.entryFee,
                createdAt: e.createdAt,
              )
            : e,
    ];
    notifyListeners();
  }

  /// The judging board of [exam] and the number of the decision forming it.
  Future<void> saveExamBoard(BeltExam exam, List<ExamJudge> judges, String? decisionNo) async {
    final no = decisionNo?.trim();
    await repo.saveExamBoard(exam.id!, judges, no);
    beltExams = [
      for (final e in beltExams)
        if (e.id != exam.id)
          e
        else
          BeltExam(
            id: e.id,
            name: e.name,
            examDate: e.examDate,
            location: e.location,
            examTime: e.examTime,
            commune: e.commune,
            decisionNo: no == null || no.isEmpty ? null : no,
            registrationDeadline: e.registrationDeadline,
            note: e.note,
            clubId: e.clubId,
            guestClubIds: e.guestClubIds,
            status: e.status,
            resultsDue: e.resultsDue,
            confirmedAt: e.confirmedAt,
            adminNote: e.adminNote,
            recognitionNo: e.recognitionNo,
            recognitionDate: e.recognitionDate,
            judges: judges,
            proposedJudges: e.proposedJudges,
            entryFee: e.entryFee,
            createdAt: e.createdAt,
          ),
    ];
    notifyListeners();
  }

  // ------------------------------------------------------------ staff, club accounts, board

  Future<void> createStaff(String login, String password, StaffRole role, {String? zalo, String? tournamentId}) =>
      _run(() => repo.createStaff(login, password, role, zalo: zalo, tournamentId: tournamentId));
  Future<void> updateStaff(String userId, {required String? zalo, required String? tournamentId}) =>
      _run(() => repo.updateStaff(userId, zalo: zalo, tournamentId: tournamentId));
  Future<void> setStaffRole(String userId, StaffRole role) => _run(() => repo.setStaffRole(userId, role));
  Future<void> removeStaff(String userId) => _run(() => repo.removeStaff(userId));

  /// New password for any staff or club account (shown once to the master, never stored).
  Future<void> resetPassword(String userId, String password) => repo.resetPassword(userId, password);

  Future<void> updateCoach(
    String userId, {
    bool? active,
    String? clubId,
    String? fullName,
    String? phone,
    MemberPosition? position,
  }) =>
      _run(() => repo.updateCoach(userId, active: active, clubId: clubId, fullName: fullName, phone: phone, position: position));
  Future<void> removeCoach(String userId) => _run(() => repo.removeCoach(userId));

  // ------------------------------------------------------------ tournament accounts and unit names

  /// The panel keeps its own list; [coaches] (masters) drops a removed account too.
  Future<List<Coach>> tournamentAccounts(String tournamentId) => repo.tournamentAccounts(tournamentId);
  Future<void> setTournamentAccountActive(String userId, bool active) => repo.setTournamentAccountActive(userId, active);
  Future<void> removeTournamentAccount(String userId) async {
    await repo.removeTournamentAccount(userId);
    coaches = [for (final c in coaches) if (c.userId != userId) c];
    notifyListeners();
  }

  /// Saves the unit name of [clubId] in [t] (empty = the club's name). Results carry it, so they
  /// are read again.
  Future<void> setUnitName(Tournament t, String clubId, String? name) async {
    final v = await repo.setTournamentUnitName(t.id!, clubId, name);
    final key = '${t.id}|$clubId';
    if (v == clubName(clubId)) {
      tournamentUnits.remove(key);
    } else {
      tournamentUnits[key] = v;
    }
    results = await repo.tournamentResults().catchError((_) => results);
    notifyListeners();
  }

  /// Short-lived link to a club official's qualification file.
  Future<String?> officialFileUrl(String path) => repo.documentUrl(path);

  // ------------------------------------------------------------ Trưởng CLB of several clubs

  Future<void> _reloadHeadClubs() async {
    headClubs = await repo.myHeadClubs();
    notifyListeners();
  }

  /// Asks the federation to add a club typed in by name, with its founding decision: a new
  /// [file] (PDF or photo), or [existingPath], the decision already sent with the profile.
  Future<void> addHeadClub(String name, {PickedFile? file, String? existingPath, String? commune}) async {
    final path = file != null ? await repo.uploadProfileFile(file) : existingPath;
    if (path == null && !(myProfile?.isLost(ProfileFile.decision) ?? false)) throw const AppException('Vui lòng tải quyết định thành lập của câu lạc bộ.');
    try {
      await repo.requestHeadClub(name, path, commune: commune);
    } catch (_) {
      if (file != null) await repo.removeDocumentFiles([path!]);
      rethrow;
    }
    await _reloadHeadClubs();
  }

  /// Deletes a founding-decision file: old photos are in the athlete-files bucket.
  Future<void> _removeHeadFile(String path) =>
      isProfileDocumentPath(path) ? repo.removeDocumentFiles([path]) : repo.removeImages([path]);

  /// Replaces the founding decision of one of the account's clubs (it waits for a new check).
  Future<void> setHeadClubDecision(HeadClub link, PickedFile file) async {
    final path = await repo.uploadProfileFile(file);
    final String? old;
    try {
      old = await repo.setHeadClubDecision(link.id, path);
    } catch (_) {
      await repo.removeDocumentFiles([path]);
      rethrow;
    }
    if (old != null && old != path) await _removeHeadFile(old);
    await _reloadHeadClubs();
  }

  /// Drops a club (not the current one) from the account.
  Future<void> removeHeadClub(HeadClub link) async {
    final path = await repo.removeHeadClub(link.id);
    if (path != null) await _removeHeadFile(path);
    await _reloadHeadClubs();
  }

  /// Works on another approved club: every club page reloads for it.
  Future<void> switchHeadClub(String clubId) async {
    await repo.switchHeadClub(clubId);
    adminClubId = null;
    await refresh();
  }

  /// Master / accountant: approves a typed-in club (linked to [clubId] or created as [name])
  /// or rejects it with [note].
  Future<void> reviewHeadClub(HeadClub link, {required bool approve, String? clubId, String? name, String? note}) =>
      _run(() => repo.reviewHeadClub(link.id, approve: approve, clubId: clubId, name: name, note: note));

  /// Master / accountant: the founding decision of a club is right, or not ([note] says why).
  Future<void> confirmHeadDecision(HeadClub link, {required bool confirm, String? note}) =>
      _run(() => repo.confirmHeadDecision(link.id, confirm: confirm, note: note));

  /// Short-lived link to a founding decision, a profile paper or a qualification file of a profile.
  Future<String?> profileFileUrl(String path) => repo.documentUrl(path);

  // ------------------------------------------------------------ club accounts' own profiles

  /// Saves the own profile. [portrait], [papers] and [addFiles] are uploaded first; [draft] holds
  /// the stored files still wanted. Files the profile no longer uses are deleted. The club typed in
  /// with it ([AccountProfile.clubName]) is sent too, with the same founding decision.
  Future<void> saveMyProfile(
    AccountProfile draft, {
    PickedImage? portrait,
    Map<ProfileFile, PickedFile> papers = const {},
    List<PickedFile> addFiles = const [],
  }) async {
    final uploaded = <String>[];
    final oldDecision = myProfile?.files[ProfileFile.decision];
    final AccountProfile sent;
    try {
      sent = await _uploadProfileFiles(draft, portrait, papers, addFiles, uploaded);
      final unused = await repo.saveMyProfile(sent);
      // the "Lưu tạm" is done with: its files the profile does not use go too
      final kept = myProfileDraft;
      if (kept != null) {
        await repo.deleteMyProfileDraft().catchError((_) {});
        myProfileDraft = null;
      }
      final gone = {...unused, ..._draftOnlyFiles(kept, sent)};
      if (gone.isNotEmpty) await repo.removeDocumentFiles([...gone]).catchError((_) {});
    } catch (_) {
      if (uploaded.isNotEmpty) await repo.removeDocumentFiles(uploaded).catchError((_) {});
      rethrow;
    }
    // the profile is sent from here on: a club that fails is told, not undone
    Object? clubProblem;
    try {
      await _sendClubsWithProfile(sent, oldDecision);
    } catch (e) {
      clubProblem = e;
    }
    // the account's name follows the profile
    await refresh();
    if (clubProblem != null) {
      throw AppException('Đã gửi hồ sơ, nhưng chưa gửi được câu lạc bộ: ${AppException.from(clubProblem).message}');
    }
  }

  /// The club typed in with the profile, and a waiting club whose founding decision was the
  /// profile's old one: it follows the new one.
  Future<void> _sendClubsWithProfile(AccountProfile sent, String? oldDecision) async {
    final decision = sent.files[ProfileFile.decision];
    if (!isHeadAccount || (decision == null && !sent.isLost(ProfileFile.decision))) return;
    if (decision != null && oldDecision != decision) {
      for (final h in headClubs) {
        if (!h.pending || h.decisionPath != oldDecision) continue;
        final old = await repo.setHeadClubDecision(h.id, decision);
        if (old != null && old != decision) await _removeHeadFile(old);
      }
    }
    final name = sent.clubName?.trim() ?? '';
    if (isClubless && name.isNotEmpty && !headClubs.any((h) => h.pending || h.approved)) {
      await repo.requestHeadClub(name, decision, commune: sent.clubCommune);
    }
  }

  /// The club came without its founding decision because the Trưởng CLB reported it lost.
  bool decisionLost(HeadClub link) {
    if (link.decisionPath != null) return false;
    final profile = clubPeople.where((p) => p.isHead && p.userId == link.userId).firstOrNull?.profile ??
        (headClubs.any((h) => h.id == link.id) ? myProfile : null);
    return profile?.isLost(ProfileFile.decision) ?? false;
  }

  /// Clubs waiting for review whose Trưởng CLB profile waits too: they are checked together.
  List<HeadClub> clubsWithProfile(String userId) => [for (final h in headClubRequests) if (h.pending && h.userId == userId) h];

  /// Clubs waiting for review on their own: the Trưởng CLB's profile is not waiting or turned down.
  List<HeadClub> get clubsToReview {
    final held = {
      for (final p in clubPeople)
        if (p.isHead && (p.profileState == ProfileState.pending || p.profileState == ProfileState.rejected)) p.userId,
    };
    return [for (final h in headClubRequests) if (h.pending && !held.contains(h.userId)) h];
  }

  /// "Lưu tạm": keeps the own profile as typed so far, files uploaded, without sending it and
  /// without any required field. The federation does not see it; the form opens from it next time.
  Future<void> saveMyProfileDraft(
    AccountProfile draft, {
    PickedImage? portrait,
    Map<ProfileFile, PickedFile> papers = const {},
    List<PickedFile> addFiles = const [],
  }) async {
    final uploaded = <String>[];
    try {
      final kept = await _uploadProfileFiles(draft, portrait, papers, addFiles, uploaded);
      final previous = myProfileDraft;
      myProfileDraft = await repo.saveMyProfileDraft(kept);
      // files of the previous "Lưu tạm" replaced since
      final gone = _draftOnlyFiles(previous, kept);
      if (gone.isNotEmpty) await repo.removeDocumentFiles(gone).catchError((_) {});
    } catch (_) {
      if (uploaded.isNotEmpty) await repo.removeDocumentFiles(uploaded).catchError((_) {});
      rethrow;
    }
    notifyListeners();
  }

  /// Drops the own "Lưu tạm" and the files only it used.
  Future<void> discardMyProfileDraft() => _run(() async {
        final kept = myProfileDraft;
        if (kept == null) return;
        await repo.deleteMyProfileDraft();
        myProfileDraft = null;
        final gone = _draftOnlyFiles(kept, null);
        if (gone.isNotEmpty) await repo.removeDocumentFiles(gone).catchError((_) {});
      });

  /// Uploads what was picked in the profile form; returns [draft] with the stored paths.
  Future<AccountProfile> _uploadProfileFiles(
    AccountProfile draft,
    PickedImage? portrait,
    Map<ProfileFile, PickedFile> papers,
    List<PickedFile> addFiles,
    List<String> uploaded,
  ) async {
    Future<String> upload(PickedFile f) async {
      final path = await repo.uploadProfileFile(f);
      uploaded.add(path);
      return path;
    }

    final portraitPath = portrait == null
        ? draft.portraitPath
        : await upload(PickedFile(portrait.bytes, 'chan-dung.${_portraitExtension(portrait.mimeType)}', portrait.mimeType));
    final files = {...draft.files};
    for (final MapEntry(key: kind, value: file) in papers.entries) {
      files[kind] = await upload(file);
    }
    final quals = [...draft.qualificationPaths];
    for (final f in addFiles) {
      if (quals.length >= AccountProfile.maxQualificationFiles) break;
      quals.add(await upload(f));
    }
    return draft.withFiles(portraitPath: portraitPath, files: files, qualificationPaths: quals);
  }

  /// Files of the "Lưu tạm" [draft] that neither [next] nor the profile sent use, nor a club's
  /// founding decision.
  List<String> _draftOnlyFiles(ProfileDraft? draft, AccountProfile? next) {
    if (draft == null) return const [];
    final used = {...?next?.filePaths, ...?myProfile?.filePaths, for (final h in headClubs) ?h.decisionPath};
    return [for (final p in draft.profile.filePaths) if (!used.contains(p)) p];
  }

  /// The documents bucket takes JPEG, PNG and WebP pictures.
  static String _portraitExtension(String mimeType) => switch (mimeType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };

  /// Master / accountant: verifies a Trưởng CLB profile, or turns it down with [note].
  Future<void> reviewProfile(String userId, {required bool approve, String? note}) =>
      _run(() => repo.reviewProfile(userId, approve: approve, note: note));

  /// Saves the federation's copy of [userId]'s papers: the stored files still wanted ([keep]),
  /// the new ones ([add], uploaded first) and the [note]. Files no longer used are deleted.
  Future<void> saveHeadPaperCopy(
    String userId, {
    required Map<ProfileFile, String> keep,
    Map<ProfileFile, PickedFile> add = const {},
    String? note,
  }) async {
    final files = {...keep};
    final trimmed = note?.trim();
    note = trimmed == null || trimmed.isEmpty ? null : trimmed;
    final uploaded = <String>[];
    final List<String> unused;
    try {
      for (final MapEntry(key: kind, value: file) in add.entries) {
        final path = await repo.uploadHeadPaperCopyFile(userId, file);
        uploaded.add(path);
        files[kind] = path;
      }
      // the server says which files the copy no longer uses (it may be kept on a Trưởng CLB record)
      unused = await repo.saveHeadPaperCopy(HeadPaperCopy(userId: userId, files: files, note: note));
    } catch (_) {
      if (uploaded.isNotEmpty) await repo.removeDocumentFiles(uploaded).catchError((_) {});
      rethrow;
    }
    if (unused.isNotEmpty) await repo.removeDocumentFiles(unused).catchError((_) {});
    await _reloadHeadPapers(userId, files, note);
    await loadImageUrls(files.values);
    notifyListeners();
  }

  /// The copies (and the records, which hold the linked ones) again after a save.
  Future<void> _reloadHeadPapers(String userId, Map<ProfileFile, String> files, String? note) async {
    try {
      headPaperCopies = {for (final c in await repo.headPaperCopies()) c.userId: c};
    } catch (_) {
      // saved; the list catches up at the next refresh
      final old = headPaperCopies[userId];
      final copy = HeadPaperCopy(userId: userId, files: files, note: note, updatedAt: clock(), recordId: old?.recordId);
      headPaperCopies = {...headPaperCopies, userId: copy}..removeWhere((_, c) => c.isEmpty && c.recordId == null);
    }
    if (canViewHeadInvites) headInvites = await repo.headInvites().catchError((_) => headInvites);
  }

  /// The person behind [userId] in the staff's list (null: not a club account).
  ClubPerson? personById(String? userId) => clubPeople.where((p) => p.userId == userId).firstOrNull;

  /// Club accounts working for [clubId] (the head's account may be on another of its clubs).
  List<ClubPerson> staffOfClub(String clubId, {bool forHead = false}) => [
        for (final p in forHead ? myClubStaff : clubPeople)
          if (p.account.clubId == clubId && !p.isHead) p,
      ];

  // ------------------------------------------------------------ the federation's Trưởng CLB records

  /// Adds a Trưởng CLB record ([existing] null) or changes a free one: name, phone, the stored
  /// papers still wanted ([keep]), the new ones ([add], uploaded first) and the [note]. Files no
  /// longer used are deleted. Returns the login of the account the record was linked to at once
  /// (a Trưởng CLB who already had an account with this name and phone), or null.
  Future<String?> saveHeadInvite({
    HeadInvite? existing,
    required String fullName,
    required String phone,
    Map<ProfileFile, String> keep = const {},
    Map<ProfileFile, PickedFile> add = const {},
    String? note,
  }) async {
    final files = {...keep};
    final uploaded = <String>[];
    final HeadInviteSaved saved;
    try {
      for (final MapEntry(key: kind, value: file) in add.entries) {
        final path = await repo.uploadHeadInviteFile(file);
        uploaded.add(path);
        files[kind] = path;
      }
      saved = await repo.saveHeadInvite(id: existing?.id, fullName: fullName, phone: phone, files: files, note: note);
    } catch (_) {
      if (uploaded.isNotEmpty) await repo.removeDocumentFiles(uploaded).catchError((_) {});
      rethrow;
    }
    if (saved.unused.isNotEmpty) await repo.removeDocumentFiles(saved.unused).catchError((_) {});
    headInvites = await repo.headInvites().catchError((_) => headInvites);
    if (saved.linkedEmail != null && canViewClubPeople) {
      headPaperCopies = {for (final c in await repo.headPaperCopies().catchError((_) => <HeadPaperCopy>[])) c.userId: c};
    }
    await loadImageUrls(files.values);
    notifyListeners();
    return saved.linkedEmail == null ? null : loginName(saved.linkedEmail!);
  }

  /// Removes a free record and its papers (a linked one is the account's "Bản liên đoàn lưu").
  Future<void> deleteHeadInvite(String id) async {
    final record = headInvites.where((i) => i.id == id).firstOrNull;
    await repo.deleteHeadInvite(id);
    if (record != null && !record.used && record.files.isNotEmpty) {
      await repo.removeDocumentFiles([...record.files.values]).catchError((_) {});
    }
    headInvites = [for (final i in headInvites) if (i.id != id) i];
    notifyListeners();
  }

  // ------------------------------------------------------------ HLV / trợ giảng of a Trưởng CLB

  Future<void> _reloadClubStaff() async {
    myClubStaff = await repo.myClubStaff();
    notifyListeners();
  }

  /// The Trưởng CLB creates the HLV or trợ giảng account of [clubId].
  Future<void> createClubStaff({
    required String clubId,
    required MemberPosition position,
    required String username,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    await repo.createClubStaff(
      clubId: clubId,
      position: position,
      username: username,
      password: password,
      fullName: fullName,
      phone: phone,
    );
    await _reloadClubStaff();
  }

  Future<void> resetClubStaffPassword(String userId, String password) => repo.resetClubStaffPassword(userId, password);

  Future<void> removeClubStaff(String userId) async {
    await repo.removeClubStaff(userId);
    await _reloadClubStaff();
  }

  // ------------------------------------------------------------ "Quản lý" of VIP clubs

  /// Masters: adds [months] months of VIP on [plan] to a Trưởng CLB account; 0 ends it.
  Future<void> setClubVip(String userId, int months, {VipPlan plan = VipPlan.basic}) async {
    final until = await repo.setClubVip(userId, months, plan: plan);
    clubVips = {...clubVips}..remove(userId);
    if (until != null) clubVips[userId] = ClubVip(userId: userId, expiresAt: until, plan: plan);
    notifyListeners();
  }

  Future<void> saveWebPaymentAccount(PaymentAccount account) async {
    await repo.saveWebPaymentAccount(account);
    webPaymentAccount = await repo.webPaymentAccount();
    notifyListeners();
  }

  Future<void> saveWebPrices(WebPrices prices) async {
    await repo.saveWebPrices(prices);
    webPrices = prices;
    notifyListeners();
  }

  /// The payment of a tournament request's website fee that still counts (waiting or confirmed).
  WebPayment? webPaymentOfRequest(String? requestId) =>
      webPayments.where((p) => p.requestId == requestId && requestId != null && p.status != WebPaymentStatus.rejected).firstOrNull;

  /// The VIP bill of [userId] (null: the signed-in club) a master has not looked at yet.
  WebPayment? waitingVipPayment([String? userId]) => webPayments
      .where((p) => p.kind == WebPaymentKind.vip && p.pending && (userId == null ? p.clubId == activeClubId : p.userId == userId))
      .firstOrNull;

  Future<void> _afterWebPayment() async {
    webPayments = await repo.webPayments();
    if (isMaster) clubVips = {for (final v in await repo.clubVips()) v.userId: v};
    notifyListeners();
  }

  Future<void> sendWebPayment(WebPaymentKind kind, {required PickedFile bill, required int amount, VipPlan? plan, int? months, String? requestId}) async {
    await repo.sendWebPayment(kind, clubId: activeClubId!, bill: bill, amount: amount, plan: plan, months: months, requestId: requestId);
    await _afterWebPayment();
  }

  Future<void> recordWebPayment(WebPaymentKind kind,
      {required int amount, String? userId, VipPlan? plan, int? months, String? requestId, String? note}) async {
    await repo.recordWebPayment(kind, amount: amount, userId: userId, plan: plan, months: months, requestId: requestId, note: note);
    await _afterWebPayment();
  }

  Future<void> decideWebPayment(String id, {required bool confirm, String? reason}) async {
    await repo.decideWebPayment(id, confirm: confirm, reason: reason);
    await _afterWebPayment();
  }

  /// Students (võ sinh) of [clubId] in list order: attendance and tuition are kept for them.
  List<Athlete> studentsOf(String? clubId) =>
      [for (final a in athletes) if (a.clubId == clubId && a.position == MemberPosition.student) a]..sort((a, b) => compareVi(a.fullName, b.fullName));

  /// Attendance rows of [clubId], with its schedule, and the tuition rows for those who keep them.
  Future<ClubBook> loadClubBook(String clubId) async {
    final tuition = canManageTuition;
    final rows = await Future.wait<Object?>([
      repo.attendance(clubId),
      repo.offDays(clubId),
      repo.studentTerms(clubId),
      tuition ? repo.tuitionRates(clubId) : Future.value(<TuitionRate>[]),
      tuition ? repo.tuitionPayments(clubId) : Future.value(<TuitionPayment>[]),
      tuition ? repo.clubPaymentAccount(clubId) : Future.value(),
      tuition ? repo.clubExamFees(clubId) : Future.value(<String, int>{}),
      tuition ? repo.clubExamPayments(clubId) : Future.value(<ClubExamPayment>[]),
    ]);
    return ClubBook(
      clubId: clubId,
      slots: contactFor(clubId)?.scheduleSlots ?? const [],
      marks: rows[0] as List<AttendanceEntry>,
      offDays: rows[1] as List<DateTime>,
      terms: rows[2] as List<StudentTerm>,
      rates: rows[3] as List<TuitionRate>,
      payments: rows[4] as List<TuitionPayment>,
      account: rows[5] as PaymentAccount?,
      examFees: rows[6] as Map<String, int>,
      examPayments: rows[7] as List<ClubExamPayment>,
    );
  }

  Future<void> setAttendance(String clubId, List<String> athleteIds, DateTime day, AttendanceMark? mark) =>
      repo.setAttendance(clubId, athleteIds, day, mark);
  Future<void> setOffDay(String clubId, DateTime day, bool off) => repo.setOffDay(clubId, day, off);
  Future<void> saveStudentTerm(StudentTerm term) => repo.saveStudentTerm(term);
  Future<void> saveClubPaymentAccount(String clubId, PaymentAccount account) => repo.saveClubPaymentAccount(clubId, account);
  Future<void> saveClubExamFee(String clubId, String examId, int amount) => repo.saveClubExamFee(clubId, examId, amount);

  /// What [e] pays the club. Back at the club's own fee and not paid, there is nothing to keep. [tuition] came in
  /// the same transfer: it is recorded too, and goes again when "paid" is taken back.
  Future<void> saveClubExamPayment(
    ClubBook book,
    BeltExamEntry e, {
    required int amount,
    required bool paid,
    List<TuitionPayment> tuition = const [],
  }) async {
    if (tuition.isNotEmpty) {
      // pressed again after a lost answer, or recorded on another device meanwhile: never twice
      final kept = await repo.tuitionPayments(book.clubId);
      final twice = [for (final p in tuition) if (kept.any((k) => k.athleteId == p.athleteId && k.covers(p.fromMonth))) p.periodLabel];
      if (twice.isNotEmpty) {
        throw AppException('Học phí tháng ${twice.join(', ')} đã được ghi nhận rồi. Hãy tải lại trang để xem.');
      }
    }
    if (!paid) {
      for (final p in book.paidWithExam(e)) {
        await repo.deleteTuitionPayment(p.id!);
      }
    }
    if (!paid && amount == (book.examFees[e.examId] ?? 0)) {
      await repo.deleteClubExamPayment(e.id!);
    } else {
      await repo.saveClubExamPayment(
          ClubExamPayment(entryId: e.id!, clubId: book.clubId, amount: amount, paidOn: paid ? book.today : null));
    }
    if (tuition.isNotEmpty) await repo.addTuitionPayments(tuition);
  }

  Future<void> saveTuitionRate(TuitionRate rate) => repo.saveTuitionRate(rate);
  Future<void> deleteTuitionRate(TuitionRate rate) => repo.deleteTuitionRate(rate.clubId, rate.fromMonth);
  Future<void> saveTuitionPayment(TuitionPayment payment) => repo.saveTuitionPayment(payment);
  Future<void> deleteTuitionPayment(TuitionPayment payment) => repo.deleteTuitionPayment(payment.id!);

  /// [addFiles] are new qualification files; [m]'s paths no longer listed are deleted.
  Future<void> saveBoardMember(
    BoardMember m, {
    PickedImage? photo,
    bool removePhoto = false,
    List<PickedFile> addFiles = const [],
  }) async {
    final path = photo != null
        ? await repo.uploadPublicImage(photo.bytes, photo.mimeType, folder: 'board')
        : (removePhoto ? null : m.photoPath);
    final uploaded = [for (final f in addFiles) await repo.uploadBoardFile(f)];
    final before = board.where((b) => b.id != null && b.id == m.id).firstOrNull?.qualificationPaths ?? const [];
    await _run(() => repo.saveBoardMember(BoardMember(
          id: m.id,
          fullName: m.fullName,
          title: m.title,
          workplace: m.workplace,
          phone: m.phone,
          photoPath: path,
          sortOrder: m.sortOrder,
          qualification: m.qualification,
          qualificationPaths: [...m.qualificationPaths, ...uploaded],
          birthYear: m.birthYear,
          residence: m.residence,
          ethnicity: m.ethnicity,
          religion: m.religion,
          hometown: m.hometown,
          education: m.education,
          occupation: m.occupation,
          standingCommittee: m.standingCommittee,
        )));
    await repo.removeDocumentFiles([for (final p in before) if (!m.qualificationPaths.contains(p)) p]);
  }

  /// Short-lived link to a board member's qualification file.
  Future<String?> boardFileUrl(String path) => repo.documentUrl(path);

  // ------------------------------------------------------------ legal documents

  /// Saves [d]; a new [file] replaces the old one (which is then deleted).
  Future<void> saveLegalDocument(LegalDocument d, {PickedFile? file}) async {
    var doc = d;
    if (file != null) doc = d.copyWith(filePath: await repo.uploadLegalFile(file), fileName: file.name);
    await _run(() => repo.saveLegalDocument(doc));
    if (file != null && d.id != null && d.filePath.isNotEmpty) await repo.removeDocumentFiles([d.filePath]);
  }

  Future<void> deleteLegalDocument(LegalDocument d) => _run(() => repo.deleteLegalDocument(d));
  Future<String?> legalFileUrl(LegalDocument d) => repo.documentUrl(d.filePath);

  // ------------------------------------------------------------ guide videos

  /// Saves [v]. A new [file] replaces the old file or link; a [link] replaces the old file or link.
  /// A file no longer used is deleted afterwards.
  Future<void> saveGuideVideo(GuideVideo v, {PickedFile? file, String? link}) async {
    var video = v;
    if (file != null) {
      final path = await repo.uploadGuideVideo(file);
      video = GuideVideo(id: v.id, title: v.title, note: v.note, videoPath: path, fileName: file.name, sortOrder: v.sortOrder, placement: v.placement);
    } else if (link != null) {
      video = GuideVideo(id: v.id, title: v.title, note: v.note, videoUrl: link.trim(), sortOrder: v.sortOrder, placement: v.placement);
    }
    try {
      await _run(() => repo.saveGuideVideo(video));
    } catch (_) {
      // the new file is of no use when the row was refused
      if (file != null && video.videoPath != null) await repo.removeGuideVideoFiles([video.videoPath!]);
      rethrow;
    }
    final old = v.videoPath;
    if (v.id != null && old != null && old != video.videoPath) await repo.removeGuideVideoFiles([old]);
  }

  Future<void> deleteGuideVideo(GuideVideo v) => _run(() => repo.deleteGuideVideo(v));
  String guideVideoUrl(GuideVideo v) => v.videoPath == null ? (v.videoUrl ?? '') : repo.guideVideoUrl(v.videoPath!);

  /// Guide videos listed at [placement], in their order.
  List<GuideVideo> guideVideosAt(GuideVideoPlacement placement) => [
        for (final v in guideVideos)
          if (v.placement == placement) v,
      ]..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : compareVi(a.title, b.title));

  // ------------------------------------------------------------ the papers' wording

  /// Masters and the office rewrite the papers; whoever views the exams' papers reads them.
  bool get canManageForms => canManageExams;
  bool get canViewForms => canViewExams;

  /// Rewrites passages of the site's papers; null puts one back to its original.
  Future<void> saveFormWording(Map<FormPassage, String?> changes) async {
    if (changes.isEmpty) return;
    await repo.saveFormWording(changes);
    formWording = await repo.formWording();
    notifyListeners();
  }

  // ------------------------------------------------------------ sponsors (masters)

  bool get canManageSponsors => isMaster;

  /// The banners everyone sees today, in order.
  List<Sponsor> get shownSponsors => [for (final s in sponsors) if (s.visibleAt(clock())) s];

  /// The banners this account sees on the page: a master also those being prepared (not ended).
  List<Sponsor> get sponsorsOnPage =>
      canManageSponsors ? [for (final s in sponsors) if (!s.ended(clock())) s] : shownSponsors;

  /// Saves [s], with a new [picture] when given; a replaced picture is deleted. A new one goes last.
  Future<void> saveSponsor(Sponsor s, {PickedImage? picture}) async {
    final old = s.id == null ? null : sponsors.where((x) => x.id == s.id).firstOrNull?.picturePath;
    final uploaded = picture == null ? null : await repo.uploadPublicImage(picture.bytes, picture.mimeType, folder: 'sponsors');
    var saved = uploaded == null ? s : s.copyWith(picturePath: () => uploaded);
    if (s.id == null) saved = saved.copyWith(sortOrder: sponsors.fold<int>(0, (m, x) => x.sortOrder >= m ? x.sortOrder + 1 : m));
    try {
      await _run(() => repo.saveSponsor(saved));
    } catch (_) {
      if (uploaded != null) await repo.removePublicImages([uploaded]);
      rethrow;
    }
    if (old != null && old != saved.picturePath) await repo.removePublicImages([old]);
  }

  Future<void> deleteSponsor(Sponsor s) async {
    await _run(() => repo.deleteSponsor(s.id!));
    if (s.picturePath != null) await repo.removePublicImages([s.picturePath!]);
  }

  /// Moves a banner one place up ([by] -1) or down (1).
  Future<void> moveSponsor(Sponsor s, int by) {
    final list = [...sponsors];
    final i = list.indexWhere((x) => x.id == s.id);
    if (i < 0 || i + by < 0 || i + by >= list.length) return Future.value();
    list.insert(i + by, list.removeAt(i));
    return _run(() async {
      for (final (n, x) in list.indexed) {
        if (x.sortOrder != n) await repo.saveSponsor(x.copyWith(sortOrder: n));
      }
    });
  }

  // ------------------------------------------------------------ home page (masters)

  /// The home slogan as masters set it; null goes back to the built-in one.
  Future<void> saveHomeSlogan(HomeSlogan? slogan) => _run(() => repo.saveHomeSlogan(slogan));

  /// Saves the home photos as arranged: [items] in order, each a saved path (`String`) or a new
  /// [PickedImage] (uploaded to public-media `hero/`), and the autoplay switch. Photos taken out of
  /// the list are deleted afterwards; new uploads are deleted again when the save is refused.
  Future<void> saveHeroPhotos(List<Object> items, {required bool autoplay}) async {
    final before = federation.heroImages;
    final added = <String>[];
    final paths = <String>[];
    try {
      for (final item in items) {
        if (item is String) {
          paths.add(item);
        } else if (item is PickedImage) {
          final path = await repo.uploadPublicImage(item.bytes, item.mimeType, folder: 'hero');
          added.add(path);
          paths.add(path);
        }
      }
      await _run(() => repo.saveHeroPhotos(paths, autoplay: autoplay));
    } catch (_) {
      await repo.removePublicImages(added);
      rethrow;
    }
    final removed = before.where((p) => !paths.contains(p)).toList();
    if (removed.isNotEmpty) await repo.removePublicImages(removed);
  }

  /// Uploads [file] as the portrait clip left of the home photos (null removes it); the previous
  /// file is deleted.
  Future<void> saveHomeClip(PickedFile? file) async {
    final old = federation.homeClipPath;
    final path = file == null ? null : await repo.uploadGuideVideo(file);
    try {
      await _run(() => repo.saveHomeClip(path));
    } catch (_) {
      if (path != null) await repo.removeGuideVideoFiles([path]);
      rethrow;
    }
    if (old != null && old != path) await repo.removeGuideVideoFiles([old]);
  }

  /// Public address of the home clip, null when there is none.
  String? get homeClipUrl => federation.homeClipPath == null ? null : repo.guideVideoUrl(federation.homeClipPath!);

  Future<void> deleteBoardMember(String id) => _run(() => repo.deleteBoardMember(id));

  // ------------------------------------------------------------ news

  Future<void> savePost(Post p, {PickedImage? cover, bool removeCover = false}) async {
    final uploaded = cover == null ? null : await repo.uploadPublicImage(cover.bytes, cover.mimeType);
    await _run(() => repo.savePost(Post(
          id: p.id,
          title: p.title,
          summary: p.summary,
          body: p.body,
          category: p.category,
          eventDate: p.eventDate,
          coverPath: uploaded ?? (removeCover ? null : p.coverPath),
          pinned: p.pinned,
          published: p.published,
          linkUrl: p.linkUrl,
        )));
  }

  Future<void> deletePost(Post p) => _run(() => repo.deletePost(p));

  // ------------------------------------------------------------ belt exams

  Future<void> saveBeltExam(BeltExam e) => _run(() => repo.saveBeltExam(e));
  Future<void> deleteBeltExam(String id) => _run(() => repo.deleteBeltExam(id));
  Future<void> saveExamEntry(BeltExamEntry e) => _run(() => repo.saveBeltExamEntry(e));
  Future<void> deleteExamEntry(String id) => _run(() => repo.deleteBeltExamEntry(id));
  Future<ExamStats> examStats(String examId) => repo.examStats(examId);

  Future<void> setExamResult(BeltExamEntry e, ExamResult result) =>
      _run(() => repo.saveBeltExamEntry(e.copyWith(result: result)));

  /// Saves several results at once (the grading window), then reloads once, also after a failure
  /// so the list shows what was saved before it.
  Future<void> setExamResults(Map<BeltExamEntry, ExamResult> results) async {
    try {
      for (final MapEntry(key: e, value: r) in results.entries) {
        await repo.saveBeltExamEntry(e.copyWith(result: r));
      }
    } finally {
      await refresh();
    }
  }

  /// The accounts of the club that held [exam] (Trưởng CLB, HLV, trợ giảng) work on "Bảng chấm thi".
  bool ownsExamMarks(BeltExam exam) => clubFullAccess && exam.isClubExam && exam.clubId == activeClubId;

  /// They type while the federation takes results; a sheet already sent is locked besides.
  bool canMarkExam(BeltExam exam) => ownsExamMarks(exam) && exam.resultsOpen;

  /// Who opens the sheet to read it: the club that held the exam, and the staff who follow exams.
  bool canSeeExamMarks(BeltExam exam) => exam.isClubExam && (ownsExamMarks(exam) || canManageExams || canViewExams);

  Future<ExamMarkSheet> loadExamMarks(String examId) => repo.examMarks(examId);
  Future<void> saveExamMarks(List<ExamMarks> rows) => repo.saveExamMarks(rows);
  Future<void> submitExamMarks(String examId) => repo.submitExamMarks(examId);
  Future<void> reopenExamMarks(String examId) => repo.reopenExamMarks(examId);

  /// Writes the new belt of passed members, issues QR certificates and completes the exam.
  Future<int> publishExamResults(String examId) async {
    final n = await repo.publishExamResults(examId);
    await refresh();
    return n;
  }

  /// Undoes [publishExamResults] (a mistaken or test update): belts back, certificates revoked,
  /// the exam open for grading again.
  Future<int> unpublishExamResults(String examId) async {
    final n = await repo.unpublishExamResults(examId);
    await refresh();
    return n;
  }

  // ------------------------------------------------------------ achievements

  Future<void> saveAchievement(Achievement a) => _run(() => repo.saveAchievement(a));
  Future<void> deleteAchievement(String id) => _run(() => repo.deleteAchievement(id));

  // ------------------------------------------------------------ documents

  Future<void> sendDocument(ClubDocument meta, PickedFile file) => _run(() => repo.sendDocument(meta, file));
  Future<void> deleteDocument(ClubDocument d) => _run(() => repo.deleteDocument(d));
  Future<String?> documentUrl(ClubDocument d) => repo.documentUrl(d.filePath);

  // ------------------------------------------------------------ contact page

  /// Masters edit every club; a club account edits its own contact details.
  bool canEditContact(String clubId) => isMaster || (clubFullAccess && session.club?.clubId == clubId);

  ClubContact? contactFor(String? clubId) {
    for (final c in directory) {
      if (c.id == clubId) return c;
    }
    return null;
  }

  /// Saves a club's contact details; with [logo] (a round PNG from `circularLogo`) or
  /// [removeLogo] it also replaces or clears the club logo, and with [background] or
  /// [removeBackground] the photo behind the club's card, deleting the files no longer used.
  Future<void> saveClubContact(
    ClubContact c, {
    PickedImage? logo,
    bool removeLogo = false,
    PickedImage? background,
    bool removeBackground = false,
  }) =>
      _run(() async {
        Future<void> replace(PickedImage? img, String folder, Future<String?> Function(String? path) set) async {
          final path = img == null ? null : await repo.uploadPublicImage(img.bytes, img.mimeType, folder: '$folder/${c.id}');
          final String? old;
          try {
            old = await set(path);
          } catch (_) {
            if (path != null) await repo.removePublicImages([path]);
            rethrow;
          }
          if (old != null) await repo.removePublicImages([old]);
        }

        if (logo != null || removeLogo) await replace(logo, 'club-logos', (p) => repo.setClubLogo(c.id, p));
        if (background != null || removeBackground) {
          await replace(background, 'club-backgrounds', (p) => repo.setClubBackground(c.id, p));
        }
        await repo.updateClubContact(c);
      });

  /// Public address of a club's logo, null when it has none.
  String? clubLogoUrl(ClubContact? c) => c?.logoPath == null ? null : repo.publicImageUrl(c!.logoPath!);
  Future<void> saveFederationInfo(FederationInfo f) => _run(() => repo.saveFederationInfo(f));

  /// Photo behind the home page slogan; null restores the built-in one.
  Future<void> saveHeroImage(PickedImage? img) => saveFederationImage(FederationImage.hero, img);

  /// Home photo, logo or board background chosen by a master; null restores the built-in one.
  Future<void> saveFederationImage(FederationImage which, PickedImage? img) async {
    final folder = switch (which) {
      FederationImage.hero => 'hero',
      FederationImage.logo => 'brand',
      // the general secretary may upload here too (storage policy public_media_board_*)
      FederationImage.boardBackground => 'board',
    };
    final path = img == null ? null : await repo.uploadPublicImage(img.bytes, img.mimeType, folder: folder);
    await _run(() => repo.saveFederationImage(which, path));
  }

  Future<void> saveZaloBusiness(String? number) => _run(() => repo.saveZaloBusiness(number));

  /// Picks the built-in picture behind the sign-in panel (null = the first); masters only.
  Future<void> saveGateBackground(String? key) => _run(() => repo.saveGateBackground(key));

  /// Allows members' portraits on the result screen of belt exams; masters only.
  Future<void> saveExamPhotos(bool allowed) => _run(() => repo.saveExamPhotos(allowed));

  /// A background colour chosen by a master; null restores the default.
  Future<void> saveFederationColor(FederationColor which, Color? color) =>
      _run(() => repo.saveFederationColor(which, color == null ? null : UIColor.toHex(color)));

  /// The colour shown for [which]: the master's choice, else the default.
  Color federationColor(FederationColor which) => UIColor.fromHex(federation.colorOf(which)) ?? defaultFederationColor(which);

  static Color defaultFederationColor(FederationColor which) => switch (which) {
        FederationColor.homeBand => UIColor.boardBlack,
        _ => UIColor.page,
      };

  /// The background colour of [page] (null for the home page, which has two of its own).
  static FederationColor? pageColorOf(AppPage page) => switch (page) {
        AppPage.home => null,
        AppPage.overview => FederationColor.overviewPage,
        AppPage.athletes => FederationColor.athletesPage,
        AppPage.tournaments => FederationColor.tournamentsPage,
        AppPage.exams => FederationColor.examsPage,
        AppPage.documents => FederationColor.documentsPage,
        AppPage.contact => FederationColor.contactPage,
        AppPage.admin => FederationColor.adminPage,
      };

  /// Background of the "Liên hệ" page.
  Color get contactPageColor => federationColor(FederationColor.contactPage);

  /// Federation logo: the master's upload, else null (the bundled asset).
  String? get logoUrl => federation.logoPath == null ? null : repo.publicImageUrl(federation.logoPath!);

  // ------------------------------------------------------------ weigh-in

  /// Weigh-in verdicts by tournament, then entry id; loaded when the weigh-in window opens.
  final Map<String, Map<String, WeighIn>> _weighIns = {};

  /// The verdict of [r], if one was marked while it is in its current category.
  WeighIn? weighInOf(Registration r) {
    final w = _weighIns[r.tournamentId]?[r.id];
    return w != null && w.category == r.category ? w : null;
  }

  final Set<String> _weighInsAsked = {};

  /// Loads the tournament's verdicts once, for lists printed from them (the weigh-in sheets).
  /// A failure leaves them unloaded: the sheet then prints without verdicts.
  void ensureWeighIns(String tournamentId) {
    if (_weighIns.containsKey(tournamentId) || !_weighInsAsked.add(tournamentId)) return;
    loadWeighIns(tournamentId).catchError((_) => _weighInsAsked.remove(tournamentId));
  }

  Future<void> loadWeighIns(String tournamentId) async {
    final weighed = await repo.weighIns(tournamentId);
    final confirmed = await repo.weighInConfirmations(tournamentId);
    _weighIns[tournamentId] = {for (final w in weighed) w.registrationId: w};
    _weighConfirmations[tournamentId] = {for (final c in confirmed) c.clubId: c};
    notifyListeners();
  }

  int _weighWrites = 0;

  /// What the scales' tablets wrote since. An answer older than a mark made here is dropped; the
  /// signatures are read again only when a unit signed.
  Future<void> syncWeighIns(String tournamentId) async {
    final writes = _weighWrites;
    final weighed = await repo.weighIns(tournamentId);
    final signed = await repo.weighInConfirmedAt(tournamentId);
    final held = _weighConfirmations[tournamentId] ?? const {};
    final same = signed.length == held.length && signed.keys.every(held.containsKey);
    final confirmed = same ? null : await repo.weighInConfirmations(tournamentId);
    if (writes != _weighWrites) return;
    _weighIns[tournamentId] = {for (final w in weighed) w.registrationId: w};
    if (confirmed != null) _weighConfirmations[tournamentId] = {for (final c in confirmed) c.clubId: c};
    notifyListeners();
  }

  final Map<String, Map<String, WeighInConfirmation>> _weighConfirmations = {};

  /// The unit's confirmation of its weigh-in in that tournament, if its trưởng đoàn signed.
  WeighInConfirmation? weighConfirmationOf(String? tournamentId, String clubId) => _weighConfirmations[tournamentId]?[clubId];

  /// The unit's trưởng đoàn signs its weigh-in results at the scales.
  Future<void> confirmWeighIn(Tournament t, String clubId, String signerName, Uint8List signature) async {
    final c = WeighInConfirmation(tournamentId: t.id!, clubId: clubId, signerName: signerName.trim(), signature: signature);
    await repo.saveWeighInConfirmation(c);
    _weighWrites++;
    (_weighConfirmations[t.id!] ??= {})[clubId] = WeighInConfirmation(
        tournamentId: c.tournamentId, clubId: clubId, signerName: c.signerName, signature: signature, confirmedAt: DateTime.now());
    notifyListeners();
  }

  /// Takes a unit's confirmation back, so its results can change (it must sign again).
  Future<void> unconfirmWeighIn(Tournament t, String clubId) async {
    await repo.deleteWeighInConfirmation(t.id!, clubId);
    _weighWrites++;
    _weighConfirmations[t.id]?.remove(clubId);
    notifyListeners();
  }

  /// The weigh-in tolerance of [t]; with [female], the women's own (null: the same as the men's).
  Future<void> setWeighTolerance(Tournament t, double? kg, {bool female = false}) async {
    await repo.setWeighTolerance(t.id!, kg, female: female);
    tournaments = [
      for (final x in tournaments)
        x.id != t.id
            ? x
            : female
                ? x.copyWith(weighToleranceFemale: kg, clearWeighToleranceFemale: kg == null)
                : x.copyWith(weighTolerance: kg ?? 0),
    ];
    notifyListeners();
  }

  /// The athletes file last exported for SET for [tournamentId] (null: never).
  Future<SetExportSnapshot?> setExport(String tournamentId) => repo.setExport(tournamentId);

  /// Keeps [lines] as the athletes file last exported for SET, so the next changes start there.
  Future<void> saveSetExport(String tournamentId, List<List<String>> lines) => repo.saveSetExport(tournamentId, lines);

  /// Marks [r]'s weigh-in ([result] null clears it, weight included), with the weight typed at
  /// the scales. Shown at once, put back if the save fails.
  Future<void> setWeighIn(Registration r, WeighResult? result, {double? weightKg}) async {
    _weighWrites++;
    final map = _weighIns[r.tournamentId!] ??= {};
    final before = map[r.id!];
    if (result == null) {
      map.remove(r.id);
    } else {
      map[r.id!] = WeighIn(registrationId: r.id!, tournamentId: r.tournamentId!, category: r.category, result: result, weightKg: weightKg);
    }
    notifyListeners();
    try {
      result == null ? await repo.clearWeighIn(r.id!) : await repo.setWeighIn(map[r.id]!);
      _weighWrites++;
    } catch (_) {
      before == null ? map.remove(r.id) : map[r.id!] = before;
      notifyListeners();
      rethrow;
    }
  }

  /// Moves entries to [category] of their tournament (another weight class, or a merge), drops
  /// their weigh-in verdicts and reloads once.
  Future<void> moveRegistrations(Iterable<Registration> entries, String category) async {
    try {
      for (final r in entries) {
        await repo.moveRegistration(r.id!, category);
        if (_weighIns[r.tournamentId]?.remove(r.id) != null) await repo.clearWeighIn(r.id!);
      }
    } finally {
      await refresh();
    }
  }

  /// Sets the organisers' rule for holding a category of [t].
  Future<void> setCategoryMinimums(Tournament t, int entries, int units) async {
    await repo.setCategoryMinimums(t.id!, entries, units);
    tournaments = [
      for (final x in tournaments) x.id == t.id ? x.copyWith(minCategoryEntries: entries, minCategoryUnits: units) : x,
    ];
    notifyListeners();
  }

  /// Cancels entries (an athlete not allowed to change class, a team category without enough
  /// teams or members), then reloads once.
  Future<void> cancelRegistrations(Iterable<Registration> entries) async {
    try {
      for (final r in entries) {
        await repo.deleteRegistration(r);
        _weighIns[r.tournamentId]?.remove(r.id);
      }
    } finally {
      await refresh();
    }
  }

  // ------------------------------------------------------------ SET seeds

  /// SET seeds by tournament, then entry id; loaded by the seed window and the SET export.
  final Map<String, Map<String, EntrySeed>> _seeds = {};

  /// Only masters give and see the seeds (SQL `is_master()` on read and write).
  bool get canSetSeeds => isMaster;

  /// [r]'s seed, if it was given while [r] is in its current category.
  int? seedOf(Registration r) {
    final s = _seeds[r.tournamentId]?[r.id];
    return s != null && s.category == r.category ? s.seed : null;
  }

  Future<void> loadEntrySeeds(String tournamentId) async {
    if (!canSetSeeds) {
      _seeds.remove(tournamentId);
      return;
    }
    _seeds[tournamentId] = {for (final s in await repo.entrySeeds(tournamentId)) s.registrationId: s};
    notifyListeners();
  }

  /// Gives [entry] (a person, or a team's members) [seed] in its category, or takes it off (null).
  /// Another entry of the category that held [seed] loses it. Shown at once; reloaded if the save fails.
  Future<void> setEntrySeed(Tournament t, SeedEntry entry, int? seed) async {
    final category = entry.members.first.category;
    final mine = {for (final r in entry.members) r.id!};
    final clear = <String>[
      if (seed == null)
        ...mine.where((id) => _seeds[t.id]?.containsKey(id) ?? false)
      else
        for (final r in registrations)
          if (r.tournamentId == t.id && r.category == category && !mine.contains(r.id) && seedOf(r) == seed) r.id!,
    ];
    final seeds = [
      if (seed != null)
        for (final id in mine) EntrySeed(registrationId: id, tournamentId: t.id!, category: category, seed: seed),
    ];
    await _saveSeeds(t, seeds, clear);
  }

  /// Takes every seed off [category] of [t].
  Future<void> clearEntrySeeds(Tournament t, String category) => _saveSeeds(t, const [], [
        for (final r in registrations)
          if (r.tournamentId == t.id && r.category == category && seedOf(r) != null) r.id!,
      ]);

  Future<void> _saveSeeds(Tournament t, List<EntrySeed> seeds, List<String> clear) async {
    final map = _seeds[t.id!] ??= {};
    for (final id in clear) {
      map.remove(id);
    }
    for (final s in seeds) {
      map[s.registrationId] = s;
    }
    notifyListeners();
    try {
      await repo.setEntrySeeds(seeds, clear: clear);
    } catch (_) {
      await loadEntrySeeds(t.id!);
      rethrow;
    }
  }
}

/// Makes [AppState] available to the widget tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Access without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// What "Nhập từ Excel" did: profiles saved, portraits added, the rows not saved with their error, and
/// the people whose picture could not be read or uploaded.
typedef MemberImportResult = ({int saved, int portraits, int birthDates, Map<String, Object> failed, List<String> noPicture});
