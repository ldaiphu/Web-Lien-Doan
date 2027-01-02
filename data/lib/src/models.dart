/// Plain data models mapped from the Supabase tables.
library;

import 'package:data/src/belts.dart';
import 'package:data/src/category_order.dart';
import 'package:data/src/certificate_print.dart';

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

  /// A unit outside the federation that signed up for one tournament without a code.
  final bool guest;
  final String? guestTournamentId;

  const Club({
    required this.id,
    required this.name,
    this.accessCode,
    this.codeExpiresAt,
    this.codeUpdatedAt,
    this.tournamentCode,
    this.tournamentCodeExpiresAt,
    this.guest = false,
    this.guestTournamentId,
  });

  factory Club.fromJson(Map<String, dynamic> j) => Club(
        id: j['id'] as String,
        name: j['name'] as String,
        accessCode: j['access_code'] as String?,
        codeExpiresAt: _date(j['code_expires_at']),
        codeUpdatedAt: _date(j['code_updated_at']),
        tournamentCode: j['tournament_code'] as String?,
        tournamentCodeExpiresAt: _date(j['tournament_code_expires_at']),
        guest: j['guest'] == true,
        guestTournamentId: j['guest_tournament_id'] as String?,
      );

  Club withTournamentCode(String? code, DateTime? expiresAt) => Club(
        id: id,
        name: name,
        accessCode: accessCode,
        codeExpiresAt: codeExpiresAt,
        codeUpdatedAt: codeUpdatedAt,
        tournamentCode: code,
        tournamentCodeExpiresAt: expiresAt,
        guest: guest,
        guestTournamentId: guestTournamentId,
      );

  /// Name for pickers: guest units are marked so they are not mistaken for member clubs.
  String get label => guest ? '$name (ngoài LĐ)' : name;

  bool get hasActiveCode =>
      accessCode != null && codeExpiresAt != null && codeExpiresAt!.isAfter(DateTime.now());

  bool get hasActiveTournamentCode =>
      tournamentCode != null && tournamentCodeExpiresAt != null && tournamentCodeExpiresAt!.isAfter(DateTime.now());
}

/// What one certificate scan of a profile says: the belt, the certificate number, the date of issue,
/// and for a belt earned elsewhere a photo of the decision recognising it (athlete-files, club folder).
class CertificateDetail {
  final String? belt;
  final String? number;
  final DateTime? date;
  final String? decisionPath;

  const CertificateDetail({this.belt, this.number, this.date, this.decisionPath});

  factory CertificateDetail.fromJson(Map<String, dynamic> j) => CertificateDetail(
        belt: normalizeBelt(_blankToNull(j['belt'] as String?)),
        number: _blankToNull(j['no'] as String?),
        date: _date(j['date']),
        decisionPath: _blankToNull(j['decision'] as String?),
      );

  Map<String, dynamic> toJson() => {
        'belt': normalizeBelt(belt),
        'no': _blankToNull(number),
        'date': date == null ? null : toSqlDate(date!),
        'decision': decisionPath,
      };

  CertificateDetail withDecision(String? path) => CertificateDetail(belt: belt, number: number, date: date, decisionPath: path);
}

class Athlete {
  final String? id;
  final String clubId;
  final String fullName;
  final int birthYear;

  /// Full birth date when known; its year is [birthYear], which ages, certificates and cards use.
  final DateTime? birthDate;
  final String? phone;

  /// Võ sinh: who to call and to send the tuition to.
  final String? parentName;
  final String? parentPhone;
  final String? gender;
  final String? beltRank;
  final String? beltCertificateNo;
  final DateTime? beltCertificateDate;
  final String? portraitPath;

  /// Up to three certificate scans (A4), highest first.
  final List<String> certificatePaths;

  /// Per certificate scan: shown in a portrait A4 frame (else landscape).
  final List<bool> certificatePortrait;

  /// Per certificate scan: belt, number, date of issue and decision photo. Profiles saved before
  /// these existed show [beltCertificateNo] / [beltCertificateDate] on the first scan.
  final List<CertificateDetail> certificateDetails;

  /// Trưởng CLB: scan of the federation's decision founding the club (A4 portrait).
  final String? clubDecisionPath;
  final MemberPosition position;

  /// Free text when [position] is [MemberPosition.other].
  final String? positionOther;

  /// Officials only (every position but võ sinh), like the board's profile: thường trú / tạm trú
  /// (a commune of Lâm Đồng), quê quán (a province), dân tộc, tôn giáo, trình độ văn hóa, nghề
  /// nghiệp, nơi công tác, trình độ chuyên môn and its files (documents bucket, `officials/<club>/`).
  final String? residence;
  final String? hometown;
  final String? ethnicity;
  final String? religion;
  final String? education;
  final String? occupation;
  final String? workplace;
  final String? qualification;
  final List<String> qualificationPaths;

  /// Giấy chứng nhận Liên đoàn: number, date of issue and a photo (athlete-files, club folder).
  final String? federationCertNo;
  final DateTime? federationCertDate;
  final String? federationCertPath;

  const Athlete({
    this.id,
    required this.clubId,
    required this.fullName,
    required this.birthYear,
    this.birthDate,
    this.phone,
    this.parentName,
    this.parentPhone,
    this.gender,
    this.beltRank,
    this.beltCertificateNo,
    this.beltCertificateDate,
    this.portraitPath,
    this.certificatePaths = const [],
    this.certificatePortrait = const [],
    this.certificateDetails = const [],
    this.clubDecisionPath,
    this.position = MemberPosition.student,
    this.positionOther,
    this.residence,
    this.hometown,
    this.ethnicity,
    this.religion,
    this.education,
    this.occupation,
    this.workplace,
    this.qualification,
    this.qualificationPaths = const [],
    this.federationCertNo,
    this.federationCertDate,
    this.federationCertPath,
  });

  factory Athlete.fromJson(Map<String, dynamic> j) {
    final paths = (j['certificate_paths'] as List?)?.cast<String>() ?? const <String>[];
    final legacy = j['certificate_path'] as String?;
    var details = [
      for (final d in (j['certificate_details'] as List?) ?? const []) CertificateDetail.fromJson((d as Map).cast<String, dynamic>()),
    ];
    final certNo = j['belt_certificate_no'] as String?;
    final certDate = _date(j['belt_certificate_date']);
    if (details.isEmpty && (_blankToNull(certNo) != null || certDate != null)) {
      details = [CertificateDetail(belt: normalizeBelt(j['belt_rank'] as String?), number: _blankToNull(certNo), date: certDate)];
    }
    return Athlete(
      id: j['id'] as String,
      clubId: j['club_id'] as String,
      fullName: j['full_name'] as String,
      birthYear: j['birth_year'] as int,
      birthDate: _date(j['birth_date']),
      phone: j['phone'] as String?,
      parentName: _blankToNull(j['parent_name'] as String?),
      parentPhone: _blankToNull(j['parent_phone'] as String?),
      gender: j['gender'] as String?,
      // Older profiles used free text ("Đai cam 7 Kyu"); show and save the new list's name.
      beltRank: normalizeBelt(j['belt_rank'] as String?),
      beltCertificateNo: j['belt_certificate_no'] as String?,
      beltCertificateDate: _date(j['belt_certificate_date']),
      portraitPath: j['portrait_path'] as String?,
      certificatePaths: paths.isEmpty && legacy != null ? [legacy] : paths,
      certificatePortrait: (j['certificate_portrait'] as List?)?.map((v) => v == true).toList() ?? const <bool>[],
      certificateDetails: details,
      clubDecisionPath: j['club_decision_path'] as String?,
      position: MemberPosition.parse(j['position']),
      positionOther: j['position_other'] as String?,
      residence: _blankToNull(j['residence'] as String?),
      hometown: _blankToNull(j['hometown'] as String?),
      ethnicity: _blankToNull(j['ethnicity'] as String?),
      religion: _blankToNull(j['religion'] as String?),
      education: _blankToNull(j['education'] as String?),
      occupation: _blankToNull(j['occupation'] as String?),
      workplace: _blankToNull(j['workplace'] as String?),
      qualification: _blankToNull(j['qualification'] as String?),
      qualificationPaths: ((j['qualification_paths'] as List?) ?? const []).cast<String>(),
      federationCertNo: _blankToNull(j['federation_cert_no'] as String?),
      federationCertDate: _date(j['federation_cert_date']),
      federationCertPath: j['federation_cert_path'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'club_id': clubId,
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'birth_date': birthDate == null ? null : toSqlDate(birthDate!),
        'phone': _blankToNull(phone),
        'parent_name': _blankToNull(parentName),
        'parent_phone': _blankToNull(parentPhone),
        'gender': _blankToNull(gender),
        'belt_rank': normalizeBelt(beltRank),
        'belt_certificate_no': _blankToNull(beltCertificateNo),
        'belt_certificate_date': beltCertificateDate == null ? null : toSqlDate(beltCertificateDate!),
        'portrait_path': portraitPath,
        'certificate_paths': certificatePaths.take(3).toList(),
        'certificate_portrait': [for (var i = 0; i < certificatePaths.length && i < 3; i++) isPortraitCertificate(i)],
        'certificate_details': [for (final d in certificateDetails.take(3)) d.toJson()],
        'club_decision_path': clubDecisionPath,
        // The legacy single image now lives in certificate_paths.
        'certificate_path': null,
        'position': position.value,
        'position_other': position == MemberPosition.other ? _blankToNull(positionOther) : null,
        'residence': _blankToNull(residence),
        'hometown': _blankToNull(hometown),
        'ethnicity': _blankToNull(ethnicity),
        'religion': _blankToNull(religion),
        'education': _blankToNull(education),
        'occupation': _blankToNull(occupation),
        'workplace': _blankToNull(workplace),
        'qualification': _blankToNull(qualification),
        'qualification_paths': qualificationPaths.take(5).toList(),
        'federation_cert_no': _blankToNull(federationCertNo),
        'federation_cert_date': federationCertDate == null ? null : toSqlDate(federationCertDate!),
        'federation_cert_path': federationCertPath,
      };

  /// "15/03/2012" when the full date is known, else "2012".
  String get birthLabel => birthDate == null
      ? '$birthYear'
      : '${'${birthDate!.day}'.padLeft(2, '0')}/${'${birthDate!.month}'.padLeft(2, '0')}/${birthDate!.year}';

  Athlete copyWith({
    DateTime? birthDate,
    String? beltRank,
    String? portraitPath,
    List<String>? certificatePaths,
    List<bool>? certificatePortrait,
    List<CertificateDetail>? certificateDetails,
    String? clubDecisionPath,
    List<String>? qualificationPaths,
    String? federationCertPath,
    bool clearPortrait = false,
    bool clearClubDecision = false,
    bool clearFederationCert = false,
  }) =>
      Athlete(
        id: id,
        clubId: clubId,
        fullName: fullName,
        birthYear: birthYear,
        birthDate: birthDate ?? this.birthDate,
        phone: phone,
        parentName: parentName,
        parentPhone: parentPhone,
        gender: gender,
        beltRank: beltRank ?? this.beltRank,
        beltCertificateNo: beltCertificateNo,
        beltCertificateDate: beltCertificateDate,
        portraitPath: clearPortrait ? null : (portraitPath ?? this.portraitPath),
        certificatePaths: certificatePaths ?? this.certificatePaths,
        certificatePortrait: certificatePortrait ?? this.certificatePortrait,
        certificateDetails: certificateDetails ?? this.certificateDetails,
        clubDecisionPath: clearClubDecision ? null : (clubDecisionPath ?? this.clubDecisionPath),
        position: position,
        positionOther: positionOther,
        residence: residence,
        hometown: hometown,
        ethnicity: ethnicity,
        religion: religion,
        education: education,
        occupation: occupation,
        workplace: workplace,
        qualification: qualification,
        qualificationPaths: qualificationPaths ?? this.qualificationPaths,
        federationCertNo: federationCertNo,
        federationCertDate: federationCertDate,
        federationCertPath: clearFederationCert ? null : (federationCertPath ?? this.federationCertPath),
      );

  /// Has a federation certificate (number or photo).
  bool get hasFederationCert => federationCertPath != null || (federationCertNo?.trim().isNotEmpty ?? false);

  /// Certificate scan [i] goes in a portrait A4 frame.
  bool isPortraitCertificate(int i) => i < certificatePortrait.length && certificatePortrait[i];

  /// What certificate scan [i] says (empty when nothing was entered).
  CertificateDetail certificateDetail(int i) => i < certificateDetails.length ? certificateDetails[i] : const CertificateDetail();

  /// "Trưởng CLB", "Võ sinh" or the coach's own text for "Khác".
  String get positionLabel =>
      position == MemberPosition.other ? (_blankToNull(positionOther) ?? MemberPosition.other.label) : position.label;

  /// Every image of the profile (portrait, certificates, club decision).
  List<String> get imagePaths => [
        ?portraitPath,
        ...certificatePaths,
        for (final d in certificateDetails) ?d.decisionPath,
        ?clubDecisionPath,
        ?federationCertPath,
      ];

  /// Has a belt certificate (number or scanned image).
  bool get isCertified => certificatePaths.isNotEmpty || (beltCertificateNo?.trim().isNotEmpty ?? false);
}

/// Order a list of people can be put in: by belt then birth year, or by birth year then belt.
enum PersonSort {
  beltDown('Cấp đai: cao đến thấp'),
  beltUp('Cấp đai: thấp đến cao'),
  oldest('Năm sinh: lớn tuổi trước'),
  youngest('Năm sinh: nhỏ tuổi trước');

  final String label;

  const PersonSort(this.label);

  bool get byYear => this == oldest || this == youngest;

  /// Compares two people by belt position (negative = no belt, always last) and birth year.
  int compare(int beltA, int yearA, int beltB, int yearB) {
    int belt(bool up) {
      if (beltA < 0 || beltB < 0) return (beltA < 0 ? 1 : 0) - (beltB < 0 ? 1 : 0);
      return up ? beltA.compareTo(beltB) : beltB.compareTo(beltA);
    }

    final year = this == youngest ? yearB.compareTo(yearA) : yearA.compareTo(yearB);
    if (byYear) return year != 0 ? year : belt(false);
    final b = belt(this == beltUp);
    return b != 0 ? b : year;
  }
}

/// List order on the member page: trưởng CLB, HLV, trợ giảng, võ sinh, khác; within each by
/// [sort] (the highest belt first, then the oldest); then by [compareNames].
int compareMembers(Athlete a, Athlete b, int Function(String, String) compareNames, {PersonSort sort = PersonSort.beltDown}) {
  final p = a.position.index.compareTo(b.position.index);
  if (p != 0) return p;
  final c = sort.compare(beltIndex(a.beltRank), a.birthYear, beltIndex(b.beltRank), b.birthYear);
  return c != 0 ? c : compareNames(a.fullName, b.fullName);
}

/// Individual category, or a team of at most 4 or 7 people.
enum CategoryKind {
  individual('individual', 'Cá nhân', 1),
  team4('team4', 'Đồng đội (tối đa 4 người)', 4),
  team7('team7', 'Đồng đội (tối đa 7 người)', 7);

  final String value;
  final String label;

  /// Most people in one entry (1 for individual categories).
  final int maxPeople;

  const CategoryKind(this.value, this.label, this.maxPeople);

  static CategoryKind parse(Object? v) => values.firstWhere((k) => k.value == v, orElse: () => individual);

  bool get isTeam => this != individual;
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

  /// Individual or team, keyed by category name (missing = individual).
  final Map<String, CategoryKind> categoryKinds;

  /// [kGenderMale] or [kGenderFemale], keyed by category name (missing = open to both).
  final Map<String, String> categoryGenders;

  /// Athletes of the next younger age group may register one group up (off when the tournament's
  /// regulations forbid it).
  final bool allowAgeUp;

  /// The draws are made in SET (licensed) and taken over from its file; off for a tournament
  /// without SET, whose draws are made on the site.
  final bool drawsInSet;

  /// Fees in VND: an athlete's first and further individual categories, one team of 4 / of 7.
  final int? feeIndividual1;
  final int? feeIndividual2;
  final int? feeTeam4;
  final int? feeTeam7;

  /// Who signs this tournament's certificates (QR page only, never shown on the tournament page).
  final String? signerName;
  final String? signerTitle;

  /// Background of the tournament card (public-media), null = default karate image.
  final String? coverPath;

  /// Tournament logo (public-media `tournament-logos/`), shown at the top right of the podium screen.
  final String? logoPath;

  /// Clubs may register from this moment (null = as soon as the tournament is published).
  final DateTime? registrationOpensAt;

  /// Body named on the tournament's certificates (null = the federation).
  final String? certificateIssuer;

  /// Added once per athlete entered after the deadline (staff only can still enter them).
  final int? feeLate;

  /// Where the details sit on this tournament's printed cards.
  final CardLayout cardLayout;

  /// Where the site prints on this tournament's certificate forms (saved apart from the rest).
  final CertificatePrintLayout certificatePrint;

  /// Picture of the blank certificate form (private documents, never printed).
  final String? certificateFormPath;

  /// The medal standings are kept from visitors and clubs until the award ceremony reveals them;
  /// the tournament's staff still see them. Saved apart from the rest ([toJson] leaves it out).
  final bool medalTallyHidden;

  /// The organisers' rule for holding a category: at least [minCategoryEntries] athletes (teams
  /// for a team category) from [minCategoryUnits] different units. Saved apart ([toJson] leaves them out).
  final int minCategoryEntries;
  final int minCategoryUnits;

  /// Kilograms an athlete may weigh over the class limit, or under the class below, and still pass
  /// the weigh-in, set at the scales by those who manage the tournament. Saved apart ([toJson]
  /// leaves it out).
  final double weighTolerance;

  /// The same for women, when the regulation gives them their own (null: [weighTolerance]).
  final double? weighToleranceFemale;

  /// The tolerance for an athlete of [gender] ("Nữ" takes [weighToleranceFemale] when set).
  double weighToleranceFor(String? gender) =>
      gender != null && categoryWords(gender).join(' ') == 'nu' && weighToleranceFemale != null ? weighToleranceFemale! : weighTolerance;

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
    this.categoryKinds = const {},
    this.categoryGenders = const {},
    this.allowAgeUp = true,
    this.drawsInSet = true,
    this.feeIndividual1,
    this.feeIndividual2,
    this.feeTeam4,
    this.feeTeam7,
    this.signerName,
    this.signerTitle,
    this.coverPath,
    this.logoPath,
    this.registrationOpensAt,
    this.certificateIssuer,
    this.feeLate,
    this.cardLayout = CardLayout.standard,
    this.certificatePrint = CertificatePrintLayout.standard,
    this.certificateFormPath,
    this.medalTallyHidden = false,
    this.minCategoryEntries = 3,
    this.minCategoryUnits = 3,
    this.weighTolerance = 0,
    this.weighToleranceFemale,
  });

  /// The categories come back in [sortCategories] order, whatever order they were saved in.
  factory Tournament.fromJson(Map<String, dynamic> j) {
    final ages = {
      for (final e in ((j['category_ages'] as Map?) ?? const {}).entries)
        if (e.value is Map) e.key as String: AgeGroup.fromJson((e.value as Map).cast<String, dynamic>()),
    };
    final kinds = {
      for (final e in ((j['category_kinds'] as Map?) ?? const {}).entries) e.key as String: CategoryKind.parse(e.value),
    };
    final genders = {
      for (final e in ((j['category_genders'] as Map?) ?? const {}).entries)
        if (kGenders.contains(e.value)) e.key as String: e.value as String,
    };
    return Tournament(
        id: j['id'] as String,
        name: j['name'] as String,
        startDate: DateTime.parse(j['start_date'] as String),
        days: j['days'] as int,
        categories: sortCategories((j['categories'] as List).cast<String>(), ages: ages, kinds: kinds, genders: genders),
        location: j['location'] as String?,
        decisionNo: j['decision_no'] as String?,
        registrationDeadline: _date(j['registration_deadline']),
        description: j['description'] as String?,
        categoryAges: ages,
        regulationPath: j['regulation_path'] as String?,
        regulationName: j['regulation_name'] as String?,
        athleteCardPath: j['athlete_card_path'] as String?,
        coachCardPath: j['coach_card_path'] as String?,
        resultsPublishedAt: _date(j['results_published_at']),
        categoryKinds: kinds,
        categoryGenders: genders,
        allowAgeUp: j['allow_age_up'] as bool? ?? true,
        drawsInSet: j['draws_in_set'] as bool? ?? true,
        feeIndividual1: (j['fee_individual_1'] as num?)?.toInt(),
        feeIndividual2: (j['fee_individual_2'] as num?)?.toInt(),
        feeTeam4: (j['fee_team_4'] as num?)?.toInt(),
        feeTeam7: (j['fee_team_7'] as num?)?.toInt(),
        signerName: j['signer_name'] as String?,
        signerTitle: j['signer_title'] as String?,
        coverPath: j['cover_path'] as String?,
        logoPath: j['logo_path'] as String?,
        registrationOpensAt: _date(j['registration_opens_at']),
        certificateIssuer: j['certificate_issuer'] as String?,
        feeLate: (j['fee_late'] as num?)?.toInt(),
        cardLayout: CardLayout.fromJson(j['card_layout']),
        certificatePrint: CertificatePrintLayout.fromJson(j['certificate_layout']),
        certificateFormPath: j['certificate_form_path'] as String?,
        medalTallyHidden: j['medal_tally_hidden'] as bool? ?? false,
        minCategoryEntries: (j['min_category_entries'] as num?)?.toInt() ?? 3,
        minCategoryUnits: (j['min_category_units'] as num?)?.toInt() ?? 3,
        weighTolerance: (num.tryParse('${j['weigh_tolerance'] ?? ''}') ?? 0).toDouble(),
        weighToleranceFemale: num.tryParse('${j['weigh_tolerance_female'] ?? ''}')?.toDouble(),
      );
  }

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'start_date': toSqlDate(startDate),
        'days': days,
        'categories': inCategoryOrder(categories),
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
        'category_kinds': {
          for (final e in categoryKinds.entries)
            if (categories.contains(e.key) && e.value.isTeam) e.key: e.value.value,
        },
        'category_genders': {
          for (final e in categoryGenders.entries)
            if (categories.contains(e.key) && kGenders.contains(e.value)) e.key: e.value,
        },
        'allow_age_up': allowAgeUp,
        'draws_in_set': drawsInSet,
        'fee_individual_1': feeIndividual1,
        'fee_individual_2': feeIndividual2,
        'fee_team_4': feeTeam4,
        'fee_team_7': feeTeam7,
        'signer_name': _blankToNull(signerName),
        'signer_title': _blankToNull(signerTitle),
        'cover_path': coverPath,
        'logo_path': logoPath,
        'registration_opens_at': registrationOpensAt?.toUtc().toIso8601String(),
        'certificate_issuer': _blankToNull(certificateIssuer),
        'fee_late': feeLate,
        'card_layout': cardLayout.toJson(),
      };

  Tournament copyWith({
    String? regulationPath,
    String? regulationName,
    String? athleteCardPath,
    String? coachCardPath,
    DateTime? registrationDeadline,
    CardLayout? cardLayout,
    CertificatePrintLayout? certificatePrint,
    String? certificateFormPath,
    bool clearCertificateForm = false,
    bool clearRegulation = false,
    bool clearAthleteCard = false,
    bool clearCoachCard = false,
    bool clearDeadline = false,
    DateTime? resultsPublishedAt,
    bool clearResultsPublished = false,
    bool? medalTallyHidden,
    bool? drawsInSet,
    int? minCategoryEntries,
    int? minCategoryUnits,
    double? weighTolerance,
    double? weighToleranceFemale,
    bool clearWeighToleranceFemale = false,
  }) =>
      Tournament(
        id: id,
        name: name,
        startDate: startDate,
        days: days,
        categories: categories,
        location: location,
        decisionNo: decisionNo,
        registrationDeadline: clearDeadline ? null : (registrationDeadline ?? this.registrationDeadline),
        description: description,
        categoryAges: categoryAges,
        regulationPath: clearRegulation ? null : (regulationPath ?? this.regulationPath),
        regulationName: clearRegulation ? null : (regulationName ?? this.regulationName),
        athleteCardPath: clearAthleteCard ? null : (athleteCardPath ?? this.athleteCardPath),
        coachCardPath: clearCoachCard ? null : (coachCardPath ?? this.coachCardPath),
        resultsPublishedAt: clearResultsPublished ? null : (resultsPublishedAt ?? this.resultsPublishedAt),
        categoryKinds: categoryKinds,
        categoryGenders: categoryGenders,
        allowAgeUp: allowAgeUp,
        drawsInSet: drawsInSet ?? this.drawsInSet,
        feeIndividual1: feeIndividual1,
        feeIndividual2: feeIndividual2,
        feeTeam4: feeTeam4,
        feeTeam7: feeTeam7,
        signerName: signerName,
        signerTitle: signerTitle,
        coverPath: coverPath,
        logoPath: logoPath,
        registrationOpensAt: registrationOpensAt,
        certificateIssuer: certificateIssuer,
        feeLate: feeLate,
        cardLayout: cardLayout ?? this.cardLayout,
        certificatePrint: certificatePrint ?? this.certificatePrint,
        certificateFormPath: clearCertificateForm ? null : (certificateFormPath ?? this.certificateFormPath),
        medalTallyHidden: medalTallyHidden ?? this.medalTallyHidden,
        minCategoryEntries: minCategoryEntries ?? this.minCategoryEntries,
        minCategoryUnits: minCategoryUnits ?? this.minCategoryUnits,
        weighTolerance: weighTolerance ?? this.weighTolerance,
        weighToleranceFemale: clearWeighToleranceFemale ? null : (weighToleranceFemale ?? this.weighToleranceFemale),
      );

  CategoryKind kindOf(String category) => categoryKinds[category] ?? CategoryKind.individual;
  bool isTeam(String category) => kindOf(category).isTeam;

  /// [names] (some of this tournament's categories, e.g. one athlete's) in [sortCategories] order.
  List<String> inCategoryOrder(Iterable<String> names) =>
      sortCategories(names, ages: categoryAges, kinds: categoryKinds, genders: categoryGenders);

  List<String> get individualCategories => [for (final c in categories) if (!isTeam(c)) c];
  List<String> get teamCategories => [for (final c in categories) if (isTeam(c)) c];

  /// Fee of one team entry in [category] (null for individual categories or when not set).
  int? teamFee(String category) => switch (kindOf(category)) {
        CategoryKind.team4 => feeTeam4,
        CategoryKind.team7 => feeTeam7,
        CategoryKind.individual => null,
      };

  bool get hasFees =>
      feeIndividual1 != null || feeIndividual2 != null || feeTeam4 != null || feeTeam7 != null || feeLate != null;

  /// "Kata cá nhân · Nam · Thiếu niên (12–14 tuổi)", as printed everywhere (forms, lists, exports).
  /// The gender and the age group are left out when the name already says them ("Kata cá nhân
  /// nam 11-15 tuổi").
  String categoryLabel(String category) {
    final age = categoryAges[category];
    final gender = categoryGenders[category];
    return [
      category,
      if (gender != null && !namesGender(category, gender)) gender,
      if (age != null && !namesAge(category, age)) age.label,
    ].join(' · ');
  }

  /// The category's name already says [gender] ("Kata cá nhân nam"), with or without
  /// diacritics, precomposed or typed as combining marks.
  static bool namesGender(String category, String gender) => categoryWords(category).contains(categoryWords(gender).join(' '));

  /// The category's name already gives [age]'s bounds ("Kata nam 11-15 tuổi", "Kumite nữ đến 10
  /// 30kg"); weights do not count ("30kg" is a word of its own).
  static bool namesAge(String category, AgeGroup age) {
    final bounds = [age.minAge, age.maxAge].nonNulls;
    if (bounds.isEmpty) return false;
    final words = categoryWords(category);
    return bounds.every((n) => words.contains('$n'));
  }

  /// Age in the tournament year (Vietnamese competitions count by birth year).
  int ageOf(int birthYear) => startDate.year - birthYear;

  /// Whether [birthYear] fits the category's age group, or the group just below it, since an athlete
  /// may register one age group up (true when the category has none).
  bool fitsAge(String category, int birthYear) {
    final group = categoryAges[category];
    return group == null || group.contains(ageOf(birthYear)) || movesUp(category, birthYear);
  }

  /// The next younger age group among this tournament's categories, below [category]'s (null when
  /// there is none, or when the tournament does not allow moving up). Of two groups ending at the
  /// same age, the wider one. A group that starts lower may end on this one's first age: "11–15"
  /// is the group under "trên 15" when that one is entered as from 15, so a 10-year-old (two groups
  /// down) does not get in.
  AgeGroup? lowerAgeGroup(String category) {
    final min = categoryAges[category]?.minAge;
    if (min == null || !allowAgeUp) return null;
    AgeGroup? lower;
    for (final g in categoryAges.values) {
      final max = g.maxAge;
      if (max == null || max > min || (g.minAge ?? -1) >= min) continue;
      if (lower == null || max > lower.maxAge! || (max == lower.maxAge! && (g.minAge ?? -1) < (lower.minAge ?? -1))) lower = g;
    }
    return lower;
  }

  /// [birthYear] is too young for the category's age group but belongs to the group just below it
  /// (or to a gap between the two): the athlete enters one group up.
  bool movesUp(String category, int birthYear) {
    final group = categoryAges[category];
    final lower = lowerAgeGroup(category);
    if (group == null || lower == null) return false;
    final age = ageOf(birthYear);
    return age < group.minAge! && (lower.minAge == null || age >= lower.minAge!);
  }

  /// "12–14 tuổi, hoặc vượt lên từ nhóm 9–11 tuổi" (null when the category has no age group).
  String? ageRule(String category) {
    final group = categoryAges[category];
    if (group == null) return null;
    final lower = lowerAgeGroup(category);
    return lower == null ? group.range : '${group.range}, hoặc vượt lên từ nhóm ${lower.range}';
  }

  /// Whether [gender] may enter the category (true when the category is open to both, or the
  /// gender is not known yet).
  bool fitsGender(String category, String? gender) {
    final g = categoryGenders[category];
    return g == null || gender == null || gender == g;
  }

  bool isOpenAt(DateTime now) =>
      !notYetOpenAt(now) && (registrationDeadline == null || !now.isAfter(registrationDeadline!));

  /// Registration has not started yet.
  bool notYetOpenAt(DateTime now) => registrationOpensAt != null && now.isBefore(registrationOpensAt!);

  /// Clubs may still register / change registrations.
  bool get isOpen => isOpenAt(DateTime.now());

  bool get notYetOpen => notYetOpenAt(DateTime.now());

  /// After the deadline: only staff can enter people, as late entries.
  bool get isPastDeadline => registrationDeadline != null && DateTime.now().isAfter(registrationDeadline!);

  DateTime get endDate => startDate.add(Duration(days: days - 1));

  /// The first day the results are kept from everyone but masters: 7 days after the tournament ended
  /// (SQL can_read_tournament_results; the same days as the purge job).
  DateTime get resultsArchivedFrom {
    final end = startDate.add(Duration(days: (days < 1 ? 1 : days) - 1));
    return DateTime(end.year, end.month, end.day + 8);
  }

  bool resultsArchivedAt(DateTime now) => !DateTime(now.year, now.month, now.day).isBefore(resultsArchivedFrom);
}

/// A stored picture of a unit outside the federation; [kept] while something still shows it.
class GuestFile {
  final String path;
  final int size;
  final bool kept;

  const GuestFile(this.path, this.size, {this.kept = false});
}

/// The logo printed at the top left of a card drawn on the default background.
enum CardLogo {
  /// The tournament's own logo, when it has one (else the federation's).
  tournament,
  federation,
}

/// Where the details sit on an A6 card (millimetres), set per tournament by masters so the
/// details fit the tournament's own template (phôi).
class CardLayout {
  /// Top and bottom edges of the details area (photo, name, categories).
  final double infoTop;
  final double infoBottom;

  /// Left and right margin of the details area.
  final double margin;

  /// Side of the QR code.
  final double qrSize;

  /// QR code in the top right corner (as in the federation's sample) or in the details area.
  final bool qrTopRight;

  /// The logo at the top left: the tournament's by default. Kept here so it needs no column of its
  /// own; it is not part of the details area ([sameArea]).
  final CardLogo logo;

  /// Built-in pictures picked for this tournament (keys of the app's list, empty = the first):
  /// [cover] on the tournament's card when no photo was uploaded, [background] on A6 cards without
  /// a template (phôi). Kept here like [logo]; not part of the details area.
  final String cover;
  final String background;

  const CardLayout({
    this.infoTop = 35,
    this.infoBottom = 123,
    this.margin = 6,
    this.qrSize = 18,
    this.qrTopRight = true,
    this.logo = CardLogo.tournament,
    this.cover = '',
    this.background = '',
  });

  static const CardLayout standard = CardLayout();

  static const double minInfoHeight = 60;

  factory CardLayout.fromJson(Object? v) {
    if (v is! Map) return standard;
    double read(String key, double fallback, double min, double max) {
      final x = v[key];
      return x is num ? x.toDouble().clamp(min, max) : fallback;
    }

    final top = read('info_top', standard.infoTop, 10, 70);
    final bottom = read('info_bottom', standard.infoBottom, 90, 145);
    return CardLayout(
      infoTop: top,
      infoBottom: bottom - top < minInfoHeight ? top + minInfoHeight : bottom,
      margin: read('margin', standard.margin, 2, 15),
      qrSize: read('qr_size', standard.qrSize, 14, 28),
      qrTopRight: v['qr_top_right'] is bool ? v['qr_top_right'] as bool : standard.qrTopRight,
      logo: v['logo'] == 'federation' ? CardLogo.federation : CardLogo.tournament,
      cover: _artKey(v['cover']),
      background: _artKey(v['background']),
    );
  }

  Map<String, dynamic> toJson() => this == standard
      ? const {}
      : {
          'info_top': infoTop,
          'info_bottom': infoBottom,
          'margin': margin,
          'qr_size': qrSize,
          'qr_top_right': qrTopRight,
          'logo': logo.name,
          if (cover.isNotEmpty) 'cover': cover,
          if (background.isNotEmpty) 'background': background,
        };

  static String _artKey(Object? v) => v is String && RegExp(r'^[a-z0-9-]{1,30}$').hasMatch(v) ? v : '';

  CardLayout copyWith({
    double? infoTop,
    double? infoBottom,
    double? margin,
    double? qrSize,
    bool? qrTopRight,
    CardLogo? logo,
    String? cover,
    String? background,
  }) =>
      CardLayout(
        infoTop: infoTop ?? this.infoTop,
        infoBottom: infoBottom ?? this.infoBottom,
        margin: margin ?? this.margin,
        qrSize: qrSize ?? this.qrSize,
        qrTopRight: qrTopRight ?? this.qrTopRight,
        logo: logo ?? this.logo,
        cover: cover ?? this.cover,
        background: background ?? this.background,
      );

  @override
  bool operator ==(Object other) =>
      other is CardLayout &&
      other.infoTop == infoTop &&
      other.infoBottom == infoBottom &&
      other.margin == margin &&
      other.qrSize == qrSize &&
      other.qrTopRight == qrTopRight &&
      other.logo == logo &&
      other.cover == cover &&
      other.background == background;

  /// The same details area and QR code as [other], whatever the logo and pictures.
  bool sameArea(CardLayout other) => copyWith(logo: other.logo, cover: other.cover, background: other.background) == other;

  @override
  int get hashCode => Object.hash(infoTop, infoBottom, margin, qrSize, qrTopRight, logo, cover, background);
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

  /// "Thiếu niên (12–14 tuổi)"; just the range when the name says the same ("Đến 10 tuổi", "11-15").
  String get label => name.trim().isEmpty || _sameWords(name, range) ? range : '${name.trim()} ($range)';

  /// Compares letters and digits only, without diacritics (precomposed or typed as combining marks,
  /// as some keyboards do) and without the word "tuổi".
  static bool _sameWords(String a, String b) {
    String key(String s) {
      final buf = StringBuffer();
      for (final ch in s.toLowerCase().split('')) {
        final i = _viAccented.indexOf(ch);
        final c = i >= 0 ? _viPlain[i] : ch;
        if (RegExp(r'[a-z0-9]').hasMatch(c)) buf.write(c);
      }
      return buf.toString().replaceAll('tuoi', '');
    }

    return key(a) == key(b);
  }

  static const _viAccented = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  static const _viPlain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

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

  /// Team number of the club in a team category (null for individual categories).
  final int? teamNo;

  /// Code behind the QR on this person's card (set by the server).
  final String? cardCode;

  /// Entered after the registration deadline (set by the server; adds the late fee).
  final bool isLate;

  /// Account that entered the row (set by the server).
  final String? createdBy;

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
    this.teamNo,
    this.cardCode,
    this.isLate = false,
    this.createdBy,
  });

  /// The same entry in another category (moved after the weigh-in, or merged).
  Registration withCategory(String category) => Registration(
        id: id,
        tournamentId: tournamentId,
        clubId: clubId,
        athleteId: athleteId,
        fullName: fullName,
        birthYear: birthYear,
        gender: gender,
        category: category,
        portraitPath: portraitPath,
        createdAt: createdAt,
        isCoach: isCoach,
        teamNo: teamNo,
        cardCode: cardCode,
        isLate: isLate,
        createdBy: createdBy,
      );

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
        teamNo: (j['team_no'] as num?)?.toInt(),
        cardCode: j['card_code'] as String?,
        isLate: j['is_late'] == true,
        createdBy: j['created_by'] as String?,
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
        'team_no': isCoach ? null : teamNo,
      };

  /// One team of a club in a team category.
  String get teamKey => '$tournamentId|$clubId|$category|${teamNo ?? 1}';

  /// Same person within a tournament (one athlete may enter several categories).
  String get personKey => '$tournamentId|$clubId|${isCoach ? 'hlv|' : ''}${fullName.trim().toLowerCase()}|$birthYear';
}

/// The name a club competes under in one tournament ("tên đơn vị tham gia"); without a row the
/// club's own name is used. It prints on that tournament's cards, lists, results and certificates.
class TournamentUnit {
  final String tournamentId;
  final String clubId;
  final String unitName;

  const TournamentUnit({required this.tournamentId, required this.clubId, required this.unitName});

  factory TournamentUnit.fromJson(Map<String, dynamic> j) => TournamentUnit(
        tournamentId: j['tournament_id'] as String,
        clubId: j['club_id'] as String,
        unitName: j['unit_name'] as String,
      );

  String get key => '$tournamentId|$clubId';
}

/// Roles of a club's officials at a tournament (cán bộ đơn vị), kept apart from athletes.
const List<String> kCoachRoles = ['Trưởng đoàn', 'Huấn luyện viên', 'Săn sóc viên'];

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
