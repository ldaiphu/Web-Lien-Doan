import 'package:data/src/federation_models.dart';

/// One unit in the medal standings of a tournament.
class MedalTallyRow {
  /// The club's id, or `name:<printed name>` for a result without a club.
  final String key;
  final String? clubId;
  final String name;
  final int gold;
  final int silver;

  /// Places 3 and 4: every category gives two bronze medals.
  final int bronze;

  /// Units with the same medals share a rank (1, 2, 2, 4…).
  final int rank;

  const MedalTallyRow({
    required this.key,
    required this.clubId,
    required this.name,
    required this.gold,
    required this.silver,
    required this.bronze,
    required this.rank,
  });

  int get total => gold + silver + bronze;
}

/// Medal standings ("tổng sắp huy chương") of a tournament by unit: most gold first, then
/// silver, then bronze; the total does not rank. A team medal counts once for its unit,
/// since the results keep one row per team.
class MedalTally {
  final List<MedalTallyRow> rows;

  /// Categories that have at least one result.
  final int categories;

  const MedalTally({required this.rows, required this.categories});

  int get gold => rows.fold(0, (n, r) => n + r.gold);
  int get silver => rows.fold(0, (n, r) => n + r.silver);
  int get bronze => rows.fold(0, (n, r) => n + r.bronze);
  int get total => gold + silver + bronze;
  bool get isEmpty => rows.isEmpty;

  /// [unitName] gives the name a result's unit competes under; units with equal medals
  /// are listed by [compareNames] (plain comparison by default).
  static MedalTally compute(
    Iterable<TournamentResult> results, {
    required String Function(TournamentResult r) unitName,
    int Function(String a, String b)? compareNames,
  }) {
    final names = <String, String>{};
    final ids = <String, String?>{};
    final counts = <String, List<int>>{};
    final categories = <String>{};
    for (final r in results) {
      if (r.place < 1 || r.place > 4) continue;
      final name = unitName(r).trim();
      final key = r.clubId ?? 'name:${name.toLowerCase()}';
      names.putIfAbsent(key, () => name);
      ids[key] = r.clubId;
      final c = counts.putIfAbsent(key, () => [0, 0, 0]);
      c[r.place == 1 ? 0 : (r.place == 2 ? 1 : 2)]++;
      categories.add(r.category);
    }
    int better(List<int> a, List<int> b) {
      for (var i = 0; i < 3; i++) {
        if (a[i] != b[i]) return b[i].compareTo(a[i]);
      }
      return 0;
    }

    final compare = compareNames ?? (String a, String b) => a.compareTo(b);
    final keys = counts.keys.toList()
      ..sort((a, b) {
        final m = better(counts[a]!, counts[b]!);
        return m != 0 ? m : compare(names[a]!, names[b]!);
      });
    final rows = <MedalTallyRow>[];
    for (final (i, k) in keys.indexed) {
      final c = counts[k]!;
      final rank = i > 0 && better(counts[keys[i - 1]]!, c) == 0 ? rows[i - 1].rank : i + 1;
      rows.add(MedalTallyRow(key: k, clubId: ids[k], name: names[k]!, gold: c[0], silver: c[1], bronze: c[2], rank: rank));
    }
    return MedalTally(rows: rows, categories: categories.length);
  }
}
