/// Seeds of a tournament's entries for Sportdata SET's draw ("số seed"), set by masters and written
/// into column 24 ("Seeding") of the athlete entry file ([SetEntryExport]).
library;

import 'models.dart';

/// Seeds offered on the site (the table allows up to 32); WKF draws seed at most 8 entries.
const int kMaxSeed = 16;

class EntrySeed {
  final String registrationId;
  final String tournamentId;

  /// The category the seed was given in: it no longer counts once the entry moves.
  final String category;
  final int seed;

  const EntrySeed({required this.registrationId, required this.tournamentId, required this.category, required this.seed});

  factory EntrySeed.fromJson(Map<String, dynamic> j) => EntrySeed(
        registrationId: j['registration_id'] as String,
        tournamentId: j['tournament_id'] as String,
        category: j['category'] as String,
        seed: (j['seed'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'registration_id': registrationId,
        'tournament_id': tournamentId,
        'category': category,
        'seed': seed,
      };
}

/// One entry of a category as SET draws it: a person, or a team with its members.
class SeedEntry {
  /// The registration id, or the team's [Registration.teamKey].
  final String key;
  final List<Registration> members;
  final bool team;

  const SeedEntry(this.key, this.members, {required this.team});

  String get clubId => members.first.clubId;
  int get teamNo => members.first.teamNo ?? 1;
}

/// The entries of [category] in [t], from [all] (other tournaments and officials are left out):
/// one per person, or one per team; in the order of [all].
List<SeedEntry> seedEntries(Tournament t, String category, Iterable<Registration> all) {
  final team = t.isTeam(category);
  final out = <SeedEntry>[];
  final teams = <String, List<Registration>>{};
  for (final r in all) {
    if (r.tournamentId != t.id || r.isCoach || r.category != category || r.id == null) continue;
    if (!team) {
      out.add(SeedEntry(r.id!, [r], team: false));
    } else if (teams[r.teamKey] case final list?) {
      list.add(r);
    } else {
      final list = teams[r.teamKey] = [r];
      out.add(SeedEntry(r.teamKey, list, team: true));
    }
  }
  return out;
}

/// Categories of [t] that have entries in [all], in the tournament's order.
List<String> seedableCategories(Tournament t, Iterable<Registration> all) {
  final entered = {for (final r in all) if (r.tournamentId == t.id && !r.isCoach) r.category};
  return [for (final c in t.inCategoryOrder(t.categories)) if (entered.contains(c)) c];
}
