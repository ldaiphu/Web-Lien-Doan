/// Plain data models mapped from the Supabase tables.
library;

import 'package:data/src/belts.dart';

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

  /// Code for accounts that only use the "Giải đấu" page (master only).
  final String? tournamentCode;
  final DateTime? tournamentCodeExpiresAt;

  const Club({
    required this.id,
    required this.name,
    this.accessCode,
    this.codeExpiresAt,
    this.codeUpdatedAt,
    this.tournamentCode,
    this.tournamentCodeExpiresAt,
  });

  factory Club.fromJson(Map<String, dynamic> j) => Club(
        id: j['id'] as String,
        name: j['name'] as String,
        accessCode: j['access_code'] as String?,
        codeExpiresAt: _date(j['code_expires_at']),
        codeUpdatedAt: _date(j['code_updated_at']),
        tournamentCode: j['tournament_code'] as String?,
        tournamentCodeExpiresAt: _date(j['tournament_code_expires_at']),
      );

  Club withTournamentCode(String? code, DateTime? expiresAt) => Club(
        id: id,
        name: name,
        accessCode: accessCode,
        codeExpiresAt: codeExpiresAt,
        codeUpdatedAt: codeUpdatedAt,
        tournamentCode: code,
        tournamentCodeExpiresAt: expiresAt,
      );

  bool get hasActiveCode =>
      accessCode != null && codeExpiresAt != null && codeExpiresAt!.isAfter(DateTime.now());

  bool get hasActiveTournamentCode =>
      tournamentCode != null && tournamentCodeExpiresAt != null && tournamentCodeExpiresAt!.isAfter(DateTime.now());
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

  /// Up to three certificate scans (A4 landscape), highest first.
  final List<String> certificatePaths;
  final MemberPosition position;

  /// Free text when [position] is [MemberPosition.other].
  final String? positionOther;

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
    this.certificatePaths = const [],
    this.position = MemberPosition.student,
    this.positionOther,
  });

  factory Athlete.fromJson(Map<String, dynamic> j) {
    final paths = (j['certificate_paths'] as List?)?.cast<String>() ?? const <String>[];
    final legacy = j['certificate_path'] as String?;
    return Athlete(
      id: j['id'] as String,
      clubId: j['club_id'] as String,
      fullName: j['full_name'] as String,
      birthYear: j['birth_year'] as int,
      phone: j['phone'] as String?,
      gender: j['gender'] as String?,
      // Older profiles used free text ("Đai cam 7 Kyu"); show and save the new list's name.
      beltRank: normalizeBelt(j['belt_rank'] as String?),
      beltCertificateNo: j['belt_certificate_no'] as String?,
      beltCertificateDate: _date(j['belt_certificate_date']),
      portraitPath: j['portrait_path'] as String?,
      certificatePaths: paths.isEmpty && legacy != null ? [legacy] : paths,
      position: MemberPosition.parse(j['position']),
      positionOther: j['position_other'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'club_id': clubId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'phone': _blankToNull(phone),
        'gender': _blankToNull(gender),
        'belt_rank': normalizeBelt(beltRank),
        'belt_certificate_no': _blankToNull(beltCertificateNo),
        'belt_certificate_date': beltCertificateDate == null ? null : toSqlDate(beltCertificateDate!),
        'portrait_path': portraitPath,
        'certificate_paths': certificatePaths.take(3).toList(),
        // The legacy single image now lives in certificate_paths.
        'certificate_path': null,
        'position': position.value,
        'position_other': position == MemberPosition.other ? _blankToNull(positionOther) : null,
      };

  Athlete copyWith({
    String? beltRank,
    String? portraitPath,
    List<String>? certificatePaths,
    bool clearPortrait = false,
  }) =>
      Athlete(
        id: id,
        clubId: clubId,
        fullName: fullName,
        birthYear: birthYear,
        phone: phone,
        gender: gender,
        beltRank: beltRank ?? this.beltRank,
        beltCertificateNo: beltCertificateNo,
        beltCertificateDate: beltCertificateDate,
        portraitPath: clearPortrait ? null : (portraitPath ?? this.portraitPath),
        certificatePaths: certificatePaths ?? this.certificatePaths,
        position: position,
        positionOther: positionOther,
      );

  /// "Trưởng CLB", "Võ sinh" or the coach's own text for "Khác".
  String get positionLabel =>
      position == MemberPosition.other ? (_blankToNull(positionOther) ?? MemberPosition.other.label) : position.label;

  /// Has a belt certificate (number or scanned image).
  bool get isCertified => certificatePaths.isNotEmpty || (beltCertificateNo?.trim().isNotEmpty ?? false);
}

/// List order on the member page: trưởng CLB, HLV, trợ giảng, võ sinh, khác; then by [compareNames].
int compareMembers(Athlete a, Athlete b, int Function(String, String) compareNames) {
  final p = a.position.index.compareTo(b.position.index);
  return p != 0 ? p : compareNames(a.fullName, b.fullName);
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

  /// Age group of each category, keyed by category name.
  final Map<String, AgeGroup> categoryAges;

  /// Regulations file (documents bucket, public folder `regulations/`).
  final String? regulationPath;
  final String? regulationName;

  /// Blank card templates for this tournament (public-media), null = default design.
  final String? athleteCardPath;
  final String? coachCardPath;
  final DateTime? resultsPublishedAt;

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
    this.categoryAges = const {},
    this.regulationPath,
    this.regulationName,
    this.athleteCardPath,
    this.coachCardPath,
    this.resultsPublishedAt,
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
        categoryAges: {
          for (final e in ((j['category_ages'] as Map?) ?? const {}).entries)
            if (e.value is Map) e.key as String: AgeGroup.fromJson((e.value as Map).cast<String, dynamic>()),
        },
        regulationPath: j['regulation_path'] as String?,
        regulationName: j['regulation_name'] as String?,
        athleteCardPath: j['athlete_card_path'] as String?,
        coachCardPath: j['coach_card_path'] as String?,
        resultsPublishedAt: _date(j['results_published_at']),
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
        'category_ages': {
          for (final e in categoryAges.entries)
            if (categories.contains(e.key)) e.key: e.value.toJson(),
        },
        'regulation_path': regulationPath,
        'regulation_name': regulationName,
        'athlete_card_path': athleteCardPath,
        'coach_card_path': coachCardPath,
      };

  Tournament copyWith({
    String? regulationPath,
    String? regulationName,
    String? athleteCardPath,
    String? coachCardPath,
    bool clearRegulation = false,
    bool clearAthleteCard = false,
    bool clearCoachCard = false,
  }) =>
      Tournament(
        id: id,
        name: name,
        startDate: startDate,
        days: days,
        categories: categories,
        location: location,
        decisionNo: decisionNo,
        registrationDeadline: registrationDeadline,
        description: description,
        categoryAges: categoryAges,
        regulationPath: clearRegulation ? null : (regulationPath ?? this.regulationPath),
        regulationName: clearRegulation ? null : (regulationName ?? this.regulationName),
        athleteCardPath: clearAthleteCard ? null : (athleteCardPath ?? this.athleteCardPath),
        coachCardPath: clearCoachCard ? null : (coachCardPath ?? this.coachCardPath),
        resultsPublishedAt: resultsPublishedAt,
      );

  /// "Kata cá nhân nam · Thiếu niên (12–14 tuổi)".
  String categoryLabel(String category) {
    final age = categoryAges[category];
    return age == null ? category : '$category · ${age.label}';
  }

  /// Age in the tournament year (Vietnamese competitions count by birth year).
  int ageOf(int birthYear) => startDate.year - birthYear;

  /// Whether [birthYear] fits the category's age group (true when the category has none).
  bool fitsAge(String category, int birthYear) => categoryAges[category]?.contains(ageOf(birthYear)) ?? true;

  bool isOpenAt(DateTime now) => registrationDeadline == null || !now.isAfter(registrationDeadline!);

  /// Clubs may still register / change registrations.
  bool get isOpen => isOpenAt(DateTime.now());

  DateTime get endDate => startDate.add(Duration(days: days - 1));
}

/// Age group of a tournament category ("Thiếu niên", 12–14 tuổi).
class AgeGroup {
  final String name;
  final int? minAge;
  final int? maxAge;

  const AgeGroup(this.name, {this.minAge, this.maxAge});

  factory AgeGroup.fromJson(Map<String, dynamic> j) => AgeGroup(
        j['name'] as String? ?? '',
        minAge: (j['min'] as num?)?.toInt(),
        maxAge: (j['max'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {'name': name.trim(), 'min': minAge, 'max': maxAge};

  bool contains(int age) => (minAge == null || age >= minAge!) && (maxAge == null || age <= maxAge!);

  String get range {
    if (minAge != null && maxAge != null) return '$minAge–$maxAge tuổi';
    if (minAge != null) return 'từ $minAge tuổi';
    if (maxAge != null) return 'đến $maxAge tuổi';
    return 'mọi lứa tuổi';
  }

  String get label => name.trim().isEmpty ? range : '${name.trim()} ($range)';

  @override
  bool operator ==(Object other) =>
      other is AgeGroup && other.name == name && other.minAge == minAge && other.maxAge == maxAge;

  @override
  int get hashCode => Object.hash(name, minAge, maxAge);
}

/// Common age groups offered in the category editor (the admin can also type their own).
const List<AgeGroup> kAgeGroupPresets = [
  AgeGroup('Nhi đồng', maxAge: 8),
  AgeGroup('Thiếu nhi', minAge: 9, maxAge: 11),
  AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
  AgeGroup('Trẻ', minAge: 15, maxAge: 17),
  AgeGroup('Tuyển', minAge: 18, maxAge: 35),
  AgeGroup('Trung niên', minAge: 36),
];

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

  /// Coach (HLV) registrations use [category] for the role in the team ("Huấn luyện viên").
  final bool isCoach;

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
    this.isCoach = false,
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
        isCoach: j['kind'] == 'coach',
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
        'kind': isCoach ? 'coach' : 'athlete',
      };

  /// Same person within a tournament (one athlete may enter several categories).
  String get personKey => '$tournamentId|$clubId|${isCoach ? 'hlv|' : ''}${fullName.trim().toLowerCase()}|$birthYear';
}

/// Roles a club can register coaches for at a tournament.
const List<String> kCoachRoles = ['Trưởng đoàn', 'Huấn luyện viên', 'Trợ lý huấn luyện viên'];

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
  final int coaches;
  final int entries;
  final Map<String, int> byCategory;

  const TournamentStats({
    required this.clubs,
    required this.male,
    required this.female,
    this.coaches = 0,
    this.entries = 0,
    this.byCategory = const {},
  });

  factory TournamentStats.fromJson(Map<String, dynamic> j) => TournamentStats(
        clubs: j['clubs'] as int,
        male: j['male'] as int,
        female: j['female'] as int,
        coaches: (j['coaches'] as int?) ?? 0,
        entries: (j['entries'] as int?) ?? 0,
        byCategory: {
          for (final e in ((j['by_category'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
        },
      );
}

/// Club the current session acts for: a coach (HLV) account or an access-code session.
class ClubAccess {
  final String clubId;
  final String clubName;

  /// When the access code stops working (null for coach accounts).
  final DateTime? expiresAt;

  /// Coach name (null for access-code sessions).
  final String? coachName;

  /// Position of a club account (null for tournament-only accounts and code sessions).
  final MemberPosition? position;

  /// False: the account / code only opens the "Giải đấu" page.
  final bool fullAccess;

  const ClubAccess({
    required this.clubId,
    required this.clubName,
    this.expiresAt,
    this.coachName,
    this.position,
    this.fullAccess = true,
  });

  factory ClubAccess.fromJson(Map<String, dynamic> j, {bool fullAccess = true}) => ClubAccess(
        clubId: j['id'] as String,
        clubName: j['name'] as String,
        expiresAt: _date(j['code_expires_at']),
        fullAccess: fullAccess,
      );
}
