import 'package:data/src/belts.dart';
import 'package:data/src/federation_models.dart';

// Club accounts and their own profiles (request of 2026-12-12 for "CLB & tài khoản"):
// - the federation adds a Trưởng CLB with name and phone, and the papers it has (since
//   2026-12-14; before, it gave that person a personal code);
// - with the same name and phone the person creates the account, then fills a profile like the board's, with the
//   CCCD, the application and the founding decision; once the federation verifies it, the
//   Trưởng CLB adds the clubs (each founding decision is checked);
// - a Trưởng CLB creates one HLV and one trợ giảng account per club, who fill the same profile
//   (no papers, no verification).

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blank(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// Verification of a Trưởng CLB profile. HLV and trợ giảng profiles have none.
enum ProfileStatus {
  pending('pending', 'Chờ xác thực'),
  approved('approved', 'Đã xác thực'),
  rejected('rejected', 'Không được xác thực');

  final String value;
  final String label;

  const ProfileStatus(this.value, this.label);

  static ProfileStatus? parse(Object? v) => values.where((s) => s.value == v).firstOrNull;
}

/// Papers of a Trưởng CLB profile, kept in the documents bucket under `profiles/<user_id>/`.
enum ProfileFile {
  idFront('id_front_path', 'CCCD mặt trước', imageOnly: true),
  idBack('id_back_path', 'CCCD mặt sau', imageOnly: true),
  application('application_path', 'Đơn thành lập CLB'),
  decision('decision_path', 'Quyết định thành lập CLB');

  final String column;
  final String label;

  /// The CCCD is a photo; the application and the decision may also be PDF files.
  final bool imageOnly;

  /// The application and the decision may be reported lost; the CCCD never.
  bool get canBeLost => !imageOnly;

  const ProfileFile(this.column, this.label, {this.imageOnly = false});
}

/// Files of profiles and of the founding decisions sent with them live in the documents bucket,
/// like the federation's own copies of the papers (`head-records/…`); decisions sent before
/// (`heads/<user_id>/…`) are photos in the athlete-files bucket.
bool isProfileDocumentPath(String path) => path.startsWith('profiles/') || path.startsWith('head-records/');

/// The own profile of a club account (Trưởng CLB, HLV, trợ giảng), apart from the club's member
/// list. It has the fields of a board profile; a Trưởng CLB adds the four [ProfileFile]s.
class AccountProfile {
  final String userId;
  final String fullName;
  final int? birthYear;
  final String? phone;
  final String? portraitPath;
  final String? residence;
  final String? hometown;
  final String? ethnicity;
  final String? religion;
  final String? education;
  final String? occupation;
  final String? workplace;
  final String? qualification;
  final List<String> qualificationPaths;
  final Map<ProfileFile, String> files;

  /// Papers reported lost instead of sent.
  final Set<ProfileFile> lostPapers;

  /// Trưởng CLB only (null for HLV and trợ giảng).
  final ProfileStatus? status;
  final String? reviewNote;
  final DateTime? reviewedAt;
  final DateTime? updatedAt;

  /// The club a new Trưởng CLB types in with the profile (its name and commune): kept by "Lưu tạm",
  /// sent as a club request; the server's profile has neither.
  final String? clubName;
  final String? clubCommune;

  /// Most qualification files a profile keeps (as on board profiles).
  static const maxQualificationFiles = 5;

  const AccountProfile({
    required this.userId,
    required this.fullName,
    this.birthYear,
    this.phone,
    this.portraitPath,
    this.residence,
    this.hometown,
    this.ethnicity,
    this.religion,
    this.education,
    this.occupation,
    this.workplace,
    this.qualification,
    this.qualificationPaths = const [],
    this.files = const {},
    this.lostPapers = const {},
    this.status,
    this.reviewNote,
    this.reviewedAt,
    this.updatedAt,
    this.clubName,
    this.clubCommune,
  });

  factory AccountProfile.fromJson(Map<String, dynamic> j) => AccountProfile(
        userId: j['user_id'] as String,
        fullName: j['full_name'] as String? ?? '',
        birthYear: (j['birth_year'] as num?)?.toInt(),
        phone: _blank(j['phone']),
        portraitPath: _blank(j['portrait_path']),
        residence: _blank(j['residence']),
        hometown: _blank(j['hometown']),
        ethnicity: _blank(j['ethnicity']),
        religion: _blank(j['religion']),
        education: _blank(j['education']),
        occupation: _blank(j['occupation']),
        workplace: _blank(j['workplace']),
        qualification: _blank(j['qualification']),
        qualificationPaths: [for (final p in (j['qualification_paths'] as List?) ?? const []) p as String],
        files: {
          for (final f in ProfileFile.values) f: ?_blank(j[f.column]),
        },
        lostPapers: {
          for (final f in ProfileFile.values)
            if (f.canBeLost && ((j['lost_papers'] as List?) ?? const []).contains(f.name)) f,
        },
        status: ProfileStatus.parse(j['status']),
        reviewNote: _blank(j['review_note']),
        reviewedAt: _date(j['reviewed_at']),
        updatedAt: _date(j['updated_at']),
        clubName: _blank(j['club_name']),
        clubCommune: _blank(j['club_commune']),
      );

  /// What the account sends (save_my_profile); the status is the server's.
  Map<String, dynamic> toJson() => {
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'phone': _blank(phone),
        'portrait_path': portraitPath,
        'residence': _blank(residence),
        'hometown': _blank(hometown),
        'ethnicity': _blank(ethnicity),
        'religion': _blank(religion),
        'education': _blank(education),
        'occupation': _blank(occupation),
        'workplace': _blank(workplace),
        'qualification': _blank(qualification),
        'qualification_paths': qualificationPaths.take(maxQualificationFiles).toList(),
        for (final f in ProfileFile.values) f.column: files[f],
        'lost_papers': [for (final f in ProfileFile.values) if (isLost(f)) f.name],
        'club_name': ?_blank(clubName),
        'club_commune': ?_blank(clubCommune),
      };

  /// The same profile after a review (fake repository, tests).
  AccountProfile reviewed(ProfileStatus? status, {String? note, DateTime? at}) =>
      _copy(portraitPath, files, qualificationPaths, status, note, at);

  /// The same profile with other stored files (after uploads in the profile form).
  AccountProfile withFiles({
    required String? portraitPath,
    required Map<ProfileFile, String> files,
    required List<String> qualificationPaths,
  }) =>
      _copy(portraitPath, files, qualificationPaths, status, reviewNote, reviewedAt);

  AccountProfile _copy(
    String? portraitPath,
    Map<ProfileFile, String> files,
    List<String> qualificationPaths,
    ProfileStatus? status,
    String? reviewNote,
    DateTime? reviewedAt,
  ) =>
      AccountProfile(
        userId: userId,
        fullName: fullName,
        birthYear: birthYear,
        phone: phone,
        portraitPath: portraitPath,
        residence: residence,
        hometown: hometown,
        ethnicity: ethnicity,
        religion: religion,
        education: education,
        occupation: occupation,
        workplace: workplace,
        qualification: qualification,
        qualificationPaths: qualificationPaths,
        files: files,
        lostPapers: lostPapers,
        status: status,
        reviewNote: reviewNote,
        reviewedAt: reviewedAt,
        updatedAt: updatedAt,
        clubName: clubName,
        clubCommune: clubCommune,
      );

  /// Every stored file of the profile.
  List<String> get filePaths => [?portraitPath, ...qualificationPaths, ...files.values];

  /// [f] was reported lost and has not been sent since.
  bool isLost(ProfileFile f) => lostPapers.contains(f) && !files.containsKey(f);

  /// Every paper is there, or reported lost.
  bool get papersComplete => ProfileFile.values.every((f) => files.containsKey(f) || isLost(f));
  bool get approved => status == ProfileStatus.approved;
}

/// What the account kept with "Lưu tạm" before sending its profile (table account_profile_drafts):
/// the same fields and files, never seen by the federation.
class ProfileDraft {
  final AccountProfile profile;

  /// The server's time of the last "Lưu tạm".
  final DateTime updatedAt;

  const ProfileDraft(this.profile, this.updatedAt);

  factory ProfileDraft.fromRow(Map<String, dynamic> row) => ProfileDraft(
        AccountProfile.fromJson({
          ...((row['data'] as Map?) ?? const {}).cast<String, dynamic>(),
          'user_id': row['user_id'],
          'status': null,
        }),
        _date(row['updated_at']) ?? DateTime(2000),
      );

  /// Whether it was kept after [sent] was last saved: an older draft is left over and not offered.
  bool newerThan(AccountProfile? sent) => sent?.updatedAt == null || updatedAt.isAfter(sent!.updatedAt!);
}

/// A Trưởng CLB record (request of 2026-12-14): the federation types the person's name and phone,
/// with the papers it has. Typing the same name and phone at sign-up makes one Trưởng CLB account,
/// and the record then is that account's "Bản liên đoàn lưu". Records made before carry a personal
/// code ([code]), which still works; newer ones have one too, never shown.
class HeadInvite {
  final String id;
  final String fullName;
  final String? phone;
  final String code;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// CCCD front and back, the application and the founding decision, under `head-records/`.
  final Map<ProfileFile, String> files;
  final String? note;

  /// The account linked to the record (made with it, or found with its name and phone).
  final String? usedBy;
  final DateTime? usedAt;
  final String? usedEmail;

  const HeadInvite({
    required this.id,
    required this.fullName,
    this.phone,
    this.code = '',
    this.createdAt,
    this.updatedAt,
    this.files = const {},
    this.note,
    this.usedBy,
    this.usedAt,
    this.usedEmail,
  });

  factory HeadInvite.fromJson(Map<String, dynamic> j) => HeadInvite(
        id: j['id'] as String,
        fullName: j['full_name'] as String? ?? '',
        phone: _blank(j['phone']),
        code: j['code'] as String? ?? '',
        createdAt: _date(j['created_at']),
        updatedAt: _date(j['updated_at']),
        files: {
          for (final f in ProfileFile.values) f: ?_blank(j[f.column]),
        },
        note: _blank(j['note']),
        usedBy: j['used_by'] as String?,
        usedAt: _date(j['used_at']),
        usedEmail: j['used_email'] as String?,
      );

  /// Linked to an account: name and phone no longer change here.
  bool get used => usedBy != null;

  /// A free record without a usable phone cannot be found at sign-up.
  bool get missingPhone => phoneKey(phone ?? '').length < 8;

  /// Whether [name] and [phone] typed at sign-up find this record (like SQL find_head_invite).
  bool matches(String name, String phone) {
    final n = nameKey(name), p = phoneKey(phone);
    return n.length >= 2 && p.length >= 8 && p.length <= 12 && n == nameKey(fullName) && p == phoneKey(this.phone ?? '');
  }

  HeadInvite copyWith({
    String? fullName,
    String? phone,
    Map<ProfileFile, String>? files,
    String? note,
    DateTime? updatedAt,
    String? usedBy,
    DateTime? usedAt,
    String? usedEmail,
    bool free = false,
  }) =>
      HeadInvite(
        id: id,
        fullName: fullName ?? this.fullName,
        phone: phone ?? this.phone,
        code: code,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        files: files ?? this.files,
        note: note ?? this.note,
        usedBy: free ? null : usedBy ?? this.usedBy,
        usedAt: free ? null : usedAt ?? this.usedAt,
        usedEmail: free ? null : usedEmail ?? this.usedEmail,
      );
}

/// What saving a [HeadInvite] gave back: its id, the files it no longer uses, and the login of
/// the Trưởng CLB account it was linked to at once (that account already had this name and phone).
typedef HeadInviteSaved = ({String id, List<String> unused, String? linkedEmail});

const _accents = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _plain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

/// A name as SQL name_key reads it: lower case, without accents, letters and digits only.
String nameKey(String name) {
  final buf = StringBuffer();
  // names typed with combining marks (not NFC) lose the marks, not the letters
  for (final ch in name.toLowerCase().replaceAll(RegExp('[̀-ͯ]'), '').split('')) {
    final i = _accents.indexOf(ch);
    buf.write(i >= 0 ? _plain[i] : ch);
  }
  return buf.toString().replaceAll(RegExp('[^a-z0-9]'), '');
}

/// A phone number as SQL phone_key reads it: its digits, +84 / 84 read as a leading 0, and a
/// missing leading 0 added to a 9-digit number.
String phoneKey(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  if (RegExp(r'^84[1-9]\d{8}$').hasMatch(d)) return '0${d.substring(2)}';
  if (RegExp(r'^[1-9]\d{8}$').hasMatch(d)) return '0$d';
  return d;
}

/// What a sign-up code opens, checked before the sign-up form asks for anything else
/// (RPC signup_code_info, same rules as register-coach).
class SignupCode {
  /// A personal Trưởng CLB code (true) or a club's tournament code (false).
  final bool head;

  /// For a personal code: the name and phone the federation typed for it.
  final String? fullName;
  final String? phone;

  /// For a tournament code: the club it belongs to.
  final String? clubName;
  final DateTime? expiresAt;

  const SignupCode({required this.head, this.fullName, this.phone, this.clubName, this.expiresAt});

  factory SignupCode.fromJson(Map<String, dynamic> j) => SignupCode(
        head: j['kind'] == 'head',
        fullName: _blank(j['full_name']),
        phone: _blank(j['phone']),
        clubName: _blank(j['club_name']),
        expiresAt: _date(j['expires_at']),
      );
}

/// Where a club account stands with its profile.
enum ProfileState {
  missing('Chưa nộp hồ sơ'),
  pending('Hồ sơ chờ xác thực'),
  approved('Hồ sơ đã xác thực'),
  rejected('Hồ sơ không được xác thực'),

  /// HLV and trợ giảng: filled in, nothing to verify.
  filled('Đã có hồ sơ');

  final String label;

  const ProfileState(this.label);

  /// Needs the federation, or the person, to act.
  bool get open => this != approved && this != filled;

  /// The state of [profile] (null: not filled in) of a Trưởng CLB ([head]) or another account.
  static ProfileState of(AccountProfile? profile, {required bool head}) {
    if (profile == null) return missing;
    if (!head) return filled;
    return switch (profile.status) {
      ProfileStatus.approved => approved,
      ProfileStatus.rejected => rejected,
      _ => pending,
    };
  }
}

/// A club account (Trưởng CLB, HLV, trợ giảng) with its profile, for the staff's view of the
/// club heads and their clubs (RPC club_people).
class ClubPerson {
  final Coach account;
  final AccountProfile? profile;

  const ClubPerson(this.account, this.profile);

  factory ClubPerson.fromJson(Map<String, dynamic> j) {
    final p = j['profile'];
    return ClubPerson(
      Coach.fromJson(j),
      p is Map ? AccountProfile.fromJson({...p.cast<String, dynamic>(), 'user_id': j['user_id']}) : null,
    );
  }

  String get userId => account.userId;
  String get name => profile?.fullName.isNotEmpty == true ? profile!.fullName : account.fullName;
  String? get phone => profile?.phone ?? account.phone;
  MemberPosition get position => account.position ?? MemberPosition.coach;
  bool get isHead => position == MemberPosition.clubHead;

  ProfileState get profileState => ProfileState.of(profile, head: isHead);
}

/// The federation's own copy of a Trưởng CLB's papers (club_head_id_cards; request of
/// 2026-12-13): the same four papers as the profile, to compare with what the person sent, and a
/// note. Masters, the kế toán and the tổng thư ký keep it (SQL cap head_records), the chủ tịch
/// views it (view_head_records); club accounts never see it. The files live in the documents
/// bucket under `head-records/heads/<user_id>/`.
class HeadPaperCopy {
  final String userId;
  final Map<ProfileFile, String> files;
  final String? note;
  final DateTime? updatedAt;

  /// The federation's Trưởng CLB record linked to the account, which holds this copy (null: the
  /// copy is the account's own row in club_head_id_cards).
  final String? recordId;

  const HeadPaperCopy({required this.userId, this.files = const {}, this.note, this.updatedAt, this.recordId});

  factory HeadPaperCopy.fromJson(Map<String, dynamic> j) => HeadPaperCopy(
        userId: j['user_id'] as String,
        files: {
          for (final f in ProfileFile.values) f: ?_blank(j[f.column]),
        },
        note: _blank(j['note']),
        updatedAt: _date(j['updated_at']),
        recordId: j['record_id'] as String?,
      );

  /// The copy with the columns of club_head_id_cards (a Trưởng CLB record has the same ones).
  Map<String, dynamic> toJson() => {
        'user_id': userId,
        for (final f in ProfileFile.values) f.column: files[f],
        'note': _blank(note),
      };

  /// Nothing kept: the row can go.
  bool get isEmpty => files.isEmpty && _blank(note) == null;
}
