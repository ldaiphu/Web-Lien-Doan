/// The federation's referees, and those running one tournament.
library;

import 'club_people.dart' show nameKey;

/// Rank of a referee's licence, highest first (as the organisers' report counts them).
enum RefereeLevel {
  international('international', 'Trọng tài quốc tế'),
  national('national', 'Trọng tài quốc gia'),
  provincial('provincial', 'Trọng tài tỉnh'),
  none('', 'Chưa có cấp bậc');

  const RefereeLevel(this.key, this.label);
  final String key;
  final String label;

  static RefereeLevel fromKey(String? key) => values.firstWhere((l) => l.key == (key ?? ''), orElse: () => none);
}

/// What a referee is licensed for, each at grade B or A. Kept as one text: "Kata A, Kumite phụ B".
const kRefereeLicences = ['Kata', 'Kumite phụ', 'Kumite chính'];
const kLicenceGrades = ['B', 'A'];

/// The grade held per kind of licence; kinds not held are left out.
Map<String, String> licenceGrades(String licence) {
  final parts = {for (final p in licence.split(',')) p.trim()};
  return {
    for (final k in kRefereeLicences)
      for (final g in kLicenceGrades)
        if (parts.contains('$k $g')) k: g,
  };
}

String licenceText(Map<String, String> grades) => [for (final k in kRefereeLicences) if (grades[k] != null) '$k ${grades[k]}'].join(', ');

/// One person on the federation's list of referees.
class Referee {
  final String? id;
  final String fullName;
  final int? birthYear;

  /// Club or body the referee belongs to.
  final String unit;
  final RefereeLevel level;

  /// Licences held ([licenceText]), e.g. "Kata A, Kumite chính B".
  final String licence;
  final String phone;

  const Referee({
    this.id,
    required this.fullName,
    this.birthYear,
    this.unit = '',
    this.level = RefereeLevel.none,
    this.licence = '',
    this.phone = '',
  });

  factory Referee.fromJson(Map<String, dynamic> j) => Referee(
        id: j['id'] as String?,
        fullName: j['full_name'] as String? ?? '',
        birthYear: (j['birth_year'] as num?)?.toInt(),
        unit: j['unit'] as String? ?? '',
        level: RefereeLevel.fromKey(j['level'] as String?),
        licence: j['licence'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'full_name': fullName.trim(),
        'birth_year': birthYear,
        'unit': unit.trim(),
        'level': level.key,
        'licence': licence.trim(),
        'phone': phone.trim(),
      };
}

/// A referee's task in a tournament. The entry keeps its own copy of the name, unit and rank, so it
/// reads the same after the federation's list changes; [refereeId] is null for someone typed by hand.
class TournamentReferee {
  static const chief = 'Tổng trọng tài';
  static const deputy = 'Phó tổng trọng tài';
  static const matChief = 'Trưởng sàn';
  static const matDeputy = 'Phó sàn';
  static const judge = 'Trọng tài';
  static const secretary = 'Thư ký sàn';
  static const scoreboard = 'Tổ bảng điểm';

  /// In the order they are listed.
  static const roles = [chief, deputy, matChief, matDeputy, judge, secretary, scoreboard];
  static const maxPeople = 100;

  final String? refereeId;
  final String name;
  final String unit;
  final RefereeLevel level;
  final String licence;
  final String role;

  /// Mat number; null: every mat, or not decided yet.
  final int? mat;

  const TournamentReferee({
    this.refereeId,
    required this.name,
    this.unit = '',
    this.level = RefereeLevel.none,
    this.licence = '',
    this.role = judge,
    this.mat,
  });

  TournamentReferee.of(Referee r)
      : this(refereeId: r.id, name: r.fullName.trim(), unit: r.unit.trim(), level: r.level, licence: r.licence.trim());

  TournamentReferee copyWith({String? role, int? Function()? mat}) => TournamentReferee(
        refereeId: refereeId,
        name: name,
        unit: unit,
        level: level,
        licence: licence,
        role: role ?? this.role,
        mat: mat == null ? this.mat : mat(),
      );

  factory TournamentReferee.fromJson(Map<String, dynamic> j) => TournamentReferee(
        refereeId: j['referee_id'] as String?,
        name: j['name'] as String? ?? '',
        unit: j['unit'] as String? ?? '',
        level: RefereeLevel.fromKey(j['level'] as String?),
        licence: j['licence'] as String? ?? '',
        role: j['role'] as String? ?? judge,
        mat: (j['mat'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        if (refereeId != null) 'referee_id': refereeId,
        'name': name,
        'unit': unit,
        'level': level.key,
        'licence': licence,
        'role': role,
        if (mat != null) 'mat': mat,
      };

  /// The chief and the chief's deputies run the whole tournament: they never belong to a mat.
  bool get wholeTournament => role == chief || role == deputy;

  /// Table staff (secretaries, scoreboards) are not counted as referees.
  bool get atTable => role == secretary || role == scoreboard;

  bool isPerson(Referee r) => refereeId != null ? refereeId == r.id : nameKey(name) == nameKey(r.fullName);

  int get _rank {
    final i = roles.indexOf(role);
    return i < 0 ? roles.length : i;
  }

  /// Chief and deputies, then mat by mat with its head first, then those without a mat.
  static int compare(TournamentReferee a, TournamentReferee b) {
    final lead = (a._rank < 2 ? a._rank : 2).compareTo(b._rank < 2 ? b._rank : 2);
    if (lead != 0) return lead;
    if (a._rank < 2) return nameKey(a.name).compareTo(nameKey(b.name));
    final mat = (a.mat ?? 99).compareTo(b.mat ?? 99);
    if (mat != 0) return mat;
    final rank = a._rank.compareTo(b._rank);
    return rank != 0 ? rank : nameKey(a.name).compareTo(nameKey(b.name));
  }
}

/// The "Trọng tài điều hành" section of the organisers' report. Table staff are counted apart from
/// the referees.
String refereeReportText(List<TournamentReferee> people) {
  String nn(int n) => n.toString().padLeft(2, '0');
  String names(String role) => [for (final p in people) if (p.role == role) p.name].join(', ');
  final judges = [for (final p in people) if (!p.atTable) p];
  // ranks are not always recorded: with none, only the number is given
  final byLevel = [
    if (judges.any((p) => p.level != RefereeLevel.none))
      for (final l in RefereeLevel.values)
      if (judges.where((p) => p.level == l).length case final n when n > 0)
        '+ ${l == RefereeLevel.none ? 'Trọng tài khác' : l.label}: ${nn(n)} trọng tài',
  ];
  return [
    for (final role in [TournamentReferee.chief, TournamentReferee.deputy])
      if (names(role).isNotEmpty) '- $role: ${names(role)};',
    '- Số lượng: ${nn(judges.length)} trọng tài.${byLevel.isEmpty ? '' : ' Trong đó:'}',
    for (final (i, l) in byLevel.indexed) '$l${i == byLevel.length - 1 ? '.' : ';'}',
    for (final role in [TournamentReferee.secretary, TournamentReferee.scoreboard])
      if (people.where((p) => p.role == role).length case final n when n > 0) '- $role: ${nn(n)} người.',
  ].join('\n');
}

/// How strong a referee is, for sharing them out evenly: the rank first, then the licences.
int _strength(TournamentReferee p) {
  final g = licenceGrades(p.licence);
  int points(String kind, int b, int a) => switch (g[kind]) { 'A' => a, 'B' => b, _ => 0 };
  const byLevel = {RefereeLevel.international: 30, RefereeLevel.national: 20, RefereeLevel.provincial: 10, RefereeLevel.none: 0};
  return byLevel[p.level]! + points('Kumite chính', 3, 4) + points('Kumite phụ', 1, 2) + points('Kata', 1, 2);
}

/// Shares [people] out over [mats] mats. Heads and deputies of a mat are named and placed by hand
/// first and stay where they are; one without a mat goes to a mat still lacking that role. Then the
/// referees: numbers differ by one at most and people of one unit are spread over the mats. Ranks and
/// licences do not matter in tournaments of the province and below; with [byRank] those who may
/// referee Kumite ("Kumite chính") and each rank are spread too. Secretaries and scoreboard staff are
/// each shared out apart. The chief and the chief's deputies get no mat.
List<TournamentReferee> spreadReferees(List<TournamentReferee> people, int mats, {bool byRank = false}) {
  int byStrength(TournamentReferee a, TournamentReferee b) {
    final s = byRank ? _strength(b).compareTo(_strength(a)) : 0;
    return s != 0 ? s : nameKey(a.name).compareTo(nameKey(b.name));
  }

  List<TournamentReferee> withRole(String role) => [for (final p in people) if (p.role == role) p]..sort(byStrength);
  bool placed(TournamentReferee p) => (p.mat ?? 0) >= 1 && p.mat! <= mats;
  final heads = withRole(TournamentReferee.matChief);
  final deputies = withRole(TournamentReferee.matDeputy);
  final judges = [
    for (final p in people)
      if (!p.wholeTournament && !p.atTable && p.role != TournamentReferee.matChief && p.role != TournamentReferee.matDeputy) p,
  ]..sort(byStrength);
  final out = [for (final p in people) if (p.wholeTournament) p.copyWith(mat: () => null)];
  bool mainReferee(TournamentReferee p) => byRank && licenceGrades(p.licence).containsKey('Kumite chính');

  void put(TournamentReferee p, int m, List<List<TournamentReferee>> onMat) {
    onMat[m].add(p);
    out.add(p.copyWith(mat: () => m + 1));
  }

  /// The mat with the lowest [cost], compared figure by figure.
  int cheapest(List<int> Function(int mat) cost) {
    var best = 0;
    for (var m = 1; m < mats; m++) {
      final a = cost(m), b = cost(best);
      final k = [for (var i = 0; i < a.length; i++) i].where((i) => a[i] != b[i]).firstOrNull;
      if (k != null && a[k] < b[k]) best = m;
    }
    return best;
  }

  void deal(List<TournamentReferee> group, List<List<TournamentReferee>> onMat) {
    // how many each mat ends up with, so that spreading by licence and rank cannot unbalance them
    final sizes = [for (final m in onMat) m.length];
    for (final _ in group) {
      sizes[cheapest((m) => [sizes[m]])]++;
    }
    for (final p in [...group.where(mainReferee), ...group.where((p) => !mainReferee(p))]) {
      final unit = nameKey(p.unit);
      int count(int m, bool Function(TournamentReferee) test) => onMat[m].where(test).length;
      put(
        p,
        cheapest((m) => [
              onMat[m].length < sizes[m] ? 0 : 1,
              if (mainReferee(p)) count(m, mainReferee),
              if (byRank) count(m, (o) => o.level == p.level),
              unit.isEmpty ? 0 : count(m, (o) => nameKey(o.unit) == unit),
              byRank ? onMat[m].fold(0, (sum, o) => sum + _strength(o)) : onMat[m].length,
            ]),
        onMat,
      );
    }
  }

  final referees = [for (var m = 0; m < mats; m++) <TournamentReferee>[]];
  // those placed by hand first, so the others see which mats still lack one
  final leaders = [...heads, ...deputies];
  for (final p in leaders.where(placed)) {
    put(p, p.mat! - 1, referees);
  }
  for (final p in leaders.where((p) => !placed(p))) {
    put(p, cheapest((m) => [referees[m].where((o) => o.role == p.role).length, referees[m].length]), referees);
  }
  deal(judges, referees);
  for (final role in [TournamentReferee.secretary, TournamentReferee.scoreboard]) {
    deal(withRole(role), [for (var m = 0; m < mats; m++) <TournamentReferee>[]]);
  }
  return out..sort(TournamentReferee.compare);
}

/// "Sàn 1: 5 trọng tài, 1 thư ký, 2 bảng điểm", one line per mat in use, then those without one.
List<String> refereeMatLines(List<TournamentReferee> people) {
  String count(Iterable<TournamentReferee> on) {
    int n(bool Function(TournamentReferee) test) => on.where(test).length;
    return [
      for (final (k, label) in [
        (n((p) => !p.atTable), 'trọng tài'),
        (n((p) => p.role == TournamentReferee.secretary), 'thư ký'),
        (n((p) => p.role == TournamentReferee.scoreboard), 'bảng điểm'),
      ])
        if (k > 0) '$k $label',
    ].join(', ');
  }

  final mats = {for (final p in people) ?p.mat}.toList()..sort();
  final waiting = [
    for (final p in people)
      if (p.mat == null && !p.wholeTournament) p,
  ];
  return [
    for (final m in mats) 'Sàn $m: ${count(people.where((p) => p.mat == m))}',
    if (mats.isNotEmpty && waiting.isNotEmpty) 'Chưa xếp sàn: ${count(waiting)}',
  ];
}
