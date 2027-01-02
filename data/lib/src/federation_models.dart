/// Models for federation features: staff roles, coaches, news, belt exams,
/// achievements and documents.
library;

import 'package:data/src/belts.dart';
import 'package:data/src/category_order.dart';
import 'package:data/src/models.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blank(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// Federation accounts. Masters (at most two: Master 1 and Master 2) can do everything;
/// the other roles get the rights listed in the federation's Word file.
enum StaffRole {
  master('master', 'Admin Liên đoàn', 'Quyền quản trị tối cao: xem, chỉnh sửa, xóa mọi thứ và tạo tài khoản'),
  president('chu_tich', 'Chủ tịch liên đoàn',
      'Xem và tải về mọi trang, kể cả trang quản trị viên (không chỉnh sửa); giải đấu theo quyền được cấp'),
  board('bch', 'Ban chấp hành', 'Xem toàn bộ hồ sơ thành viên và tổng quan; số liệu tổng hợp giải đấu, thi thăng đai'),
  accountant('ke_toan', 'Văn phòng Liên đoàn',
      'Quản lý thi thăng đai và lệ phí thi đai, cấp mã và xác thực Trưởng CLB, câu lạc bộ và xuất dữ liệu; giải đấu theo quyền được cấp'),
  media('truyen_thong', 'Truyền thông', 'Quản lý tin tức'),
  tournamentSecretary('thu_ky_giai', 'Thư ký giải',
      'Toàn quyền phần giải đấu như admin Liên đoàn: tạo, sửa, xóa giải, đăng ký, lệ phí, kết quả, thành tích và cấp quyền '
          'xem / sửa từng giải cho tài khoản khác (có thể giới hạn trong một giải)'),
  generalSecretary('tong_thu_ky', 'Tổng thư ký',
      'Xem toàn bộ tổng quan, thi thăng đai, hồ sơ thành viên, văn bản và xuất dữ liệu; quản lý Ban chấp hành và hồ sơ pháp lý; '
          'giải đấu theo quyền được cấp');

  final String value;
  final String label;
  final String description;

  const StaffRole(this.value, this.label, this.description);

  static StaffRole? parse(Object? v) {
    for (final r in values) {
      if (r.value == v) return r;
    }
    // Legacy values from before the role update.
    if (v == 'admin' || v == 'viewer') return generalSecretary;
    return null;
  }

  /// Roles a master can give to a new account below them.
  static const lower = [president, board, accountant, media, tournamentSecretary, generalSecretary];
}

/// Accounts created with a plain username sign in as `<username>@` this domain (never emailed).
const String kUsernameDomain = 'karatelamdong.test';

/// "ketoan01" → "ketoan01@karatelamdong.test"; emails stay as they are.
String loginToEmail(String login) {
  final v = login.trim().toLowerCase();
  return v.contains('@') ? v : '$v@$kUsernameDomain';
}

/// What the account list shows as the login: the username, or the email.
String loginName(String email) =>
    email.endsWith('@$kUsernameDomain') ? email.substring(0, email.length - kUsernameDomain.length - 1) : email;

/// A username for [loginToEmail]: 3–32 characters, letters, digits, dot, dash, underscore.
bool isValidUsername(String v) => RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(v.trim().toLowerCase());

class StaffMember {
  final String userId;
  final String email;
  final StaffRole role;

  /// 1 or 2 for Master 1 / Master 2 (null for other roles, or a master beyond the two slots).
  final int? masterSlot;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;

  /// Zalo number for the federation's business Zalo notices.
  final String? zalo;

  /// The one tournament a thư ký giải works on (null: every tournament); the account is
  /// removed 7 days after that tournament ends.
  final String? tournamentId;

  const StaffMember({
    required this.userId,
    required this.email,
    required this.role,
    this.masterSlot,
    this.createdAt,
    this.lastSignInAt,
    this.zalo,
    this.tournamentId,
  });

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        userId: j['user_id'] as String,
        email: j['email'] as String? ?? '',
        role: StaffRole.parse(j['role']) ?? StaffRole.generalSecretary,
        masterSlot: (j['master_slot'] as num?)?.toInt(),
        createdAt: _date(j['created_at']),
        lastSignInAt: _date(j['last_sign_in_at']),
        zalo: _blank(j['zalo'] as String?),
        tournamentId: j['tournament_id'] as String?,
      );

  String get login => loginName(email);

  /// "Master 1", "Master 2" or the role name.
  String get roleLabel => role == StaffRole.master ? (masterSlot == null ? 'Admin Liên đoàn' : 'Admin Liên đoàn $masterSlot') : role.label;
}

/// What a master or the thư ký giải grants another staff account on one tournament.
enum TournamentAccessLevel {
  view('view', 'Chỉ xem'),
  edit('edit', 'Xem và sửa');

  final String value;
  final String label;

  const TournamentAccessLevel(this.value, this.label);

  static TournamentAccessLevel? parse(Object? v) {
    for (final l in values) {
      if (l.value == v) return l;
    }
    return null;
  }
}

/// A staff account that may be granted access to a tournament, with its level (null: none).
class TournamentAccess {
  final String userId;
  final String email;
  final StaffRole role;
  final TournamentAccessLevel? level;

  const TournamentAccess({required this.userId, required this.email, required this.role, this.level});

  factory TournamentAccess.fromJson(Map<String, dynamic> j) => TournamentAccess(
        userId: j['user_id'] as String,
        email: j['email'] as String? ?? '',
        role: StaffRole.parse(j['role']) ?? StaffRole.generalSecretary,
        level: TournamentAccessLevel.parse(j['level']),
      );

  String get login => loginName(email);
}

/// Club account (trưởng CLB, HLV, trợ giảng, or tournament-only) bound to one club.
class Coach {
  final String userId;
  final String email;
  final String fullName;
  final String? phone;

  /// The club the account works on; null for a Trưởng CLB whose first club is not verified yet.
  final String? clubId;
  final bool active;

  /// Null for tournament-only accounts.
  final MemberPosition? position;
  final bool fullAccess;

  /// Email for contact (accounts sign in with a username).
  final String? contactEmail;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;

  /// The tournament a tournament-only account signed up for (null for full accounts and old ones).
  final String? tournamentId;

  const Coach({
    required this.userId,
    required this.email,
    required this.fullName,
    this.phone,
    this.clubId,
    required this.active,
    this.position,
    this.fullAccess = true,
    this.contactEmail,
    this.createdAt,
    this.lastSignInAt,
    this.tournamentId,
  });

  factory Coach.fromJson(Map<String, dynamic> j) {
    final pos = j['member_position'] ?? j['position'];
    return Coach(
      userId: j['user_id'] as String,
      email: j['email'] as String? ?? '',
      fullName: j['full_name'] as String,
      phone: j['phone'] as String?,
      clubId: j['club_id'] as String?,
      active: j['active'] as bool? ?? true,
      position: pos == null ? null : MemberPosition.parse(pos),
      fullAccess: (j['scope'] ?? 'full') == 'full',
      contactEmail: j['contact_email'] as String?,
      createdAt: _date(j['created_at']),
      lastSignInAt: _date(j['last_sign_in_at']),
      tournamentId: j['tournament_id'] as String?,
    );
  }

  /// A tournament-only account bound to its tournament: listed in the admin tab "Giải đấu".
  bool get boundToTournament => !fullAccess && tournamentId != null;

  String get accountLabel => fullAccess ? (position ?? MemberPosition.coach).label : 'Tài khoản giải đấu';

  /// Username (or the old email login).
  String get login => loginName(email);
}

/// Review state of a club a Trưởng CLB account heads.
enum HeadClubStatus {
  pending('pending', 'Chờ xác thực'),
  approved('approved', 'Đã xác thực'),
  rejected('rejected', 'Không được xác thực');

  final String value;
  final String label;

  const HeadClubStatus(this.value, this.label);

  static HeadClubStatus parse(Object? v) => values.firstWhere((s) => s.value == v, orElse: () => pending);
}

/// One club a Trưởng CLB account heads, with the photo of the federation's founding decision.
/// The club of the sign-up code is approved at once; clubs typed in later by name wait for a
/// master or the accountant, who links them to an existing club or creates the club.
class HeadClub {
  final String id;

  /// Null while a typed-in club waits for review (or was rejected).
  final String? clubId;
  final String clubName;
  final String? decisionPath;
  final HeadClubStatus status;
  final String? reviewNote;

  /// When a master or the kế toán confirmed the founding decision ([decisionPath]); a new
  /// file clears it. Clubs approved by name are confirmed with their decision.
  final DateTime? decisionConfirmedAt;

  /// The club the account works on now.
  final bool isCurrent;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  /// Account fields, filled in the reviewers' list only.
  final String? userId;
  final String? email;
  final String? fullName;
  final String? phone;
  final String? currentClubId;

  const HeadClub({
    required this.id,
    this.clubId,
    required this.clubName,
    this.decisionPath,
    this.status = HeadClubStatus.pending,
    this.reviewNote,
    this.decisionConfirmedAt,
    this.isCurrent = false,
    this.reviewedAt,
    this.createdAt,
    this.userId,
    this.email,
    this.fullName,
    this.phone,
    this.currentClubId,
  });

  factory HeadClub.fromJson(Map<String, dynamic> j) {
    final clubId = j['club_id'] as String?;
    final current = j['current_club_id'] as String?;
    return HeadClub(
      id: j['id'] as String,
      clubId: clubId,
      clubName: j['club_name'] as String? ?? '',
      decisionPath: _blank(j['decision_path'] as String?),
      status: HeadClubStatus.parse(j['status']),
      reviewNote: _blank(j['review_note'] as String?),
      decisionConfirmedAt: _date(j['decision_confirmed_at']),
      isCurrent: j['is_current'] as bool? ?? (clubId != null && clubId == current),
      reviewedAt: _date(j['reviewed_at']),
      createdAt: _date(j['created_at']),
      userId: j['user_id'] as String?,
      email: j['email'] as String?,
      fullName: j['full_name'] as String?,
      phone: _blank(j['phone'] as String?),
      currentClubId: current,
    );
  }

  bool get approved => status == HeadClubStatus.approved;
  bool get pending => status == HeadClubStatus.pending;

  /// The founding decision was checked by the federation.
  bool get decisionConfirmed => decisionPath != null && decisionConfirmedAt != null;

  /// "Quyết định thành lập" line of the club: missing, waiting, confirmed.
  String get decisionLabel => decisionPath == null
      ? 'Chưa nộp quyết định thành lập'
      : decisionConfirmed
          ? 'Quyết định thành lập đã xác nhận'
          : 'Quyết định thành lập chờ xác nhận';

  /// Username of the account (reviewers' list).
  String get login => loginName(email ?? '');
}

enum PostCategory {
  announcement('thong_bao', 'Thông báo'),
  event('su_kien', 'Sự kiện'),
  beltExam('thi_dai', 'Thi thăng đai'),
  tournament('giai_dau', 'Giải đấu');

  final String value;
  final String label;

  const PostCategory(this.value, this.label);

  /// Offered for new posts and as home filters. The federation dropped "Thông báo" (2026-12-09);
  /// [announcement] stays only so older rows still read.
  static const choices = [event, beltExam, tournament];

  static PostCategory parse(Object? v) => values.firstWhere((c) => c.value == v, orElse: () => announcement);
}

/// News item on the home page.
class Post {
  final String? id;
  final String title;
  final String? summary;
  final String? body;
  final PostCategory category;
  final DateTime? eventDate;
  final String? coverPath;
  final bool pinned;
  final bool published;
  final DateTime? createdAt;

  /// Facebook post (or other page) the title opens.
  final String? linkUrl;

  const Post({
    this.id,
    required this.title,
    this.summary,
    this.body,
    this.category = PostCategory.event,
    this.eventDate,
    this.coverPath,
    this.pinned = false,
    this.published = true,
    this.createdAt,
    this.linkUrl,
  });

  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: j['id'] as String,
        title: j['title'] as String,
        summary: j['summary'] as String?,
        body: j['body'] as String?,
        category: PostCategory.parse(j['category']),
        eventDate: _date(j['event_date']),
        coverPath: j['cover_path'] as String?,
        pinned: j['pinned'] as bool? ?? false,
        published: j['published'] as bool? ?? true,
        createdAt: _date(j['created_at']),
        linkUrl: j['link_url'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'title': title.trim(),
        'summary': _blank(summary),
        'body': _blank(body),
        'category': category.value,
        'event_date': eventDate == null ? null : toSqlDate(eventDate!),
        'cover_path': coverPath,
        'pinned': pinned,
        'published': published,
        'link_url': _blank(linkUrl),
      };
}

enum ExamStatus {
  proposed('proposed', 'Chờ xác nhận'),
  confirmed('confirmed', 'Đã xác nhận'),
  rejected('rejected', 'Chưa được duyệt'),
  completed('completed', 'Đã cập nhật kết quả');

  final String value;
  final String label;

  const ExamStatus(this.value, this.label);

  static ExamStatus parse(Object? v) => values.firstWhere((s) => s.value == v, orElse: () => confirmed);
}

/// One member of an exam's judging board ("Ban giám khảo"), entered by the kế toán for the
/// decision forming the board.
class ExamJudge {
  /// "Ông" or "Bà".
  final String salutation;
  final String name;

  /// "Phó Chủ tịch Liên đoàn", "HLV Karate", …; may be empty.
  final String position;

  /// "Trưởng ban", "Phó ban", "Ủy viên"; boards saved earlier may hold "Thư ký".
  final String role;

  const ExamJudge({this.salutation = 'Ông', required this.name, this.position = '', this.role = 'Ủy viên'});

  static const salutations = ['Ông', 'Bà'];

  static const roles = ['Trưởng ban', 'Phó ban', 'Ủy viên'];

  /// The board as the federation forms it: a head, a deputy and three members.
  static const standardBoard = ['Trưởng ban', 'Phó ban', 'Ủy viên', 'Ủy viên', 'Ủy viên'];

  factory ExamJudge.fromJson(Map<String, dynamic> j) => ExamJudge(
        salutation: j['salutation'] == 'Bà' ? 'Bà' : 'Ông',
        name: (j['name'] as String?) ?? '',
        position: (j['position'] as String?) ?? '',
        role: (j['role'] as String?) ?? '',
      );

  /// "Trưởng ban: Ông Nguyễn Văn A, HLV Karate".
  String get line => '${role.isEmpty ? '' : '$role: '}$salutation $name${position.isEmpty ? '' : ', $position'}';

  Map<String, dynamic> toJson() => {'salutation': salutation, 'name': name.trim(), 'position': position.trim(), 'role': role.trim()};

  @override
  bool operator ==(Object other) =>
      other is ExamJudge && other.salutation == salutation && other.name == name && other.position == position && other.role == role;

  @override
  int get hashCode => Object.hash(salutation, name, position, role);
}

/// Belt promotion exam: opened by a club (proposal → confirmed by the federation),
/// or an older exam organised by the federation itself ([clubId] null).
/// Belt exam fee per candidate when the office set no other (VND).
const int kExamEntryFee = 50000;

class BeltExam {
  final String? id;
  final String name;
  final DateTime examDate;
  final String? location;

  /// Start time "HH:MM" and the commune (from [kLamDongCommunes]), printed on the club's request.
  final String? examTime;
  final String? commune;
  final String? decisionNo;
  final DateTime? registrationDeadline;
  final String? note;
  final String? clubId;

  /// Clubs the organizing club invited to enter their own candidates (club exams only).
  final List<String> guestClubIds;
  final ExamStatus status;

  /// Last moment the club can send the result file (set when the exam is confirmed).
  final DateTime? resultsDue;
  final DateTime? confirmedAt;

  /// Federation's reply to the club (e.g. why a proposal was not approved).
  final String? adminNote;

  /// The decision recognising the results, as printed on the certificates ("Quyết định số", "Ngày").
  /// Written only by those who manage exams, straight to its two columns, never by [toJson].
  final String? recognitionNo;
  final DateTime? recognitionDate;

  /// When the exam was opened (read only; a club exam is opened with its request).
  final DateTime? createdAt;

  /// The judging board, for the decision forming it. Written only by those who manage exams,
  /// never by [toJson].
  final List<ExamJudge> judges;

  /// The judging board the organizing club proposes; the federation decides in [judges]. Internal:
  /// kept in a table of its own that visitors and invited clubs cannot read, never in [toJson].
  final List<ExamJudge> proposedJudges;

  /// Fee per candidate (VND). Changed only by those who confirm exam fees, never by [toJson].
  final int entryFee;

  /// A master let the club mark this exam through "Link cho giám khảo". Changed only by a master,
  /// never by [toJson].
  final bool judgeLinks;

  const BeltExam({
    this.id,
    required this.name,
    required this.examDate,
    this.location,
    this.examTime,
    this.commune,
    this.decisionNo,
    this.registrationDeadline,
    this.note,
    this.clubId,
    this.guestClubIds = const [],
    this.status = ExamStatus.proposed,
    this.resultsDue,
    this.confirmedAt,
    this.adminNote,
    this.recognitionNo,
    this.recognitionDate,
    this.judges = const [],
    this.proposedJudges = const [],
    this.createdAt,
    this.entryFee = kExamEntryFee,
    this.judgeLinks = false,
  });

  factory BeltExam.fromJson(Map<String, dynamic> j) => BeltExam(
        id: j['id'] as String,
        name: j['name'] as String,
        examDate: DateTime.parse(j['exam_date'] as String),
        location: j['location'] as String?,
        examTime: j['exam_time'] as String?,
        commune: j['commune'] as String?,
        decisionNo: j['decision_no'] as String?,
        registrationDeadline: _date(j['registration_deadline']),
        note: j['note'] as String?,
        clubId: j['club_id'] as String?,
        guestClubIds: [for (final c in (j['guest_club_ids'] as List?) ?? const []) c as String],
        status: ExamStatus.parse(j['status']),
        resultsDue: _date(j['results_due']),
        confirmedAt: _date(j['confirmed_at']),
        adminNote: j['admin_note'] as String?,
        recognitionNo: j['recognition_no'] as String?,
        recognitionDate: _date(j['recognition_date']),
        createdAt: _date(j['created_at']),
        entryFee: (j['entry_fee'] as num?)?.toInt() ?? kExamEntryFee,
        judgeLinks: j['judge_links'] == true,
        judges: judgeList(j['judges']),
      );

  static List<ExamJudge> judgeList(Object? list) =>
      [for (final x in (list as List?) ?? const []) ExamJudge.fromJson(Map<String, dynamic>.from(x as Map))];

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'exam_date': toSqlDate(examDate),
        'location': _blank(location),
        'exam_time': _blank(examTime),
        'commune': _blank(commune),
        'decision_no': _blank(decisionNo),
        'registration_deadline': registrationDeadline?.toUtc().toIso8601String(),
        'note': _blank(note),
        'club_id': clubId,
        'guest_club_ids': clubId == null ? <String>[] : guestClubIds,
        'status': status.value,
        'results_due': resultsDue?.toUtc().toIso8601String(),
        'admin_note': _blank(adminNote),
      };

  BeltExam copyWith({
    List<String>? guestClubIds,
    ExamStatus? status,
    DateTime? resultsDue,
    String? adminNote,
    String? decisionNo,
    String? recognitionNo,
    DateTime? recognitionDate,
    List<ExamJudge>? judges,
    List<ExamJudge>? proposedJudges,
    int? entryFee,
    bool? judgeLinks,
  }) =>
      BeltExam(
        id: id,
        name: name,
        examDate: examDate,
        location: location,
        examTime: examTime,
        commune: commune,
        decisionNo: decisionNo ?? this.decisionNo,
        registrationDeadline: registrationDeadline,
        note: note,
        clubId: clubId,
        guestClubIds: guestClubIds ?? this.guestClubIds,
        status: status ?? this.status,
        resultsDue: resultsDue ?? this.resultsDue,
        confirmedAt: confirmedAt,
        adminNote: adminNote ?? this.adminNote,
        recognitionNo: recognitionNo ?? this.recognitionNo,
        recognitionDate: recognitionDate ?? this.recognitionDate,
        createdAt: createdAt,
        judges: judges ?? this.judges,
        proposedJudges: proposedJudges ?? this.proposedJudges,
        entryFee: entryFee ?? this.entryFee,
        judgeLinks: judgeLinks ?? this.judgeLinks,
      );

  bool get isClubExam => clubId != null;

  /// Club can still edit the exam and its list: its own proposal, or an open federation exam.
  bool isOpenAt(DateTime now) => isClubExam
      ? status == ExamStatus.proposed
      : status == ExamStatus.confirmed && (registrationDeadline == null || !now.isAfter(registrationDeadline!));
  bool get isOpen => isOpenAt(DateTime.now());

  /// [club] was invited by the organizing club.
  bool invites(String? club) => club != null && guestClubIds.contains(club);

  /// [club] may still change its entries: the organizer while the exam waits for confirmation, an invited
  /// club then too but only until the list deadline, anyone while a federation exam is open.
  bool openForAt(String? club, DateTime now) => !isClubExam
      ? isOpenAt(now)
      : status == ExamStatus.proposed &&
          (club == clubId || (invites(club) && (registrationDeadline == null || !now.isAfter(registrationDeadline!))));
  bool openFor(String? club) => openForAt(club, DateTime.now());

  /// From the confirmation of a club exam to the end of the exam day, the organizing club and the clubs it
  /// invited may still add their own candidates (marked "Bổ sung"); mirrors SQL belt_exam_late_open.
  bool lateOpenAt(String? club, DateTime now) =>
      isClubExam &&
      status == ExamStatus.confirmed &&
      club != null &&
      (club == clubId || invites(club)) &&
      !DateTime(examDate.year, examDate.month, examDate.day).isBefore(DateTime(now.year, now.month, now.day));
  bool lateOpenFor(String? club) => lateOpenAt(club, DateTime.now());

  /// The club's "Gửi file kết quả" button works inside this window.
  bool resultsOpenAt(DateTime now) =>
      status == ExamStatus.confirmed && resultsDue != null && !now.isAfter(resultsDue!);
  bool get resultsOpen => resultsOpenAt(DateTime.now());
}

class ExamStats {
  final int clubs;
  final int entries;
  final int male;
  final int female;
  /// Every pass, "Thủ khoa" and "Á khoa" included.
  final int passed;
  final int failed;
  final int top;
  final int runnerUp;
  final Map<String, int> byBelt;

  const ExamStats({
    this.clubs = 0,
    this.entries = 0,
    this.male = 0,
    this.female = 0,
    this.passed = 0,
    this.failed = 0,
    this.top = 0,
    this.runnerUp = 0,
    this.byBelt = const {},
  });

  factory ExamStats.fromJson(Map<String, dynamic> j) => ExamStats(
        clubs: (j['clubs'] as num?)?.toInt() ?? 0,
        entries: (j['entries'] as num?)?.toInt() ?? 0,
        male: (j['male'] as num?)?.toInt() ?? 0,
        female: (j['female'] as num?)?.toInt() ?? 0,
        passed: (j['passed'] as num?)?.toInt() ?? 0,
        failed: (j['failed'] as num?)?.toInt() ?? 0,
        top: (j['top'] as num?)?.toInt() ?? 0,
        runnerUp: (j['runner_up'] as num?)?.toInt() ?? 0,
        byBelt: {for (final e in ((j['by_belt'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt()},
      );
}

/// Result of one candidate; "Thủ khoa" and "Á khoa" are passes with an honor.
enum ExamResult {
  pending('pending', 'Chờ kết quả'),
  passed('passed', 'Đạt'),
  failed('failed', 'Không đạt'),
  top('top', 'Thủ khoa'),
  runnerUp('runner_up', 'Á khoa');

  final String value;
  final String label;

  const ExamResult(this.value, this.label);

  /// Gets the new belt and a certificate, except at a check level ([isExamCheckLevel]), which only
  /// reads "Đạt".
  bool get passes => this == passed || isHonor;
  bool get isHonor => this == top || this == runnerUp;

  static ExamResult parse(Object? v) => values.firstWhere((r) => r.value == v, orElse: () => pending);
}

class BeltExamEntry {
  final String? id;
  final String examId;
  final String clubId;
  final String? athleteId;
  final String fullName;
  final int birthYear;
  final String? gender;
  final String? currentBelt;
  final String targetBelt;
  final ExamResult result;
  final DateTime? createdAt;

  /// False when the server kept the result back (the federation has not published it to this account):
  /// [result] then reads pending, and a save leaves the stored result alone.
  final bool resultKnown;

  /// Added by a club on the exam day, after the federation confirmed the exam (set by the server).
  final bool addedLate;

  const BeltExamEntry({
    this.id,
    required this.examId,
    required this.clubId,
    this.athleteId,
    required this.fullName,
    required this.birthYear,
    this.gender,
    this.currentBelt,
    required this.targetBelt,
    this.result = ExamResult.pending,
    this.createdAt,
    this.resultKnown = true,
    this.addedLate = false,
  });

  factory BeltExamEntry.fromJson(Map<String, dynamic> j) => BeltExamEntry(
        id: j['id'] as String,
        examId: j['exam_id'] as String,
        clubId: j['club_id'] as String,
        athleteId: j['athlete_id'] as String?,
        fullName: j['full_name'] as String,
        birthYear: j['birth_year'] as int,
        gender: j['gender'] as String?,
        currentBelt: normalizeBelt(j['current_belt'] as String?),
        targetBelt: normalizeBelt(j['target_belt'] as String) ?? j['target_belt'] as String,
        result: ExamResult.parse(j['result']),
        createdAt: _date(j['created_at']),
        resultKnown: j.containsKey('result'),
        addedLate: j['added_late'] == true,
      );

  Map<String, dynamic> toJson() => {
        'exam_id': examId,
        'club_id': clubId,
        'athlete_id': athleteId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'gender': _blank(gender),
        'current_belt': normalizeBelt(currentBelt),
        'target_belt': normalizeBelt(targetBelt) ?? targetBelt.trim(),
        if (resultKnown) 'result': result.value,
      };

  BeltExamEntry copyWith({ExamResult? result}) => BeltExamEntry(
        id: id,
        examId: examId,
        clubId: clubId,
        athleteId: athleteId,
        fullName: fullName,
        birthYear: birthYear,
        gender: gender,
        currentBelt: currentBelt,
        targetBelt: targetBelt,
        result: result ?? this.result,
        createdAt: createdAt,
        resultKnown: resultKnown || result != null,
        addedLate: addedLate,
      );
}

enum Medal {
  gold('gold', 'Huy chương Vàng'),
  silver('silver', 'Huy chương Bạc'),
  bronze('bronze', 'Huy chương Đồng'),
  merit('merit', 'Khuyến khích'),
  participation('participation', 'Tham dự');

  final String value;
  final String label;

  const Medal(this.value, this.label);

  static Medal parse(Object? v) => values.firstWhere((m) => m.value == v, orElse: () => participation);
}

/// A result of an athlete at a tournament (federation results are verified).
class Achievement {
  final String? id;
  final String athleteId;
  final String clubId;
  final String? tournamentId;
  final String eventName;
  final String? category;
  final Medal medal;
  final DateTime? achievedOn;
  final bool verified;

  const Achievement({
    this.id,
    required this.athleteId,
    required this.clubId,
    this.tournamentId,
    required this.eventName,
    this.category,
    required this.medal,
    this.achievedOn,
    this.verified = false,
  });

  factory Achievement.fromJson(Map<String, dynamic> j) => Achievement(
        id: j['id'] as String,
        athleteId: j['athlete_id'] as String,
        clubId: j['club_id'] as String,
        tournamentId: j['tournament_id'] as String?,
        eventName: j['event_name'] as String,
        category: j['category'] as String?,
        medal: Medal.parse(j['medal']),
        achievedOn: _date(j['achieved_on']),
        verified: j['verified'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'athlete_id': athleteId,
        'club_id': clubId,
        'tournament_id': tournamentId,
        'event_name': eventName.trim(),
        'category': _blank(category),
        'medal': medal.value,
        'achieved_on': achievedOn == null ? null : toSqlDate(achievedOn!),
      };
}

enum DocumentKind {
  examApplication('exam_application', 'Đơn đăng ký thi thăng đai'),
  examPlan('exam_plan', 'Quyết định tổ chức kỳ thi'),
  examResult('exam_result', 'Kết quả thi đai'),
  examDecision('exam_decision', 'Quyết định công nhận kết quả thi'),
  tournamentList('tournament_list', 'Danh sách thi đấu có chữ ký'),
  other('other', 'Văn bản khác');

  final String value;
  final String label;

  const DocumentKind(this.value, this.label);

  static DocumentKind parse(Object? v) => values.firstWhere((k) => k.value == v, orElse: () => other);
}

/// File exchanged between a club and the federation.
class ClubDocument {
  final String? id;

  /// Null: sent by the federation to every club.
  final String? clubId;

  /// True: club → federation; false: federation → club(s).
  final bool toFederation;
  final DocumentKind kind;
  final String? examId;
  final String? tournamentId;
  final String title;
  final String filePath;
  final String fileName;
  final String? mimeType;
  final int? sizeBytes;
  final DateTime? createdAt;

  const ClubDocument({
    this.id,
    this.clubId,
    required this.toFederation,
    required this.kind,
    this.examId,
    this.tournamentId,
    required this.title,
    this.filePath = '',
    required this.fileName,
    this.mimeType,
    this.sizeBytes,
    this.createdAt,
  });

  factory ClubDocument.fromJson(Map<String, dynamic> j) => ClubDocument(
        id: j['id'] as String,
        clubId: j['club_id'] as String?,
        toFederation: j['direction'] == 'to_federation',
        // Exam result files are stored as kind 'other' with a flag.
        kind: j['is_exam_result'] == true ? DocumentKind.examResult : DocumentKind.parse(j['kind']),
        examId: j['exam_id'] as String?,
        tournamentId: j['tournament_id'] as String?,
        title: j['title'] as String,
        filePath: j['file_path'] as String,
        fileName: j['file_name'] as String,
        mimeType: j['mime_type'] as String?,
        sizeBytes: j['size_bytes'] as int?,
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'club_id': clubId,
        'direction': toFederation ? 'to_federation' : 'to_club',
        'kind': kind == DocumentKind.examResult ? DocumentKind.other.value : kind.value,
        'is_exam_result': kind == DocumentKind.examResult,
        'exam_id': examId,
        'tournament_id': tournamentId,
        'title': title.trim(),
        'file_path': filePath,
        'file_name': fileName,
        'mime_type': mimeType,
        'size_bytes': sizeBytes,
      };
}

/// Row of the board pyramid on the overview page.
enum BoardTier {
  chairman('Chủ tịch Liên đoàn'),
  deputy('Kế toán – Tổng thư ký – Phó Chủ tịch – Ban Kiểm tra'),
  member('Ủy viên Ban chấp hành');

  final String label;

  const BoardTier(this.label);

  /// "Chủ tịch …" → 1; vice-chairmen, the general secretary, the accountant and the
  /// control committee → 2; anything else → 3.
  static BoardTier of(String? title) {
    if (BoardRank.of(title) != null) return deputy;
    if (_norm(title).startsWith('chủ tịch')) return chairman;
    return member;
  }
}

/// Lower-case title with both spellings of "ủy" unified.
String _norm(String? title) => (title ?? '').trim().toLowerCase().replaceAll('uỷ', 'ủy');

/// Second row of the board, left to right: accountant and general secretary, the
/// vice-chairmen in the middle, then the control committee.
enum BoardRank {
  accountant('Kế toán', 0),
  generalSecretary('Tổng thư ký', 0),
  viceChairman('Phó Chủ tịch', 1),
  controlHead('Trưởng ban Kiểm tra', 2),
  controlDeputy('Phó ban Kiểm tra', 2),
  controlMember('Ủy viên ban Kiểm tra', 2);

  final String label;

  /// 0 = left block, 1 = centre, 2 = right block.
  final int block;

  const BoardRank(this.label, this.block);

  static BoardRank? of(String? title) {
    final t = _norm(title);
    if (t.contains('ban kiểm tra')) {
      if (t.contains('phó')) return controlDeputy;
      if (t.contains('ủy viên')) return controlMember;
      return controlHead;
    }
    if (t.contains('phó chủ tịch')) return viceChairman;
    if (t.contains('tổng thư ký')) return generalSecretary;
    if (t.contains('kế toán')) return accountant;
    return null;
  }
}

/// Titles offered in the board editor, in pyramid order.
const List<String> kBoardTitles = [
  'Chủ tịch Liên đoàn',
  'Phó Chủ tịch Liên đoàn',
  'Tổng thư ký Liên đoàn',
  'Kế toán',
  'Trưởng ban Kiểm tra',
  'Phó ban Kiểm tra',
  'Ủy viên ban Kiểm tra',
  'Ủy viên Ban chấp hành',
];

/// Added after the title of a board member who also sits on the standing committee.
const String kStandingCommittee = 'Ban Thường vụ';

/// Member of the federation's executive board (Ban chấp hành), kept apart from club profiles.
class BoardMember {
  final String? id;
  final String fullName;

  /// Position in the board, e.g. "Chủ tịch", "Phó Chủ tịch".
  final String? title;

  /// Nơi công tác.
  final String? workplace;

  /// Only returned to coach accounts and staff.
  final String? phone;

  /// Public image (public-media bucket).
  final String? photoPath;
  final int sortOrder;

  /// Trình độ chuyên môn and its scanned files (documents bucket, folder `board/`).
  /// Like [phone], only returned to Trưởng CLB accounts and staff.
  final String? qualification;
  final List<String> qualificationPaths;

  /// Public, like the name: shown in the board list.
  final int? birthYear;

  /// Thường trú / tạm trú: a commune of Lâm Đồng (`kLamDongCommunes`).
  final String? residence;

  /// Dân tộc, tôn giáo, quê quán (a province, `kVietnamProvinces`), trình độ văn hóa and nghề
  /// nghiệp: like [phone], only returned to Trưởng CLB accounts and staff.
  final String? ethnicity;
  final String? religion;
  final String? hometown;
  final String? education;
  final String? occupation;

  /// Also on the standing committee ("Ban Thường vụ"). Public, like the title.
  final bool standingCommittee;

  const BoardMember({
    this.id,
    required this.fullName,
    this.title,
    this.workplace,
    this.phone,
    this.photoPath,
    this.sortOrder = 0,
    this.qualification,
    this.qualificationPaths = const [],
    this.birthYear,
    this.residence,
    this.ethnicity,
    this.religion,
    this.hometown,
    this.education,
    this.occupation,
    this.standingCommittee = false,
  });

  factory BoardMember.fromJson(Map<String, dynamic> j) => BoardMember(
        id: j['id'] as String,
        fullName: j['full_name'] as String,
        title: j['title'] as String?,
        workplace: j['workplace'] as String?,
        phone: j['phone'] as String?,
        photoPath: j['photo_path'] as String?,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        qualification: j['qualification'] as String?,
        qualificationPaths: ((j['qualification_paths'] as List?) ?? const []).cast<String>(),
        birthYear: (j['birth_year'] as num?)?.toInt(),
        residence: _blank(j['residence'] as String?),
        ethnicity: _blank(j['ethnicity'] as String?),
        religion: _blank(j['religion'] as String?),
        hometown: _blank(j['hometown'] as String?),
        education: _blank(j['education'] as String?),
        occupation: _blank(j['occupation'] as String?),
        standingCommittee: j['standing_committee'] == true,
      );

  BoardTier get tier => BoardTier.of(title);

  BoardRank? get rank => BoardRank.of(title);

  BoardGroup get group => BoardGroup.of(title);

  /// The title as the member's dialog prints it: "Phó Chủ tịch – Ban Thường vụ".
  String? get titleLabel => standingCommittee ? [if (title?.trim().isNotEmpty ?? false) title!.trim(), kStandingCommittee].join(' – ') : title;

  /// What every visitor and account below Trưởng CLB may see: photo, birth year, workplace.
  /// The rest is dropped as soon as an account signs out.
  BoardMember get publicView => BoardMember(
        id: id,
        fullName: fullName,
        title: title,
        workplace: workplace,
        photoPath: photoPath,
        sortOrder: sortOrder,
        birthYear: birthYear,
        standingCommittee: standingCommittee,
      );

  /// What Trưởng CLB accounts and staff outside the board keepers see: also the phone.
  BoardMember get phoneView => BoardMember(
        id: id,
        fullName: fullName,
        title: title,
        workplace: workplace,
        phone: phone,
        photoPath: photoPath,
        sortOrder: sortOrder,
        birthYear: birthYear,
        standingCommittee: standingCommittee,
      );

  Map<String, dynamic> toJson() => {
        'full_name': fullName.trim(),
        'title': _blank(title),
        'workplace': _blank(workplace),
        'phone': _blank(phone),
        'photo_path': photoPath,
        'sort_order': sortOrder,
        'qualification': _blank(qualification),
        'qualification_paths': qualificationPaths,
        'birth_year': birthYear,
        'residence': _blank(residence),
        'ethnicity': _blank(ethnicity),
        'religion': _blank(religion),
        'hometown': _blank(hometown),
        'education': _blank(education),
        'occupation': _blank(occupation),
        'standing_committee': standingCommittee,
      };
}

/// The buttons of the board on "Tổng quan", top to bottom; a click lists the members of one group.
enum BoardGroup {
  chairman('Chủ tịch Liên đoàn'),
  viceChairman('Phó Chủ tịch Liên đoàn'),
  generalSecretary('Tổng thư ký Liên đoàn'),
  accountant('Kế toán Liên đoàn'),
  control('Ban Kiểm tra'),
  member('Ủy viên Ban chấp hành');

  final String label;

  const BoardGroup(this.label);

  /// Shown even when nobody holds them yet (the federation's standard list); the accountant
  /// only when someone has that title.
  bool get standard => this != accountant;

  static BoardGroup of(String? title) => switch (BoardRank.of(title)) {
        BoardRank.accountant => accountant,
        BoardRank.generalSecretary => generalSecretary,
        BoardRank.viceChairman => viceChairman,
        BoardRank.controlHead || BoardRank.controlDeputy || BoardRank.controlMember => control,
        null => BoardTier.of(title) == BoardTier.chairman ? chairman : member,
      };
}

/// A file of "Hồ sơ pháp lý" (public; masters and the general secretary keep them).
class LegalDocument {
  final String? id;
  final String title;
  final String? note;

  /// documents bucket, folder `legal/`.
  final String filePath;
  final String fileName;
  final int sortOrder;
  final DateTime? createdAt;

  const LegalDocument({
    this.id,
    required this.title,
    this.note,
    required this.filePath,
    required this.fileName,
    this.sortOrder = 0,
    this.createdAt,
  });

  factory LegalDocument.fromJson(Map<String, dynamic> j) => LegalDocument(
        id: j['id'] as String,
        title: j['title'] as String,
        note: j['note'] as String?,
        filePath: j['file_path'] as String,
        fileName: j['file_name'] as String,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'title': title.trim(),
        'note': _blank(note),
        'file_path': filePath,
        'file_name': fileName,
        'sort_order': sortOrder,
      };

  LegalDocument copyWith({String? title, String? note, String? filePath, String? fileName, int? sortOrder}) =>
      LegalDocument(
        id: id,
        title: title ?? this.title,
        note: note ?? this.note,
        filePath: filePath ?? this.filePath,
        fileName: fileName ?? this.fileName,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
      );
}

/// A guide ("Tài liệu hướng dẫn sử dụng website", until 2026-12-24 "Video hướng dẫn") on "Tổng quan": a PDF
/// document, a video file or a link. Public; only masters keep them.
/// Either a file in the public bucket `guide-videos` ([videoPath]) or a link ([videoUrl]), never both.
class GuideVideo {
  final String? id;
  final String title;
  final String? note;

  /// Object name in the `guide-videos` bucket (`<random>.<ext>`, no folder).
  final String? videoPath;

  /// The uploaded file's own name, shown next to the title.
  final String? fileName;

  /// A link instead of a file: YouTube and Google Drive play in the page, other sites open in a new tab.
  final String? videoUrl;
  final int sortOrder;
  final DateTime? createdAt;

  /// Where the video is listed.
  final GuideVideoPlacement placement;

  const GuideVideo({
    this.id,
    required this.title,
    this.note,
    this.videoPath,
    this.fileName,
    this.videoUrl,
    this.sortOrder = 0,
    this.createdAt,
    this.placement = GuideVideoPlacement.overview,
  });

  bool get isFile => videoPath != null;

  /// An uploaded PDF document (it opens in a new tab), not a video.
  bool get isPdf => videoPath?.toLowerCase().endsWith('.pdf') ?? false;

  factory GuideVideo.fromJson(Map<String, dynamic> j) => GuideVideo(
        id: j['id'] as String,
        title: j['title'] as String,
        note: j['note'] as String?,
        videoPath: j['video_path'] as String?,
        fileName: j['file_name'] as String?,
        videoUrl: j['video_url'] as String?,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        createdAt: _date(j['created_at']),
        placement: GuideVideoPlacement.parse(j['placement']),
      );

  /// A file and a link exclude each other: the file wins when both are set.
  Map<String, dynamic> toJson() {
    final path = _blank(videoPath);
    return {
      'title': title.trim(),
      'note': _blank(note),
      'video_path': path,
      'file_name': path == null ? null : _blank(fileName),
      'video_url': path == null ? _blank(videoUrl) : null,
      'sort_order': sortOrder,
      'placement': placement.value,
    };
  }

  GuideVideo copyWith({String? title, String? note, int? sortOrder}) => GuideVideo(
        id: id,
        title: title ?? this.title,
        note: note ?? this.note,
        videoPath: videoPath,
        fileName: fileName,
        videoUrl: videoUrl,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        placement: placement,
      );

  /// Address to play a link inside the page (YouTube or Google Drive), or null when the link must open
  /// in a new tab.
  String? get embedUrl {
    final url = videoUrl;
    if (url == null) return null;
    final youtube = youtubeId(url);
    if (youtube != null) return 'https://www.youtube.com/embed/$youtube';
    final drive = driveFileId(url);
    if (drive != null) return 'https://drive.google.com/file/d/$drive/preview';
    return null;
  }

  static final _youtubeIdPattern = RegExp(r'^[A-Za-z0-9_-]{6,20}$');

  /// The video id of a YouTube link: `watch?v=`, `youtu.be/`, `/shorts/`, `/embed/` and `/live/`.
  static String? youtubeId(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) return null;
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www\.|m\.)'), '');
    String? id;
    if (host == 'youtu.be') {
      id = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
    } else if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
      final s = uri.pathSegments;
      if (s.length >= 2 && const {'shorts', 'embed', 'live', 'v'}.contains(s.first)) {
        id = s[1];
      } else if (s.isNotEmpty && s.first == 'watch') {
        id = uri.queryParameters['v'];
      }
    }
    return id != null && _youtubeIdPattern.hasMatch(id) ? id : null;
  }

  /// The file id of a Google Drive link (`drive.google.com/file/d/<id>/…` or `open?id=<id>`).
  static String? driveFileId(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.toLowerCase() != 'drive.google.com') return null;
    final s = uri.pathSegments;
    final i = s.indexOf('d');
    final id = (i > 0 && s[i - 1] == 'file' && i + 1 < s.length) ? s[i + 1] : uri.queryParameters['id'];
    return id != null && RegExp(r'^[A-Za-z0-9_-]{10,}$').hasMatch(id) ? id : null;
  }
}

/// Where a guide video is listed.
enum GuideVideoPlacement {
  /// "Tổng quan" → "Tài liệu hướng dẫn sử dụng website".
  overview('overview'),

  /// "Giải đấu": creating a tournament account for a unit outside the federation.
  tournamentGuest('tournament_guest');

  final String value;

  const GuideVideoPlacement(this.value);

  static GuideVideoPlacement parse(Object? v) => values.firstWhere((p) => p.value == v, orElse: () => overview);
}

/// An athlete who competed in the federation's tournaments, from the public search: one person
/// across tournaments (the profile, else the name and birth year), with the results the federation
/// published.
class TournamentAthlete {
  final String key;
  final String fullName;

  /// Null for visitors who are not signed in: the server gives them no birth year and no portrait.
  final int? birthYear;
  final String? gender;

  /// Unit of the latest tournament (the name it competed under).
  final String? unitName;
  final String? portraitPath;
  final List<TournamentEntrySummary> tournaments;
  final List<PublishedResult> results;

  const TournamentAthlete({
    required this.key,
    required this.fullName,
    required this.birthYear,
    this.gender,
    this.unitName,
    this.portraitPath,
    this.tournaments = const [],
    this.results = const [],
  });

  factory TournamentAthlete.fromJson(Map<String, dynamic> j) => TournamentAthlete(
        key: j['key'] as String,
        fullName: j['full_name'] as String,
        birthYear: (j['birth_year'] as num?)?.toInt(),
        gender: j['gender'] as String?,
        unitName: _blank(j['unit_name']),
        portraitPath: j['portrait_path'] as String?,
        tournaments: [
          for (final t in (j['tournaments'] as List? ?? const []).cast<Map<String, dynamic>>())
            TournamentEntrySummary(
              name: t['name'] as String,
              startDate: _date(t['start_date']),
              unitName: _blank(t['unit_name']),
              categories: sortCategories(((t['categories'] as List?) ?? const []).cast<String>()),
            ),
        ],
        results: [
          for (final r in (j['achievements'] as List? ?? const []).cast<Map<String, dynamic>>())
            PublishedResult(
              eventName: r['event_name'] as String,
              eventDate: _date(r['event_date']),
              detail: r['detail'] as String,
              code: r['code'] as String?,
            ),
        ],
      );
}

/// One tournament an athlete entered, with the categories.
class TournamentEntrySummary {
  final String name;
  final DateTime? startDate;
  final String? unitName;
  final List<String> categories;

  const TournamentEntrySummary({required this.name, this.startDate, this.unitName, this.categories = const []});
}

/// A result the federation published (a tournament certificate): "Huy chương Vàng – Kata cá nhân".
class PublishedResult {
  final String eventName;
  final DateTime? eventDate;
  final String detail;

  /// Code of the certificate's QR check page (`/xac-nhan/<code>`).
  final String? code;

  const PublishedResult({required this.eventName, this.eventDate, required this.detail, this.code});

  /// Gold, silver or bronze, read from the certificate line.
  Medal get medal {
    final d = detail.toLowerCase();
    if (d.startsWith('huy chương vàng')) return Medal.gold;
    if (d.startsWith('huy chương bạc')) return Medal.silver;
    return Medal.bronze;
  }
}

/// One row of the public member search ("Tra cứu thành viên").
class MemberSearchResult {
  final String id;
  final String fullName;
  final MemberPosition position;
  final String? positionOther;
  /// Null for visitors who are not signed in (no birth year, no portrait for them).
  final int? birthYear;
  final String? gender;
  final String clubName;
  final String? beltRank;
  final String? portraitPath;

  /// Null unless the viewer is a coach account or staff.
  final String? phone;
  final List<Achievement> achievements;

  const MemberSearchResult({
    required this.id,
    required this.fullName,
    required this.position,
    this.positionOther,
    this.birthYear,
    this.gender,
    required this.clubName,
    this.beltRank,
    this.portraitPath,
    this.phone,
    this.achievements = const [],
  });

  factory MemberSearchResult.fromJson(Map<String, dynamic> j) => MemberSearchResult(
        id: j['id'] as String,
        fullName: j['full_name'] as String,
        position: MemberPosition.parse(j['position']),
        positionOther: j['position_other'] as String?,
        birthYear: (j['birth_year'] as num?)?.toInt(),
        gender: j['gender'] as String?,
        clubName: j['club_name'] as String? ?? '',
        beltRank: normalizeBelt(j['belt_rank'] as String?),
        portraitPath: j['portrait_path'] as String?,
        phone: j['phone'] as String?,
        achievements: [
          for (final a in (j['achievements'] as List? ?? const []).cast<Map<String, dynamic>>())
            Achievement(
              athleteId: j['id'] as String,
              clubId: '',
              eventName: a['event_name'] as String,
              category: a['category'] as String?,
              medal: Medal.parse(a['medal']),
              achievedOn: _date(a['achieved_on']),
              verified: true,
            ),
        ],
      );

  String get positionLabel =>
      position == MemberPosition.other ? (_blank(positionOther) ?? MemberPosition.other.label) : position.label;
}

/// Medal place in a tournament category: 1 gold, 2 silver, 3 and 4 bronze.
class TournamentResult {
  final String? id;
  final String tournamentId;
  final String category;
  final int place;
  final String? registrationId;
  final String? athleteId;
  final String? clubId;
  final String fullName;
  final String? clubName;
  final String? portraitPath;

  /// When the result was first entered (`entered_at`; rows from before that column read their last
  /// change). The results sheet and the print run list categories in the order results came in.
  final DateTime? enteredAt;

  const TournamentResult({
    this.id,
    required this.tournamentId,
    required this.category,
    required this.place,
    this.registrationId,
    this.athleteId,
    this.clubId,
    required this.fullName,
    this.clubName,
    this.portraitPath,
    this.enteredAt,
  });

  factory TournamentResult.fromJson(Map<String, dynamic> j) => TournamentResult(
        id: j['id'] as String,
        tournamentId: j['tournament_id'] as String,
        category: j['category'] as String,
        place: (j['place'] as num).toInt(),
        registrationId: j['registration_id'] as String?,
        athleteId: j['athlete_id'] as String?,
        clubId: j['club_id'] as String?,
        fullName: j['full_name'] as String,
        clubName: j['club_name'] as String?,
        portraitPath: j['portrait_path'] as String?,
        enteredAt: DateTime.tryParse('${j['entered_at'] ?? j['updated_at'] ?? ''}')?.toLocal(),
      );

  /// The server fills name, club and portrait from the registration when one is linked.
  Map<String, dynamic> toJson() => {
        'tournament_id': tournamentId,
        'category': category,
        'place': place,
        'registration_id': registrationId,
        'club_id': clubId,
        'full_name': fullName.trim(),
      };

  Medal get medal => place == 1 ? Medal.gold : (place == 2 ? Medal.silver : Medal.bronze);
}

/// Certificate behind a QR code (tournament medal or passed belt exam).
class Certificate {
  final String code;
  final bool forBelt;
  final String? sourceId;
  final String? athleteId;
  final String? clubId;
  final String fullName;
  final String? gender;
  final int? birthYear;
  final String? clubName;
  final String? portraitPath;
  final String eventName;
  final DateTime? eventDate;
  final String detail;
  final String issuer;
  final DateTime? issuedOn;
  final String? signerName;
  final String? signerTitle;
  final bool revoked;

  /// Belt certificate whose exam fee the federation has not confirmed yet (QR not valid yet).
  final bool feePending;

  /// Tournament result row (a team's row for every member of the team).
  final String? resultId;

  /// Number of a belt certificate in the federation's series ("Số (Number): n/year/LĐK"),
  /// given the first time it is printed onto the form.
  final int? serialNo;
  final int? serialYear;

  const Certificate({
    required this.code,
    required this.forBelt,
    this.sourceId,
    this.athleteId,
    this.clubId,
    required this.fullName,
    this.gender,
    this.birthYear,
    this.clubName,
    this.portraitPath,
    required this.eventName,
    this.eventDate,
    required this.detail,
    required this.issuer,
    this.issuedOn,
    this.signerName,
    this.signerTitle,
    this.revoked = false,
    this.feePending = false,
    this.resultId,
    this.serialNo,
    this.serialYear,
  });

  factory Certificate.fromJson(Map<String, dynamic> j) => Certificate(
        code: j['code'] as String,
        forBelt: j['kind'] == 'belt',
        sourceId: j['source_id'] as String?,
        athleteId: j['athlete_id'] as String?,
        clubId: j['club_id'] as String?,
        fullName: j['full_name'] as String,
        gender: j['gender'] as String?,
        birthYear: (j['birth_year'] as num?)?.toInt(),
        clubName: j['club_name'] as String?,
        portraitPath: j['portrait_path'] as String?,
        eventName: j['event_name'] as String,
        eventDate: _date(j['event_date']),
        detail: j['detail'] as String,
        issuer: j['issuer'] as String? ?? 'Liên đoàn Karate tỉnh Lâm Đồng',
        issuedOn: _date(j['issued_on']),
        signerName: j['signer_name'] as String?,
        signerTitle: j['signer_title'] as String?,
        revoked: j['revoked'] as bool? ?? false,
        feePending: j['fee_pending'] as bool? ?? false,
        resultId: j['result_id'] as String?,
        serialNo: (j['serial_no'] as num?)?.toInt(),
        serialYear: (j['serial_year'] as num?)?.toInt(),
      );

  /// The number as the certificate reads in full, "41/2026/LĐK": the year is the series' own, so it
  /// follows each year by itself. The forms carry "/year/LĐK" pre-printed: only [serialNo] is printed.
  String? get serialLabel => serialNo == null ? null : '$serialNo/$serialYear/$kCertificateSeriesCode';
}

/// The code after the year in a belt certificate's number ("Số (Number): 41/2026/LĐK").
const kCertificateSeriesCode = 'LĐK';

/// Kind of fee the federation confirms per club.
enum FeeKind {
  tournament('tournament'),
  exam('exam');

  final String value;

  const FeeKind(this.value);

  static FeeKind parse(Object? v) => v == 'exam' ? exam : tournament;
}

/// "Đã đóng đủ lệ phí": the club's fees for one tournament or belt exam are confirmed.
class FeeConfirmation {
  final FeeKind kind;
  final String eventId;
  final String clubId;
  final int? amount;
  final String? note;
  final DateTime? confirmedAt;

  const FeeConfirmation({
    required this.kind,
    required this.eventId,
    required this.clubId,
    this.amount,
    this.note,
    this.confirmedAt,
  });

  factory FeeConfirmation.fromJson(Map<String, dynamic> j) => FeeConfirmation(
        kind: FeeKind.parse(j['kind']),
        eventId: j['event_id'] as String,
        clubId: j['club_id'] as String,
        amount: (j['amount'] as num?)?.toInt(),
        note: j['note'] as String?,
        confirmedAt: _date(j['confirmed_at']),
      );

  Map<String, dynamic> toJson() => {
        'kind': kind.value,
        'event_id': eventId,
        'club_id': clubId,
        'amount': amount,
        'note': _blank(note),
      };
}

/// What the QR on an athlete / official card shows.
class CardCheck {
  final String code;
  final String fullName;
  final int birthYear;
  final String? gender;
  final String? clubName;
  final String? portraitPath;
  final bool official;

  /// Categories (athletes) or the role (officials).
  final List<String> categories;
  final String? tournamentName;
  final DateTime? startDate;
  final int days;
  final String? location;

  /// Valid once the federation confirmed the club's fees for the tournament.
  final bool feeConfirmed;

  const CardCheck({
    required this.code,
    required this.fullName,
    required this.birthYear,
    this.gender,
    this.clubName,
    this.portraitPath,
    this.official = false,
    this.categories = const [],
    this.tournamentName,
    this.startDate,
    this.days = 1,
    this.location,
    this.feeConfirmed = false,
  });

  factory CardCheck.fromJson(Map<String, dynamic> j) => CardCheck(
        code: j['code'] as String,
        fullName: j['full_name'] as String,
        birthYear: (j['birth_year'] as num).toInt(),
        gender: j['gender'] as String?,
        clubName: j['club_name'] as String?,
        portraitPath: j['portrait_path'] as String?,
        official: j['official'] as bool? ?? false,
        categories: (j['categories'] as List? ?? const []).cast<String>(),
        tournamentName: j['tournament_name'] as String?,
        startDate: _date(j['start_date']),
        days: (j['days'] as num?)?.toInt() ?? 1,
        location: j['location'] as String?,
        feeConfirmed: j['fee_confirmed'] as bool? ?? false,
      );
}

/// In-app notification (bell bubble) for staff with the matching rights or for a club.
class AppNotification {
  final int id;
  final DateTime createdAt;
  final String title;
  final String? body;

  /// App page to open: home, overview, tournaments, exams, documents, admin…
  final String? page;
  final bool read;

  const AppNotification({
    required this.id,
    required this.createdAt,
    required this.title,
    this.body,
    this.page,
    this.read = false,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j, {bool read = false}) => AppNotification(
        id: (j['id'] as num).toInt(),
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        title: j['title'] as String,
        body: j['body'] as String?,
        page: j['page'] as String?,
        read: read,
      );

  AppNotification markRead() => AppNotification(id: id, createdAt: createdAt, title: title, body: body, page: page, read: true);
}

/// Longest title and body of a notice a master sends to clubs (SQL send_notice).
const int kNoticeTitleMax = 200;
const int kNoticeBodyMax = 500;

/// One line of "Nhật ký" (audit_log): who did what, to whom or what, and when. Masters only.
class AuditEntry {
  final int id;
  final DateTime at;

  /// The account's email; null for one that is unknown.
  final String? actor;
  final String action;
  final String? target;
  final String? detail;

  const AuditEntry({required this.id, required this.at, this.actor, required this.action, this.target, this.detail});

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        id: (j['id'] as num).toInt(),
        at: _date(j['at']) ?? DateTime.now(),
        actor: j['actor_login'] as String?,
        action: j['action'] as String,
        target: j['target'] as String?,
        detail: j['detail'] as String?,
      );
}
