/// Competition fees of a tournament: each athlete pays the first-individual fee for their
/// first individual category and the second-individual fee for every further one; a team
/// pays one team fee (team of 4 or of 7). An athlete entered after the deadline also pays the
/// late fee once. Officials (trưởng đoàn, HLV, săn sóc viên) pay nothing.
library;

import 'package:data/src/export.dart' show groupThousands;
import 'package:data/src/models.dart';

/// What one registration row costs.
class FeeLine {
  final Registration registration;

  /// VND; 0 for further members of a team (the team fee sits on its first member).
  final int amount;

  /// "Cá nhân thứ 1", "Cá nhân thứ 2", "Đồng đội tối đa 4 người" …
  final String label;

  const FeeLine(this.registration, this.amount, this.label);
}

/// Totals of one club (the fee summary export and the accountant's checklist).
class ClubFees {
  final String clubId;
  int athletes = 0;
  int officials = 0;
  int individualFirst = 0;
  int individualFurther = 0;
  int teams4 = 0;
  int teams7 = 0;

  /// Athletes entered after the deadline and the late fees they add.
  int lateAthletes = 0;
  int lateTotal = 0;
  int total = 0;

  ClubFees(this.clubId);

  int get teams => teams4 + teams7;
}

class TournamentFees {
  final Tournament tournament;

  /// Athlete registrations in list order (person by person) with their fee.
  final List<FeeLine> lines;
  final Map<String, ClubFees> byClub;

  const TournamentFees._(this.tournament, this.lines, this.byClub);

  int get total => byClub.values.fold(0, (s, c) => s + c.total);

  ClubFees of(String clubId) => byClub[clubId] ?? ClubFees(clubId);

  /// Fee of one registration (0 when unknown).
  int amountOf(Registration r) {
    for (final l in lines) {
      if (identical(l.registration, r) || (r.id != null && l.registration.id == r.id)) return l.amount;
    }
    return 0;
  }

  static TournamentFees compute(Tournament t, Iterable<Registration> registrations) {
    final regs = [for (final r in registrations) if (r.tournamentId == t.id) r]..sort(_byTime);
    final clubs = <String, ClubFees>{};
    ClubFees club(String id) => clubs.putIfAbsent(id, () => ClubFees(id));

    // Officials only count as people.
    final officials = <String>{};
    for (final r in regs.where((r) => r.isCoach)) {
      if (officials.add(r.personKey)) club(r.clubId).officials++;
    }

    final lines = <FeeLine>[];
    final athletes = <String>{};
    final individualCount = <String, int>{};
    final teamsSeen = <String>{};
    final latePeople = <String>{};
    for (final r in regs.where((r) => !r.isCoach)) {
      final c = club(r.clubId);
      if (athletes.add(r.personKey)) c.athletes++;
      // The late fee is paid once per athlete, on their first late entry.
      final firstLate = r.isLate && latePeople.add(r.personKey);
      final late = firstLate ? (t.feeLate ?? 0) : 0;
      if (firstLate) {
        c.lateAthletes++;
        c.lateTotal += late;
        c.total += late;
      }
      String withLate(String label) => late > 0 ? '$label + đăng ký muộn' : label;
      final kind = t.kindOf(r.category);
      if (kind.isTeam) {
        final first = teamsSeen.add(r.teamKey);
        final fee = first ? (t.teamFee(r.category) ?? 0) : 0;
        if (first) {
          kind == CategoryKind.team4 ? c.teams4++ : c.teams7++;
          c.total += fee;
        }
        lines.add(FeeLine(r, fee + late, withLate(first ? kind.label : '${kind.label} (cùng đội)')));
      } else {
        final n = individualCount.update(r.personKey, (v) => v + 1, ifAbsent: () => 1);
        final fee = (n == 1 ? t.feeIndividual1 : (t.feeIndividual2 ?? t.feeIndividual1)) ?? 0;
        n == 1 ? c.individualFirst++ : c.individualFurther++;
        c.total += fee;
        lines.add(FeeLine(r, fee + late, withLate(n == 1 ? 'Cá nhân thứ 1' : 'Cá nhân thứ $n')));
      }
    }
    return TournamentFees._(t, lines, clubs);
  }

  static int _byTime(Registration a, Registration b) {
    final c = (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
    return c != 0 ? c : a.category.compareTo(b.category);
  }
}

/// "1.250.000 đ" (Vietnamese thousands separator).
String formatVnd(int? amount) => amount == null ? '—' : '${groupThousands(amount)} đ';
