import 'dart:convert';
import 'dart:typed_data';

import 'category_order.dart';
import 'models.dart';
import 'vi_text.dart';

/// Athlete entries of one tournament as Sportdata SET's "Import" panel → "Import Athlete Entry"
/// reads them (SET v13, help text in SET.jar): CSV in UTF-8 without a byte order mark, fields
/// separated by ';', no header row, one line per entry, 26 columns:
///
///  1 club name · 2 club short name · 3 country code · 4 first name · 5 last name · 6 sex (m/f) ·
///  7 date of birth (YYYY-MM-DD) · 8 category name · 9 sex of category (m/f, empty = mixed) ·
///  10 team category (t, empty = individual) · 11 team name · 12 minimum age · 13 age no longer
///  allowed · 14–26 optional (ids, weight, size, belts, photo, email, comment, passport, seeding,
///  region, external id).
///
/// SET finds a club by its name and country, and a category by its name; a name it does not know
/// yet is created, with the sex and ages of the line. The categories alone ([categoryRows], for
/// "Import Categories (for Athletes)") and the units' officials ([officialRows], for "Import Coach,
/// Referee, Official Entry") have files of their own, in the same CSV form ([csvOf], [bytesOf]).
class SetEntryExport {
  /// The tournament's people as SET rows, in the order of [rows].
  final List<List<String>> rows;

  /// Athletes (by person) and team entries in the file.
  final int athletes;
  final int teams;

  const SetEntryExport._(this.rows, this.athletes, this.teams);

  /// Vietnam in SET's list of nations.
  static const String country = 'VIE';

  /// SET's club short name is at most 25 characters.
  static const int shortNameMax = 25;

  /// SET's "Seeding" column, counted from 0.
  static const int seedColumn = 23;

  /// [registrations] may hold other tournaments' and officials' rows; they are left out.
  /// [unitName] is the name a club competes under in this tournament. [seedOf] gives an entry's
  /// seed, written into column 24 ("Seeding"); a team's members carry the team's seed.
  factory SetEntryExport.of(
    Tournament t,
    Iterable<Registration> registrations, {
    required String Function(String clubId) unitName,
    int? Function(Registration r)? seedOf,
  }) {
    final list = [for (final r in registrations) if (r.tournamentId == t.id && !r.isCoach) r];
    final order = t.inCategoryOrder(t.categories);
    int rank(String c) {
      final i = order.indexOf(c);
      return i < 0 ? order.length : i;
    }

    final units = {for (final r in list) r.clubId: clubName(unitName(r.clubId))};
    list.sort((a, b) {
      final u = _key(units[a.clubId]!).compareTo(_key(units[b.clubId]!));
      if (u != 0) return u;
      final c = rank(a.category).compareTo(rank(b.category));
      if (c != 0) return c;
      final n = (a.teamNo ?? 1).compareTo(b.teamNo ?? 1);
      if (n != 0) return n;
      return _key(a.fullName).compareTo(_key(b.fullName));
    });

    // a club's teams in more than one team category carry the category in their name, so two
    // "Đội 1" never become one team in SET
    final teamCategories = <String, Set<String>>{};
    for (final r in list) {
      if (t.isTeam(r.category)) (teamCategories[r.clubId] ??= {}).add(r.category);
    }

    final names = spacedNames(t);
    final rows = <List<String>>[];
    for (final r in list) {
      final unit = units[r.clubId]!;
      final team = t.isTeam(r.category);
      final category = categoryName(r.category);
      final (from, tooOld) = ages(t, r.category);
      final seed = seedOf?.call(r);
      final (first, last) = splitName(r.fullName);
      rows.add([
        unit,
        shortName(unit),
        country,
        first,
        last,
        sex(r.gender),
        '${r.birthYear.toString().padLeft(4, '0')}-01-01',
        names[r.category] ?? category,
        categorySex(t, r.category),
        team ? 't' : '',
        team ? teamName(unit, r.teamNo, category, manyCategories: (teamCategories[r.clubId]?.length ?? 0) > 1) : '',
        '$from',
        '$tooOld',
        // columns 14–23 stay empty; SET reads column 24 as a whole number
        if (seed != null) ...[for (var i = 13; i < seedColumn; i++) '', '$seed'],
      ]);
    }
    return SetEntryExport._(
      rows,
      {for (final r in list) r.personKey}.length,
      {for (final r in list) if (t.isTeam(r.category)) r.teamKey}.length,
    );
  }

  /// The file's text: one line per row, '\n' between lines and after the last.
  String get csv => csvOf(rows);

  /// [csv] as UTF-8 bytes, without a byte order mark (SET would read it into the first club name).
  Uint8List get bytes => bytesOf(rows);

  static String csvOf(List<List<String>> rows) => rows.map((r) => r.join(';')).map((l) => '$l\n').join();

  static Uint8List bytesOf(List<List<String>> rows) => Uint8List.fromList(utf8.encode(csvOf(rows)));

  /// Every category of the tournament in its order, as "Import Categories (for Athletes)" reads
  /// them: 1 name · 2 sex (m/f, empty = mixed) · 3 minimum age · 4 age no longer allowed · 5 team
  /// category (t, empty = individual) · 6 entry fee (optional, left empty: the tournament's fees
  /// depend on how many categories a person enters) · 7 external id (optional). Categories nobody
  /// entered are included, so the draws can be set up before the entries come in.
  /// In [youngestFirst] order.
  static List<List<String>> categoryRows(Tournament t) => [
        for (final MapEntry(key: c, value: name) in spacedNames(t).entries)
          [name, categorySex(t, c), '${ages(t, c).$1}', '${ages(t, c).$2}', t.isTeam(c) ? 't' : ''],
      ];

  /// The categories in [youngestFirst] order under the names SET gets. SET sorts every list by category
  /// name, where "trên 15" comes before "từ 11-15" and "đến 10" last. So the younger the age group, the
  /// more [ageGap]s stand before the age in the name: a space sorts before any letter. SET's categories
  /// import keeps two spaces in a row but its athletes import makes them one, which put every entry in a
  /// new category of its own (seen in SET 13 on 2026-12-28). So each gap is a space and a no-break space,
  /// which neither import touches, and no two plain spaces ever touch. The athletes file uses the same names.
  static Map<String, String> spacedNames(Tournament t) {
    final order = [for (final c in youngestFirst(t)) if (categoryName(c).isNotEmpty) c];
    AgeGroup? age(String c) => t.categoryAges[c];
    final groups = {for (final c in order) if (age(c) case final a?) (a.minAge, a.maxAge)}.toList();
    String spaced(String c) {
      final name = categoryName(c);
      final a = age(c);
      final at = _beforeAge.firstMatch(name);
      if (a == null || at == null || at.start == 0) return name;
      return '${name.substring(0, at.start)}${ageGap * (groups.length - groups.indexOf((a.minAge, a.maxAge)))}${name.substring(at.end)}';
    }

    return {for (final c in order) c: spaced(c)};
  }

  /// One step of the gap before the age in [spacedNames]: a space, then a no-break space.
  static const ageGap = ' \u00a0';

  /// Where the age starts in a category name ("lứa 11-15", "nhóm 2", "từ 11", "đến 10", "trên 15").
  static final _beforeAge = RegExp(r'\s*(?=lứa|nhóm|từ|đến|dưới|trên|\d)', caseSensitive: false);

  /// One age group after the other, the youngest first; within a group Kata cá nhân, Kata đồng đội,
  /// Kumite cá nhân, Kumite đồng đội, as in the tournament's order. No age group comes last.
  static List<String> youngestFirst(Tournament t) {
    final order = t.inCategoryOrder(t.categories);
    final keys = [for (final c in order) CategorySortKey.of(c, age: t.categoryAges[c], kind: t.kindOf(c), gender: t.categoryGenders[c])];
    final at = [for (var i = 0; i < order.length; i++) i]
      ..sort((a, b) {
        final from = keys[a].ageFrom.compareTo(keys[b].ageFrom);
        if (from != 0) return from;
        final to = keys[a].ageTo.compareTo(keys[b].ageTo);
        return to != 0 ? to : a.compareTo(b);
      });
    return [for (final i in at) order[i]];
  }

  /// SET's role for each of the units' positions ([kCoachRoles]): a coach, or an official with
  /// role 5 ("Others") and the position as its text, so SET prints "Trưởng đoàn" as it is.
  static (String type, String roleId, String text) officialRole(String position) =>
      position == 'Huấn luyện viên' ? ('coach', '5', '') : ('official', '5', clean(position, _nameChars));

  /// The units' officials, as "Import Coach, Referee, Official Entry" reads them: 1 club name ·
  /// 2 club short name · 3 country code · 4 first name · 5 last name · 6 sex · 7 date of birth ·
  /// 8 type (coach, referee, official) · 9 role id (1 medical, 2 representative, 3 press, 4 physio,
  /// 5 others) · 10 text of role 5 for an official · 11–20 optional. By unit, then position.
  static List<List<String>> officialRows(Tournament t, Iterable<Registration> registrations, {required String Function(String clubId) unitName}) {
    final list = [for (final r in registrations) if (r.tournamentId == t.id && r.isCoach) r];
    int rank(String role) {
      final i = kCoachRoles.indexOf(role);
      return i < 0 ? kCoachRoles.length : i;
    }

    final units = {for (final r in list) r.clubId: clubName(unitName(r.clubId))};
    list.sort((a, b) {
      final u = _key(units[a.clubId]!).compareTo(_key(units[b.clubId]!));
      if (u != 0) return u;
      final p = rank(a.category).compareTo(rank(b.category));
      return p != 0 ? p : _key(a.fullName).compareTo(_key(b.fullName));
    });
    return [
      for (final r in list)
        if (officialRole(r.category) case (final type, final role, final text))
          if (splitName(r.fullName) case (final first, final last))
            [
              units[r.clubId]!,
              shortName(units[r.clubId]!),
              country,
              first,
              last,
              sex(r.gender),
              '${r.birthYear.toString().padLeft(4, '0')}-01-01',
              type,
              role,
              text,
            ],
    ];
  }

  /// Precomposed letters, single spaces, and none of [forbidden] (each becomes a space, '(' and ')'
  /// a dash as SET writes them itself).
  static String clean(String s, String forbidden) {
    var out = composeVi(s).replaceAll('(', ' - ').replaceAll(')', ' - ');
    for (final ch in forbidden.split('')) {
      out = out.replaceAll(ch, ' ');
    }
    return out.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'( - )+'), ' - ').trim().replaceAll(RegExp(r'^- |\s-$'), '').trim();
  }

  /// SET refuses these in club, category and team names.
  static const String _nameChars = ':;\\"\'<>*';

  /// ... and these too in people's names.
  static const String _personChars = '.,:;\\/"\'<>*';

  static String clubName(String s) => _cut(clean(s, _nameChars), 230);

  /// A team's name in SET: "Unit - Đội n", plus " - category" when the unit has teams in more
  /// than one team category ([unit] and [category] already cleaned).
  static String teamName(String unit, int? teamNo, String category, {required bool manyCategories}) =>
      _cut([unit, 'Đội ${teamNo ?? 1}', if (manyCategories) category].join(' - '), 240);

  static String categoryName(String s) => _cut(clean(s, _nameChars), 240);

  /// The unit's name cut at a word, to fit SET's [shortNameMax].
  static String shortName(String unit) {
    if (unit.length <= shortNameMax) return unit;
    final cut = unit.substring(0, shortNameMax);
    final space = cut.lastIndexOf(' ');
    return (space > 0 ? cut.substring(0, space) : cut).replaceAll(RegExp(r'[\s-]+$'), '');
  }

  /// Vietnamese order: the given name is the last word ("An"), the rest is the family name
  /// ("Nguyễn Văn"). A single word is the given name.
  static (String first, String last) splitName(String fullName) {
    final words = clean(fullName, _personChars).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return ('', '');
    return (_cut(words.last, 100), _cut(words.take(words.length - 1).join(' '), 100));
  }

  /// "Nam" → m, "Nữ" → f, anything else empty.
  static String sex(String? gender) {
    final g = categoryWords(gender ?? '').join(' ');
    return g == 'nam' ? 'm' : (g == 'nu' ? 'f' : '');
  }

  /// The category's sex: its setting, else the words "nam" / "nữ" in its name, else mixed (empty).
  static String categorySex(Tournament t, String category) {
    final set = sex(t.categoryGenders[category]);
    if (set.isNotEmpty) return set;
    final man = Tournament.namesGender(category, 'Nam');
    final woman = Tournament.namesGender(category, 'Nữ');
    return man == woman ? '' : (man ? 'm' : 'f');
  }

  /// SET's "age from" and "age no longer allowed", counted by year as the tournament counts them.
  /// When the tournament lets athletes enter one age group up, "age from" starts at the group
  /// below, so those entries pass SET's age check. Without an age group: 0 and 100.
  static (int, int) ages(Tournament t, String category) {
    final group = t.categoryAges[category];
    if (group == null) return (0, 100);
    final lower = t.lowerAgeGroup(category);
    final from = lower != null ? (lower.minAge ?? 0) : (group.minAge ?? 0);
    final tooOld = group.maxAge == null ? 100 : group.maxAge! + 1;
    return (from, tooOld);
  }

  /// Sort key: lower case without diacritics.
  static String _key(String s) => categoryWords(s).join(' ');

  static String _cut(String s, int max) => s.length <= max ? s : s.substring(0, max).trim();
}
