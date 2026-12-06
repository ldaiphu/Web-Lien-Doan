/// Models for federation features: staff roles, coaches, news, belt exams,
/// achievements and documents.
library;

import 'package:data/src/models.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blank(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// Bigger staff roles can do everything smaller ones can.
enum StaffRole {
  master('master', 'Quản trị tối cao', 'Toàn quyền, quản lý tài khoản quản trị'),
  admin('admin', 'Quản trị viên', 'Quản lý câu lạc bộ, giải đấu, thi đai, hồ sơ'),
  viewer('viewer', 'Người xem', 'Chỉ xem hồ sơ, đăng ký và xuất danh sách');

  final String value;
  final String label;
  final String description;

  const StaffRole(this.value, this.label, this.description);

  static StaffRole? parse(Object? v) {
    for (final r in values) {
      if (r.value == v) return r;
    }
    return null;
  }
}

class StaffMember {
  final String userId;
  final String email;
  final StaffRole role;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;

  const StaffMember({required this.userId, required this.email, required this.role, this.createdAt, this.lastSignInAt});

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        userId: j['user_id'] as String,
        email: j['email'] as String? ?? '',
        role: StaffRole.parse(j['role']) ?? StaffRole.viewer,
        createdAt: _date(j['created_at']),
        lastSignInAt: _date(j['last_sign_in_at']),
      );
}

/// Coach (HLV) account bound to one club.
class Coach {
  final String userId;
  final String email;
  final String fullName;
  final String? phone;
  final String clubId;
  final bool active;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;

  const Coach({
    required this.userId,
    required this.email,
    required this.fullName,
    this.phone,
    required this.clubId,
    required this.active,
    this.createdAt,
    this.lastSignInAt,
  });

  factory Coach.fromJson(Map<String, dynamic> j) => Coach(
        userId: j['user_id'] as String,
        email: j['email'] as String? ?? '',
        fullName: j['full_name'] as String,
        phone: j['phone'] as String?,
        clubId: j['club_id'] as String,
        active: j['active'] as bool? ?? true,
        createdAt: _date(j['created_at']),
        lastSignInAt: _date(j['last_sign_in_at']),
      );
}

enum PostCategory {
  announcement('thong_bao', 'Thông báo'),
  event('su_kien', 'Sự kiện'),
  beltExam('thi_dai', 'Thi thăng đai'),
  tournament('giai_dau', 'Giải đấu');

  final String value;
  final String label;

  const PostCategory(this.value, this.label);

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

  const Post({
    this.id,
    required this.title,
    this.summary,
    this.body,
    this.category = PostCategory.announcement,
    this.eventDate,
    this.coverPath,
    this.pinned = false,
    this.published = true,
    this.createdAt,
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
      };
}

/// Belt promotion exam organised by the federation.
class BeltExam {
  final String? id;
  final String name;
  final DateTime examDate;
  final String? location;
  final String? decisionNo;
  final DateTime? registrationDeadline;
  final String? note;

  const BeltExam({
    this.id,
    required this.name,
    required this.examDate,
    this.location,
    this.decisionNo,
    this.registrationDeadline,
    this.note,
  });

  factory BeltExam.fromJson(Map<String, dynamic> j) => BeltExam(
        id: j['id'] as String,
        name: j['name'] as String,
        examDate: DateTime.parse(j['exam_date'] as String),
        location: j['location'] as String?,
        decisionNo: j['decision_no'] as String?,
        registrationDeadline: _date(j['registration_deadline']),
        note: j['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'exam_date': toSqlDate(examDate),
        'location': _blank(location),
        'decision_no': _blank(decisionNo),
        'registration_deadline': registrationDeadline?.toUtc().toIso8601String(),
        'note': _blank(note),
      };

  /// Clubs may still register (no deadline = open).
  bool isOpenAt(DateTime now) => registrationDeadline == null || !now.isAfter(registrationDeadline!);
  bool get isOpen => isOpenAt(DateTime.now());
}

enum ExamResult {
  pending('pending', 'Chờ kết quả'),
  passed('passed', 'Đạt'),
  failed('failed', 'Không đạt');

  final String value;
  final String label;

  const ExamResult(this.value, this.label);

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
  });

  factory BeltExamEntry.fromJson(Map<String, dynamic> j) => BeltExamEntry(
        id: j['id'] as String,
        examId: j['exam_id'] as String,
        clubId: j['club_id'] as String,
        athleteId: j['athlete_id'] as String?,
        fullName: j['full_name'] as String,
        birthYear: j['birth_year'] as int,
        gender: j['gender'] as String?,
        currentBelt: j['current_belt'] as String?,
        targetBelt: j['target_belt'] as String,
        result: ExamResult.parse(j['result']),
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'exam_id': examId,
        'club_id': clubId,
        'athlete_id': athleteId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'gender': _blank(gender),
        'current_belt': _blank(currentBelt),
        'target_belt': targetBelt.trim(),
        'result': result.value,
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
  examApplication('exam_application', 'Đơn đăng ký thi đai'),
  examDecision('exam_decision', 'Quyết định thăng đai'),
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
        kind: DocumentKind.parse(j['kind']),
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
        'kind': kind.value,
        'exam_id': examId,
        'tournament_id': tournamentId,
        'title': title.trim(),
        'file_path': filePath,
        'file_name': fileName,
        'mime_type': mimeType,
        'size_bytes': sizeBytes,
      };
}
