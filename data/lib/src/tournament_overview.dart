import 'package:data/src/models.dart';

/// One category of a tournament in the overview: entries, teams and people by gender.
class CategoryCount {
  final String category;
  final bool team;

  /// Registrations (one per person; a team counts each member).
  final int entries;

  /// Teams formed, for team categories.
  final int teams;
  final int men;
  final int women;

  const CategoryCount({
    required this.category,
    required this.team,
    required this.entries,
    required this.teams,
    required this.men,
    required this.women,
  });
}

/// The numbers of one tournament that the thư ký giải keeps an eye on ("tổng quan về giải",
/// brief "điều chỉnh lần 5"), computed from its registrations.
class TournamentOverview {
  /// Units (club ids) with at least one registration, athlete or official.
  final Set<String> units;

  /// Different people competing (one person entered in several categories counts once).
  final int athletes;
  final int men;
  final int women;

  /// Athlete registrations, one per person and category.
  final int entries;
  final int teams;
  final int officials;

  /// Registrations sent after the deadline.
  final int late;

  /// Units that entered athletes but no official (trưởng đoàn, HLV, săn sóc viên) yet.
  final Set<String> unitsWithoutOfficials;

  /// Every category of the tournament, in its order, including those nobody entered.
  final List<CategoryCount> categories;

  const TournamentOverview({
    required this.units,
    required this.athletes,
    required this.men,
    required this.women,
    required this.entries,
    required this.teams,
    required this.officials,
    required this.late,
    required this.unitsWithoutOfficials,
    required this.categories,
  });

  factory TournamentOverview.compute(Tournament t, Iterable<Registration> all) {
    final regs = [for (final r in all) if (r.tournamentId == t.id) r];
    final athletes = [for (final r in regs) if (!r.isCoach) r];
    final people = <String, String>{for (final r in athletes) r.personKey: r.gender};
    bool isMan(String g) => g.trim().toLowerCase() == 'nam';
    final withAthletes = {for (final r in athletes) r.clubId};
    final withOfficials = {for (final r in regs) if (r.isCoach) r.clubId};
    String teamKey(Registration r) => '${r.clubId}|${r.category}|${r.teamNo ?? 1}';
    return TournamentOverview(
      units: {for (final r in regs) r.clubId},
      athletes: people.length,
      men: people.values.where(isMan).length,
      women: people.values.where((g) => !isMan(g)).length,
      // what each unit competes in: an individual entry is one, a team is one however many members it has
      entries: athletes.where((r) => !t.isTeam(r.category)).length +
          {for (final r in athletes) if (t.isTeam(r.category)) teamKey(r)}.length,
      teams: {for (final r in athletes) if (t.isTeam(r.category)) teamKey(r)}.length,
      officials: regs.length - athletes.length,
      late: regs.where((r) => r.isLate).length,
      unitsWithoutOfficials: withAthletes.difference(withOfficials),
      categories: [
        for (final c in t.categories)
          () {
            final inC = [for (final r in athletes) if (r.category == c) r];
            return CategoryCount(
              category: c,
              team: t.isTeam(c),
              entries: inC.length,
              teams: t.isTeam(c) ? {for (final r in inC) teamKey(r)}.length : 0,
              men: inC.where((r) => isMan(r.gender)).length,
              women: inC.where((r) => !isMan(r.gender)).length,
            );
          }(),
      ],
    );
  }
}
