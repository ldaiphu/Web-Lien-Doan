import 'package:data/src/models.dart';

/// Where a loan stands: asked for, agreed to by the home club, or refused.
enum LoanStatus {
  pending('pending', 'Chờ CLB gốc đồng ý'),
  approved('approved', 'Đã đồng ý'),
  rejected('rejected', 'Bị từ chối');

  final String value;
  final String label;

  const LoanStatus(this.value, this.label);

  static LoanStatus parse(Object? v) => values.firstWhere((s) => s.value == v, orElse: () => pending);
}

/// An athlete of one club (the home club) lent to another club for one tournament: there the
/// athlete competes only for the borrower. The home club decides; the tournament's owners may too.
class AthleteLoan {
  final String id;
  final String tournamentId;
  final String athleteId;
  final String fromClubId;
  final String toClubId;
  final String fromClubName;
  final String toClubName;
  final LoanStatus status;
  final String? note;
  final DateTime? createdAt;
  final DateTime? decidedAt;

  /// The athlete's details, which the borrower cannot read from the home club's profiles.
  final String fullName;
  final int birthYear;
  final String? gender;
  final String? portraitPath;
  final String? beltRank;

  const AthleteLoan({
    required this.id,
    required this.tournamentId,
    required this.athleteId,
    required this.fromClubId,
    required this.toClubId,
    this.fromClubName = '',
    this.toClubName = '',
    this.status = LoanStatus.pending,
    this.note,
    this.createdAt,
    this.decidedAt,
    required this.fullName,
    required this.birthYear,
    this.gender,
    this.portraitPath,
    this.beltRank,
  });

  factory AthleteLoan.fromJson(Map<String, dynamic> j) => AthleteLoan(
        id: j['id'] as String,
        tournamentId: j['tournament_id'] as String,
        athleteId: j['athlete_id'] as String,
        fromClubId: j['from_club_id'] as String,
        toClubId: j['to_club_id'] as String,
        fromClubName: j['from_club_name'] as String? ?? '',
        toClubName: j['to_club_name'] as String? ?? '',
        status: LoanStatus.parse(j['status']),
        note: j['note'] as String?,
        createdAt: j['created_at'] == null ? null : DateTime.parse(j['created_at'] as String),
        decidedAt: j['decided_at'] == null ? null : DateTime.parse(j['decided_at'] as String),
        fullName: j['full_name'] as String,
        birthYear: (j['birth_year'] as num).toInt(),
        gender: j['gender'] as String?,
        portraitPath: j['portrait_path'] as String?,
        beltRank: j['belt_rank'] as String?,
      );

  bool get isApproved => status == LoanStatus.approved;
  bool get isPending => status == LoanStatus.pending;

  /// The athlete as a profile the borrower can pick in the registration form (its club stays the
  /// home club).
  Athlete get athlete => Athlete(
        id: athleteId,
        clubId: fromClubId,
        fullName: fullName,
        birthYear: birthYear,
        gender: gender,
        portraitPath: portraitPath,
        beltRank: beltRank,
      );

  AthleteLoan withStatus(LoanStatus s) => AthleteLoan(
        id: id,
        tournamentId: tournamentId,
        athleteId: athleteId,
        fromClubId: fromClubId,
        toClubId: toClubId,
        fromClubName: fromClubName,
        toClubName: toClubName,
        status: s,
        note: note,
        createdAt: createdAt,
        decidedAt: s == LoanStatus.pending ? null : DateTime.now(),
        fullName: fullName,
        birthYear: birthYear,
        gender: gender,
        portraitPath: portraitPath,
        beltRank: beltRank,
      );
}
