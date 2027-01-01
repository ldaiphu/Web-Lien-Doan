/// Clubs' requests to hold a tournament, and the federation's book of decision numbers
/// ("Số: n/QĐ-LĐKRT"), which gives every decision the site makes the next number of its year.
library;

import 'package:data/src/federation_models.dart' show ExamJudge;

/// The kinds of decision the book numbers.
abstract final class DecisionKind {
  static const tournamentApproval = 'tournament_approval';
  static const tournamentPlan = 'tournament_plan';
  static const tournamentCommittee = 'tournament_committee';
  static const examBoard = 'exam_board';
  static const examRecognition = 'exam_recognition';
  static const other = 'other';

  static String label(String kind) => switch (kind) {
        tournamentApproval => 'Cho phép tổ chức giải',
        tournamentPlan => 'Tổ chức giải',
        tournamentCommittee => 'Thành lập Ban tổ chức giải',
        examBoard => 'Thành lập Ban giám khảo',
        examRecognition => 'Công nhận kết quả thi đai',
        _ => 'Khác',
      };
}

/// A number given from the book.
class DecisionNumber {
  final String id;
  final int year;
  final int number;
  final String kind;
  final String? refId;
  final String title;
  final DateTime issuedAt;

  const DecisionNumber({
    required this.id,
    required this.year,
    required this.number,
    required this.kind,
    this.refId,
    required this.title,
    required this.issuedAt,
  });

  factory DecisionNumber.fromJson(Map<String, dynamic> j) => DecisionNumber(
        id: j['id'] as String,
        year: (j['year'] as num).toInt(),
        number: (j['number'] as num).toInt(),
        kind: j['kind'] as String? ?? DecisionKind.other,
        refId: j['ref_id'] as String?,
        title: j['title'] as String? ?? '',
        issuedAt: DateTime.parse(j['issued_at'] as String).toLocal(),
      );

  /// "12/QĐ-LĐKRT".
  String get label => '$number/QĐ-LĐKRT';
}

/// The federation's own decisions about a tournament it holds: the decision organising it (its
/// number is the tournament's "Số quyết định tổ chức") and the one forming its organising committee.
class TournamentDecisions {
  final String? planNo;
  final List<ExamJudge> committee;
  final String? committeeNo;

  const TournamentDecisions({this.planNo, this.committee = const [], this.committeeNo});

  factory TournamentDecisions.fromJson(Map<String, dynamic> j) => TournamentDecisions(
        planNo: j['decision_no'] as String?,
        committee: [
          for (final x in (j['organizing_committee'] as List?) ?? const []) ExamJudge.fromJson(Map<String, dynamic>.from(x as Map)),
        ],
        committeeNo: j['committee_decision_no'] as String?,
      );

  Map<String, dynamic> toJson() {
    String? text(String? s) => (s ?? '').trim().isEmpty ? null : s!.trim();
    return {
      'decision_no': text(planNo),
      'organizing_committee': [for (final m in committee) if (m.name.trim().isNotEmpty) m.toJson()],
      'committee_decision_no': text(committeeNo),
    };
  }

  /// The roles of an organising committee, and the committee to start from.
  static const roles = ['Trưởng ban', 'Phó Trưởng ban', 'Ủy viên', 'Thư ký'];
  static const standard = ['Trưởng ban', 'Phó Trưởng ban', 'Ủy viên', 'Ủy viên', 'Thư ký'];
}

enum TournamentRequestStatus {
  pending('Chờ duyệt'),
  approved('Đã duyệt'),
  rejected('Không duyệt');

  final String label;
  const TournamentRequestStatus(this.label);

  static TournamentRequestStatus of(String? v) => values.firstWhere((s) => s.name == v, orElse: () => pending);
}

/// A club's request to hold a tournament.
class TournamentRequest {
  final String? id;
  final String clubId;
  final String name;
  final DateTime startDate;
  final int days;
  final String location;
  final String commune;
  final int? expectedAthletes;

  /// The categories the club plans, one per line.
  final String categories;
  final String note;

  /// Runs the tournament on the federation's website, for [webFee]; null on requests sent
  /// before the question was asked.
  final bool? useWeb;

  /// The website fee, set by the server from the price list of the day the request was sent.
  final int? webFee;
  final TournamentRequestStatus status;
  final String? rejectReason;
  final String? decisionId;

  /// The decision's number in the federation's book ("n/QĐ-LĐKRT").
  final int? decisionNo;
  final DateTime? decisionDate;
  final String? tournamentId;
  final DateTime? createdAt;

  const TournamentRequest({
    this.id,
    required this.clubId,
    required this.name,
    required this.startDate,
    this.days = 1,
    this.location = '',
    this.commune = '',
    this.expectedAthletes,
    this.categories = '',
    this.note = '',
    this.useWeb,
    this.webFee,
    this.status = TournamentRequestStatus.pending,
    this.rejectReason,
    this.decisionId,
    this.decisionNo,
    this.decisionDate,
    this.tournamentId,
    this.createdAt,
  });

  static DateTime? _day(Object? v) => v == null ? null : DateTime.parse(v as String);

  factory TournamentRequest.fromJson(Map<String, dynamic> j) => TournamentRequest(
        id: j['id'] as String?,
        clubId: j['club_id'] as String,
        name: j['name'] as String? ?? '',
        startDate: DateTime.parse(j['start_date'] as String),
        days: (j['days'] as num?)?.toInt() ?? 1,
        location: j['location'] as String? ?? '',
        commune: j['commune'] as String? ?? '',
        expectedAthletes: (j['expected_athletes'] as num?)?.toInt(),
        categories: j['categories'] as String? ?? '',
        note: j['note'] as String? ?? '',
        useWeb: j['use_web'] as bool?,
        webFee: (j['web_fee'] as num?)?.toInt(),
        status: TournamentRequestStatus.of(j['status'] as String?),
        rejectReason: j['reject_reason'] as String?,
        decisionId: j['decision_id'] as String?,
        decisionNo: (j['decision_no'] as num?)?.toInt(),
        decisionDate: _day(j['decision_date']),
        tournamentId: j['tournament_id'] as String?,
        createdAt: j['created_at'] == null ? null : DateTime.parse(j['created_at'] as String).toLocal(),
      );

  /// What a club writes; the status and the decision are the federation's.
  Map<String, dynamic> toJson() {
    String day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    String? text(String s) => s.trim().isEmpty ? null : s.trim();
    return {
      'club_id': clubId,
      'name': name.trim(),
      'start_date': day(startDate),
      'days': days,
      'location': location.trim(),
      'commune': text(commune),
      'expected_athletes': expectedAthletes,
      'categories': text(categories),
      'note': text(note),
      'use_web': useWeb,
    };
  }

  TournamentRequest copyWith({
    String? id,
    int? webFee,
    TournamentRequestStatus? status,
    String? rejectReason,
    String? decisionId,
    int? decisionNo,
    DateTime? decisionDate,
    String? tournamentId,
    DateTime? createdAt,
  }) =>
      TournamentRequest(
        id: id ?? this.id,
        clubId: clubId,
        name: name,
        startDate: startDate,
        days: days,
        location: location,
        commune: commune,
        expectedAthletes: expectedAthletes,
        categories: categories,
        note: note,
        useWeb: useWeb,
        webFee: webFee ?? this.webFee,
        status: status ?? this.status,
        rejectReason: rejectReason ?? this.rejectReason,
        decisionId: decisionId ?? this.decisionId,
        decisionNo: decisionNo ?? this.decisionNo,
        decisionDate: decisionDate ?? this.decisionDate,
        tournamentId: tournamentId ?? this.tournamentId,
        createdAt: createdAt ?? this.createdAt,
      );

  /// "12/QĐ-LĐKRT", once approved.
  String? get decisionLabel => decisionNo == null ? null : '$decisionNo/QĐ-LĐKRT';

  bool get pending => status == TournamentRequestStatus.pending;
  bool get approved => status == TournamentRequestStatus.approved;

  /// Approved, and its tournament still has to be made on the website.
  bool get needsTournament => approved && tournamentId == null && useWeb != false;
}
