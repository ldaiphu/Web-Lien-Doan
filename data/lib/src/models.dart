/// Plain data models mapped from the Supabase tables.
library;

const String kGenderMale = 'Nam';
const String kGenderFemale = 'Nữ';
const List<String> kGenders = [kGenderMale, kGenderFemale];

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blankToNull(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// yyyy-MM-dd for Postgres `date` columns.
String toSqlDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Club {
  final String id;
  final String name;
  final String? accessCode;
  final DateTime? codeExpiresAt;
  final DateTime? codeUpdatedAt;

  const Club({required this.id, required this.name, this.accessCode, this.codeExpiresAt, this.codeUpdatedAt});

  factory Club.fromJson(Map<String, dynamic> j) => Club(
        id: j['id'] as String,
        name: j['name'] as String,
        accessCode: j['access_code'] as String?,
        codeExpiresAt: _date(j['code_expires_at']),
        codeUpdatedAt: _date(j['code_updated_at']),
      );

  bool get hasActiveCode =>
      accessCode != null && codeExpiresAt != null && codeExpiresAt!.isAfter(DateTime.now());
}

class Athlete {
  final String? id;
  final String clubId;
  final String fullName;
  final int birthYear;
  final String? phone;
  final String? gender;
  final String? beltRank;
  final String? beltCertificateNo;
  final DateTime? beltCertificateDate;
  final String? portraitPath;
  final String? certificatePath;

  const Athlete({
    this.id,
    required this.clubId,
    required this.fullName,
    required this.birthYear,
    this.phone,
    this.gender,
    this.beltRank,
    this.beltCertificateNo,
    this.beltCertificateDate,
    this.portraitPath,
    this.certificatePath,
  });

  factory Athlete.fromJson(Map<String, dynamic> j) => Athlete(
        id: j['id'] as String,
        clubId: j['club_id'] as String,
        fullName: j['full_name'] as String,
        birthYear: j['birth_year'] as int,
        phone: j['phone'] as String?,
        gender: j['gender'] as String?,
        beltRank: j['belt_rank'] as String?,
        beltCertificateNo: j['belt_certificate_no'] as String?,
        beltCertificateDate: _date(j['belt_certificate_date']),
        portraitPath: j['portrait_path'] as String?,
        certificatePath: j['certificate_path'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'club_id': clubId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'phone': _blankToNull(phone),
        'gender': _blankToNull(gender),
        'belt_rank': _blankToNull(beltRank),
        'belt_certificate_no': _blankToNull(beltCertificateNo),
        'belt_certificate_date': beltCertificateDate == null ? null : toSqlDate(beltCertificateDate!),
        'portrait_path': portraitPath,
        'certificate_path': certificatePath,
      };

  /// Has a belt certificate (number or scanned image).
  bool get isCertified => certificatePath != null || (beltCertificateNo?.trim().isNotEmpty ?? false);
}

class Tournament {
  final String? id;
  final String name;
  final DateTime startDate;
  final int days;
  final List<String> categories;
  final String? location;

  /// Number of the federation's decision organising the tournament.
  final String? decisionNo;

  /// After this moment clubs can no longer change registrations (null = open).
  final DateTime? registrationDeadline;
  final String? description;

  const Tournament({
    this.id,
    required this.name,
    required this.startDate,
    required this.days,
    required this.categories,
    this.location,
    this.decisionNo,
    this.registrationDeadline,
    this.description,
  });

  factory Tournament.fromJson(Map<String, dynamic> j) => Tournament(
        id: j['id'] as String,
        name: j['name'] as String,
        startDate: DateTime.parse(j['start_date'] as String),
        days: j['days'] as int,
        categories: (j['categories'] as List).cast<String>(),
        location: j['location'] as String?,
        decisionNo: j['decision_no'] as String?,
        registrationDeadline: _date(j['registration_deadline']),
        description: j['description'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'start_date': toSqlDate(startDate),
        'days': days,
        'categories': categories,
        'location': _blankToNull(location),
        'decision_no': _blankToNull(decisionNo),
        'registration_deadline': registrationDeadline?.toUtc().toIso8601String(),
        'description': _blankToNull(description),
      };

  bool isOpenAt(DateTime now) => registrationDeadline == null || !now.isAfter(registrationDeadline!);

  /// Clubs may still register / change registrations.
  bool get isOpen => isOpenAt(DateTime.now());

  DateTime get endDate => startDate.add(Duration(days: days - 1));
}

class Registration {
  final String? id;
  final String? tournamentId;
  final String clubId;
  final String? athleteId;
  final String fullName;
  final int birthYear;
  final String gender;
  final String category;
  final String? portraitPath;
  final DateTime? createdAt;

  const Registration({
    this.id,
    required this.tournamentId,
    required this.clubId,
    this.athleteId,
    required this.fullName,
    required this.birthYear,
    required this.gender,
    required this.category,
    this.portraitPath,
    this.createdAt,
  });

  factory Registration.fromJson(Map<String, dynamic> j) => Registration(
        id: j['id'] as String,
        tournamentId: j['tournament_id'] as String?,
        clubId: j['club_id'] as String,
        athleteId: j['athlete_id'] as String?,
        fullName: j['full_name'] as String,
        birthYear: j['birth_year'] as int,
        gender: j['gender'] as String,
        category: j['category'] as String,
        portraitPath: j['portrait_path'] as String?,
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'tournament_id': tournamentId,
        'club_id': clubId,
        'athlete_id': athleteId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'gender': gender,
        'category': category,
        'portrait_path': portraitPath,
      };

  /// Same person within a tournament (one athlete may enter several categories).
  String get personKey => '$tournamentId|$clubId|${fullName.trim().toLowerCase()}|$birthYear';
}

class OverviewStats {
  final int athletes;
  final int clubs;
  final int certified;

  const OverviewStats({required this.athletes, required this.clubs, required this.certified});

  factory OverviewStats.fromJson(Map<String, dynamic> j) =>
      OverviewStats(athletes: j['athletes'] as int, clubs: j['clubs'] as int, certified: j['certified'] as int);
}

class TournamentStats {
  final int clubs;
  final int male;
  final int female;

  const TournamentStats({required this.clubs, required this.male, required this.female});

  factory TournamentStats.fromJson(Map<String, dynamic> j) =>
      TournamentStats(clubs: j['clubs'] as int, male: j['male'] as int, female: j['female'] as int);
}

/// Club the current session acts for: a coach (HLV) account or an access-code session.
class ClubAccess {
  final String clubId;
  final String clubName;

  /// When the access code stops working (null for coach accounts).
  final DateTime? expiresAt;

  /// Coach name (null for access-code sessions).
  final String? coachName;

  const ClubAccess({required this.clubId, required this.clubName, this.expiresAt, this.coachName});

  factory ClubAccess.fromJson(Map<String, dynamic> j) => ClubAccess(
        clubId: j['id'] as String,
        clubName: j['name'] as String,
        expiresAt: _date(j['code_expires_at']),
      );
}
