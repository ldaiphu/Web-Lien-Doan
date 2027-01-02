/// Weigh-in on the site ("Cân ký") and the categories without enough athletes ("Gộp / hủy nội
/// dung"): the verdict the thư ký giải marks from the signed paper sheet, the class an athlete
/// moves to when off the weight, and the categories an athlete-short individual category can
/// merge into (same discipline and gender, every athlete fitting its age group).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'category_order.dart';
import 'models.dart';
import 'set_export.dart' show SetEntryExport;
import 'tournament_checks.dart' show categoryRule, categoryStrength, teamMinimum;

/// What the scale said, as the paper sheet records it.
enum WeighResult {
  ok('ok', 'Đạt'),
  over('over', 'Vượt cân'),
  under('under', 'Thiếu cân');

  final String value;
  final String label;

  const WeighResult(this.value, this.label);

  static WeighResult? parse(Object? v) => values.where((r) => r.value == v).firstOrNull;
}

/// The weigh-in verdict of one entry, valid while the entry stays in [category].
class WeighIn {
  final String registrationId;
  final String tournamentId;
  final String category;
  final WeighResult result;
  final DateTime? weighedAt;

  /// The actual weight typed in at the scales (null: only the verdict was marked).
  final double? weightKg;

  const WeighIn({
    required this.registrationId,
    required this.tournamentId,
    required this.category,
    required this.result,
    this.weighedAt,
    this.weightKg,
  });

  factory WeighIn.fromJson(Map<String, dynamic> j) => WeighIn(
        registrationId: j['registration_id'] as String,
        tournamentId: j['tournament_id'] as String,
        category: j['category'] as String,
        result: WeighResult.parse(j['result']) ?? WeighResult.ok,
        weighedAt: DateTime.tryParse('${j['weighed_at']}')?.toLocal(),
        weightKg: num.tryParse('${j['weight_kg'] ?? ''}')?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'registration_id': registrationId,
        'tournament_id': tournamentId,
        'category': category,
        'result': result.value,
        'weight_kg': weightKg,
      };
}

/// A weight as the sheets print it: "40", "40,3", "40,25".
String formatKg(double kg) {
  final s = kg.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

/// A weight typed at the scales ("40,3", "40.3", "40.3 kg"), or null when it is not one (10–250 kg).
double? parseKg(String text) {
  final t = text.trim().toLowerCase().replaceAll('kg', '').trim().replaceAll(',', '.');
  if (t.isEmpty || !RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(t)) return null;
  final v = double.parse(t);
  return v >= 10 && v <= 250 ? v : null;
}

/// The verdict [kg] gives in [category] of [t]: heavier than the limit plus the tolerance is over;
/// light enough for the next lighter class of the family (at or under its limit, less the
/// tolerance) is under; otherwise ok. An "above" class ("trên 45 kg") is under at or below its
/// bound, less the tolerance. The tolerance is the one for [gender] (the athlete's), else for the
/// category's ([Tournament.weighToleranceFor]).
WeighResult verdictFromWeight(Tournament t, String category, double kg, {String? gender}) {
  final (limit, above) = categoryWeight(category);
  if (limit == null) return WeighResult.ok;
  final sex = gender ?? {'m': 'Nam', 'f': 'Nữ'}[SetEntryExport.categorySex(t, category)];
  final tolerance = t.weighToleranceFor(sex);
  if (above) return kg <= limit - tolerance + 1e-9 ? WeighResult.under : WeighResult.ok;
  if (kg > limit + tolerance + 1e-9) return WeighResult.over;
  final lighter = weighInTarget(t, category, WeighResult.under);
  final lighterLimit = lighter == null ? null : categoryWeight(lighter).$1;
  if (lighterLimit != null && kg <= lighterLimit - tolerance + 1e-9) return WeighResult.under;
  return WeighResult.ok;
}

/// A unit's confirmation of its weigh-in: its trưởng đoàn signed on the screen at the scales.
class WeighInConfirmation {
  final String tournamentId;
  final String clubId;
  final String signerName;

  /// The signature as a PNG (transparent around the strokes).
  final Uint8List signature;
  final DateTime? confirmedAt;

  /// The signer's position in the unit, when their card was scanned at the scales; null: name typed.
  final String? signerRole;

  const WeighInConfirmation({
    required this.tournamentId,
    required this.clubId,
    required this.signerName,
    required this.signature,
    this.confirmedAt,
    this.signerRole,
  });

  factory WeighInConfirmation.fromJson(Map<String, dynamic> j) => WeighInConfirmation(
        tournamentId: j['tournament_id'] as String,
        clubId: j['club_id'] as String,
        signerName: '${j['signer_name'] ?? ''}',
        signature: base64Decode('${j['signature_png'] ?? ''}'),
        confirmedAt: DateTime.tryParse('${j['confirmed_at']}')?.toLocal(),
        signerRole: j['signer_role'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'tournament_id': tournamentId,
        'club_id': clubId,
        'signer_name': signerName.trim(),
        'signature_png': base64Encode(signature),
      };
}

CategorySortKey _key(Tournament t, String c) =>
    CategorySortKey.of(c, age: t.categoryAges[c], kind: t.kindOf(c), gender: t.categoryGenders[c]);

/// Whether [c] is an individual Kumite category with a weight in its name.
bool isWeightCategory(Tournament t, String c) =>
    !t.isTeam(c) && CategoryDiscipline.of(c) == CategoryDiscipline.kumite && categoryWeight(c).$1 != null;

/// The weight classes of [c]'s family (individual Kumite, same age group and gender), lightest first.
List<String> weightFamily(Tournament t, String c) {
  if (!isWeightCategory(t, c)) return const [];
  final k = _key(t, c);
  final family = [
    for (final x in t.categories)
      if (isWeightCategory(t, x))
        if (_key(t, x) case final o when o.ageFrom == k.ageFrom && o.ageTo == k.ageTo && o.gender == k.gender) x,
  ]..sort((a, b) => _key(t, a).compareTo(_key(t, b)));
  return family;
}

/// The class an entry moves to after the weigh-in: the next heavier one when [result] is over,
/// the next lighter one when under; null when there is none (or the result is ok).
String? weighInTarget(Tournament t, String category, WeighResult result) {
  if (result == WeighResult.ok) return null;
  final family = weightFamily(t, category);
  final i = family.indexOf(category);
  if (i < 0) return null;
  final j = result == WeighResult.over ? i + 1 : i - 1;
  return j >= 0 && j < family.length ? family[j] : null;
}

/// A category with too few athletes ("Gộp / hủy nội dung"): a
/// category short of the organisers' rule (athletes, or teams, from different units), or one team
/// short of members.
class ThinCategory {
  final String category;
  final bool team;

  /// The entries concerned: the athlete, or every member of the team(s) to cancel.
  final List<Registration> entries;

  /// For a team short of members, its number; null for a whole category.
  final int? teamNo;
  final String reason;

  const ThinCategory({required this.category, required this.team, required this.entries, this.teamNo, required this.reason});
}

/// The categories of [t] with too few athletes, in the tournament's order.
List<ThinCategory> thinCategories(Tournament t, Iterable<Registration> all) {
  final athletes = [for (final r in all) if (r.tournamentId == t.id && !r.isCoach) r];
  final out = <ThinCategory>[];
  for (final c in t.inCategoryOrder(t.categories)) {
    final inCat = athletes.where((r) => r.category == c).toList();
    if (inCat.isEmpty) continue;
    if (!t.isTeam(c)) {
      final s = categoryStrength(t, c, inCat);
      if (!s.enough) {
        out.add(ThinCategory(
          category: c,
          team: false,
          entries: inCat,
          reason: 'Có ${s.count} VĐV từ ${s.units} đơn vị, cần ${categoryRule(t)}',
        ));
      }
      continue;
    }
    final teams = <String, List<Registration>>{};
    for (final r in inCat) {
      (teams[r.teamKey] ??= []).add(r);
    }
    final s = categoryStrength(t, c, inCat);
    if (!s.enough) {
      out.add(ThinCategory(
        category: c,
        team: true,
        entries: inCat,
        reason: 'Có ${s.count} đội từ ${s.units} đơn vị, cần ${categoryRule(t, team: true)}',
      ));
      continue;
    }
    final need = teamMinimum(c, t.kindOf(c));
    for (final members in teams.values) {
      if (members.length < need) {
        out.add(ThinCategory(
          category: c,
          team: true,
          entries: members,
          teamNo: members.first.teamNo ?? 1,
          reason: 'Đội ${members.first.teamNo ?? 1} chỉ có ${members.length}/$need người',
        ));
      }
    }
  }
  return out;
}

/// A category an athlete-short individual category may merge into.
class MergeOption {
  final String category;

  /// Same age group as the category merged (else an age group next to it).
  final bool sameAge;

  /// Entries that cannot move there: another gender, outside its age group (one group up allowed,
  /// as when registering), or already entered there.
  final List<Registration> unfit;

  const MergeOption(this.category, {required this.sameAge, required this.unfit});

  bool get allowed => unfit.isEmpty;
}

/// Where the entries of individual category [category] can go: individual categories of the same
/// discipline and gender, the same age group first (nearest weight first), then the others by
/// age; each with the entries that would not fit there.
List<MergeOption> mergeOptions(Tournament t, String category, Iterable<Registration> all) {
  if (t.isTeam(category)) return const [];
  final k = _key(t, category);
  final moving = [for (final r in all) if (r.tournamentId == t.id && !r.isCoach && r.category == category) r];
  final options = <(MergeOption, num)>[];
  for (final c in t.categories) {
    if (c == category || t.isTeam(c)) continue;
    final o = _key(t, c);
    if (o.discipline != k.discipline || o.gender != k.gender) continue;
    final same = o.ageFrom == k.ageFrom && o.ageTo == k.ageTo;
    final unfit = [
      for (final r in moving)
        if (!t.fitsGender(c, r.gender.trim().isEmpty ? null : r.gender) ||
            !t.fitsAge(c, r.birthYear) ||
            all.any((x) => x.tournamentId == t.id && x.category == c && x.personKey == r.personKey))
          r,
    ];
    final weightGap = (k.weight != null && o.weight != null) ? (o.weight! - k.weight!).abs() + (o.weight! < k.weight! ? 0.5 : 0) + (o.aboveWeight ? 0.25 : 0) : 1000;
    final rank = same ? weightGap : 10000 + (o.ageFrom - k.ageFrom).abs() * 100 + weightGap;
    options.add((MergeOption(c, sameAge: same, unfit: unfit), rank));
  }
  options.sort((a, b) {
    final allowed = (a.$1.allowed ? 0 : 1).compareTo(b.$1.allowed ? 0 : 1);
    return allowed != 0 ? allowed : a.$2.compareTo(b.$2);
  });
  return [for (final (o, _) in options) o];
}
