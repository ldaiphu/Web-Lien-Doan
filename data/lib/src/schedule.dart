/// "Lịch thi đấu" (2026-12-25): the categories of a tournament on its mats, with the time each is
/// expected to start. The user chose a schedule by category, not by bout: no draw is needed, the
/// bouts are estimated from the entries (single elimination, WKF repechage by default), and the
/// thư ký giải moves categories between mats and up or down by hand. Times follow from the order on
/// each mat, the entries as they are now and the minutes per bout, so a late entry moves them.
library;

import 'dart:math' as math;

import 'category_order.dart';
import 'models.dart';
import 'tournament_overview.dart';

/// How a tournament's day runs, kept per tournament.
class ScheduleSettings {
  /// Mats (tatami) in use, 1–12.
  final int mats;

  /// When the first category starts on every mat, "HH:MM".
  final String start;

  /// The lunch break, "HH:MM" each, or null for none. No category starts in it, and one that would
  /// run into it starts after it.
  final String? breakFrom;
  final String? breakTo;

  /// When the last category of a day must end, "HH:MM", or null for no limit. On a tournament of
  /// several days a category that would end later starts on the next morning.
  final String? dayEnd;

  /// Medal ceremonies in the middle of the morning and of the afternoon, "HH:MM" each or null, for
  /// [awardMinutes] each; every mat stops, like the lunch break.
  final String? awardMorning;
  final String? awardAfternoon;
  final double awardMinutes;

  /// The medal ceremony after the day's last category, in minutes (0 for none).
  final double awardEndMinutes;

  /// Minutes per kata bout (AKA and AO each perform, then the flags or the scores).
  final double kataMinutes;

  /// Minutes of fighting per kumite bout, by age (WKF: under 14 1.5 min, cadets and juniors 2 min,
  /// seniors 3 min); the clock stops at each "Yame", so [changeMinutes] covers the rest.
  final double kumiteUnder14;
  final double kumiteUnder18;
  final double kumiteSenior;

  /// Minutes between two bouts: calling, bowing, the decision.
  final double changeMinutes;

  /// Minutes between two categories on one mat: lining up, the next judges.
  final double categoryGapMinutes;

  /// WKF repechage (two bronzes after repechage bouts) rather than two shared bronzes.
  final bool repechage;

  const ScheduleSettings({
    this.mats = 2,
    this.start = '08:00',
    this.breakFrom = '11:30',
    this.breakTo = '13:30',
    this.dayEnd = '17:00',
    this.awardMorning = '10:00',
    this.awardAfternoon = '15:30',
    this.awardMinutes = 15,
    this.awardEndMinutes = 20,
    this.kataMinutes = 3,
    this.kumiteUnder14 = 1.5,
    this.kumiteUnder18 = 2,
    this.kumiteSenior = 3,
    this.changeMinutes = 1.5,
    this.categoryGapMinutes = 5,
    this.repechage = true,
  });

  factory ScheduleSettings.fromJson(Map<String, dynamic> j) {
    const d = ScheduleSettings();
    double n(String k, double fallback) => (j[k] as num?)?.toDouble() ?? fallback;
    String? time(String k, String? fallback) => j.containsKey(k) ? scheduleTime(j[k] as String?) : fallback;
    return ScheduleSettings(
      mats: ((j['mats'] as num?)?.toInt() ?? d.mats).clamp(1, kMaxMats),
      start: scheduleTime(j['start'] as String?) ?? d.start,
      breakFrom: time('break_from', d.breakFrom),
      breakTo: time('break_to', d.breakTo),
      dayEnd: time('day_end', d.dayEnd),
      awardMorning: time('award_morning', d.awardMorning),
      awardAfternoon: time('award_afternoon', d.awardAfternoon),
      awardMinutes: n('award', d.awardMinutes),
      awardEndMinutes: n('award_end', d.awardEndMinutes),
      kataMinutes: n('kata', d.kataMinutes),
      kumiteUnder14: n('kumite_u14', d.kumiteUnder14),
      kumiteUnder18: n('kumite_u18', d.kumiteUnder18),
      kumiteSenior: n('kumite_senior', d.kumiteSenior),
      changeMinutes: n('change', d.changeMinutes),
      categoryGapMinutes: n('gap', d.categoryGapMinutes),
      repechage: j['repechage'] as bool? ?? d.repechage,
    );
  }

  Map<String, dynamic> toJson() => {
        'mats': mats,
        'start': start,
        'break_from': breakFrom,
        'break_to': breakTo,
        'day_end': dayEnd,
        'award_morning': awardMorning,
        'award_afternoon': awardAfternoon,
        'award': awardMinutes,
        'award_end': awardEndMinutes,
        'kata': kataMinutes,
        'kumite_u14': kumiteUnder14,
        'kumite_u18': kumiteUnder18,
        'kumite_senior': kumiteSenior,
        'change': changeMinutes,
        'gap': categoryGapMinutes,
        'repechage': repechage,
      };

  ScheduleSettings copyWith({
    int? mats,
    String? start,
    String? breakFrom,
    String? breakTo,
    bool clearBreak = false,
    double? awardMinutes,
    double? awardEndMinutes,
    double? kataMinutes,
    double? kumiteUnder14,
    double? kumiteUnder18,
    double? kumiteSenior,
    double? changeMinutes,
    double? categoryGapMinutes,
    bool? repechage,
  }) =>
      ScheduleSettings(
        mats: (mats ?? this.mats).clamp(1, kMaxMats),
        start: start ?? this.start,
        breakFrom: clearBreak ? null : (breakFrom ?? this.breakFrom),
        breakTo: clearBreak ? null : (breakTo ?? this.breakTo),
        dayEnd: dayEnd,
        awardMorning: awardMorning,
        awardAfternoon: awardAfternoon,
        awardMinutes: awardMinutes ?? this.awardMinutes,
        awardEndMinutes: awardEndMinutes ?? this.awardEndMinutes,
        kataMinutes: kataMinutes ?? this.kataMinutes,
        kumiteUnder14: kumiteUnder14 ?? this.kumiteUnder14,
        kumiteUnder18: kumiteUnder18 ?? this.kumiteUnder18,
        kumiteSenior: kumiteSenior ?? this.kumiteSenior,
        changeMinutes: changeMinutes ?? this.changeMinutes,
        categoryGapMinutes: categoryGapMinutes ?? this.categoryGapMinutes,
        repechage: repechage ?? this.repechage,
      );
}

/// Mats a schedule may use.
const kMaxMats = 12;

/// "HH:MM" (24 hours) from "7:30", "07:30" or "7h30", else null.
String? scheduleTime(String? text) {
  final m = RegExp(r'^\s*(\d{1,2})\s*[:hg]\s*(\d{2})?\s*$').firstMatch(text ?? '');
  if (m == null) return null;
  final h = int.parse(m[1]!), min = int.parse(m[2] ?? '0');
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

int _minutesOf(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Times in a schedule count minutes from midnight of the tournament's first day: day 2 starts at 1440.
const kMinutesPerDay = 1440;

/// "HH:MM" of a schedule time, whatever its day.
String clockOf(int minutes) {
  final m = minutes % kMinutesPerDay;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// The tournament day (1 first) of a schedule time.
int scheduleDay(int minutes) => minutes ~/ kMinutesPerDay + 1;

/// "08:00–08:45", with "Ngày 2 · " in front on a tournament of several days.
String scheduleSpan(int start, int end, {required bool days}) =>
    '${days ? 'Ngày ${scheduleDay(start)} · ' : ''}${clockOf(start)}–${clockOf(end)}';

/// One category on a mat; its place there is [order] (0 first). Saving also keeps the figures and times
/// of that moment ([entries] … [end]): visitors cannot read the entries, so they see those.
class ScheduleSlot {
  final String category;
  final int mat;
  final int order;
  final int? entries;
  final int? bouts;
  final int? start;
  final int? end;

  const ScheduleSlot({required this.category, required this.mat, required this.order, this.entries, this.bouts, this.start, this.end});

  factory ScheduleSlot.fromJson(Map<String, dynamic> j) => ScheduleSlot(
        category: j['category'] as String,
        mat: (j['mat'] as num).toInt(),
        order: (j['order'] as num).toInt(),
        entries: (j['entries'] as num?)?.toInt(),
        bouts: (j['bouts'] as num?)?.toInt(),
        start: (j['start'] as num?)?.toInt(),
        end: (j['end'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'category': category,
        'mat': mat,
        'order': order,
        if (entries != null) 'entries': entries,
        if (bouts != null) 'bouts': bouts,
        if (start != null) 'start': start,
        if (end != null) 'end': end,
      };
}

/// A tournament's schedule as kept: the settings, where each category is, and whether visitors and
/// clubs see it.
class TournamentSchedule {
  final String tournamentId;
  final ScheduleSettings settings;
  final List<ScheduleSlot> slots;
  final DateTime? publishedAt;

  const TournamentSchedule({required this.tournamentId, this.settings = const ScheduleSettings(), this.slots = const [], this.publishedAt});

  bool get published => publishedAt != null;

  factory TournamentSchedule.fromJson(Map<String, dynamic> j) => TournamentSchedule(
        tournamentId: j['tournament_id'] as String,
        settings: ScheduleSettings.fromJson((j['settings'] as Map?)?.cast<String, dynamic>() ?? const {}),
        slots: [for (final s in (j['slots'] as List? ?? const [])) ScheduleSlot.fromJson((s as Map).cast<String, dynamic>())],
        publishedAt: DateTime.tryParse('${j['published_at']}')?.toLocal(),
      );

  TournamentSchedule copyWith({ScheduleSettings? settings, List<ScheduleSlot>? slots, DateTime? publishedAt, bool clearPublished = false}) =>
      TournamentSchedule(
        tournamentId: tournamentId,
        settings: settings ?? this.settings,
        slots: slots ?? this.slots,
        publishedAt: clearPublished ? null : (publishedAt ?? this.publishedAt),
      );

  /// This schedule with each slot carrying the figures and times of [timeline] (what is saved).
  TournamentSchedule withSnapshot(List<List<ScheduledCategory>> timeline) {
    final at = {for (final mat in timeline) for (final c in mat) c.category: c};
    return copyWith(slots: [
      for (final x in slots)
        if (at[x.category] case final c?)
          ScheduleSlot(category: x.category, mat: x.mat, order: x.order, entries: c.entries, bouts: c.bouts, start: c.start, end: c.end)
        else
          ScheduleSlot(category: x.category, mat: x.mat, order: x.order),
    ]);
  }

  /// The schedule as it was saved, mat by mat: for those who cannot read the entries.
  List<List<ScheduledCategory>> get savedTimeline => [
        for (var m = 1; m <= settings.mats; m++)
          [
            for (final x in [for (final x in slots) if (x.mat == m && x.start != null) x]..sort((a, b) => a.order.compareTo(b.order)))
              ScheduledCategory(category: x.category, mat: m, entries: x.entries ?? 0, bouts: x.bouts ?? 0, start: x.start!, end: x.end ?? x.start!),
          ],
      ];
}

/// One category as it is expected to run.
class ScheduledCategory {
  final String category;
  final int mat;

  /// Athletes entered (teams, for a team category).
  final int entries;
  final int bouts;

  /// Minutes from midnight of the first day ([clockOf], [scheduleDay]).
  final int start;
  final int end;

  const ScheduledCategory({
    required this.category,
    required this.mat,
    required this.entries,
    required this.bouts,
    required this.start,
    required this.end,
  });

  /// Fewer than two entries: nothing to hold.
  bool get empty => bouts == 0;
}

/// Bouts of a category with [entries] athletes (or teams): single elimination is entries − 1, and WKF
/// repechage adds on each side the bouts among those the finalist beat, then the bronze bout.
int scheduleBouts(int entries, {bool repechage = true}) {
  if (entries < 2) return 0;
  var bouts = entries - 1;
  if (repechage && entries >= 4) {
    final rounds = (math.log(entries) / math.ln2).ceil();
    bouts += 2 * (rounds - 1);
  }
  return bouts;
}

/// Minutes one bout of [category] takes, change included. A team kumite match is 5 bouts for men and
/// 3 for women (WKF); a team kata is performed like an individual one.
double boutMinutes(Tournament t, String category, ScheduleSettings s) {
  final discipline = CategoryDiscipline.of(category);
  if (discipline != CategoryDiscipline.kumite) return s.kataMinutes + s.changeMinutes;
  final maxAge = t.categoryAges[category]?.maxAge;
  final fight = maxAge != null && maxAge <= 13
      ? s.kumiteUnder14
      : (maxAge != null && maxAge <= 17 ? s.kumiteUnder18 : s.kumiteSenior);
  if (!t.isTeam(category)) return fight + s.changeMinutes;
  final key = CategorySortKey.of(category, kind: t.kindOf(category), gender: t.categoryGenders[category]);
  final fighters = key.gender == 1 ? 3 : 5;
  return fighters * (fight + s.changeMinutes);
}

/// Entries per category as they stand (a team counts once).
Map<String, int> scheduleEntries(Tournament t, Iterable<Registration> registrations) => {
      for (final c in TournamentOverview.compute(t, registrations).categories) c.category: c.team ? c.teams : c.entries,
    };

int _duration(Tournament t, String category, int entries, ScheduleSettings s) =>
    (scheduleBouts(entries, repechage: s.repechage) * boutMinutes(t, category, s)).ceil();

/// The age group a category is held for, as a key ('' for none).
String scheduleAgeKey(Tournament t, String category) {
  final a = t.categoryAges[category];
  return a == null ? '' : '${a.minAge ?? ''}-${a.maxAge ?? ''}';
}

/// For each category, the categories that share at least one athlete with it in [registrations]
/// (an individual category and the team one of the same age, say): they may not run at the same time.
Map<String, Set<String>> scheduleClashes(Tournament t, List<Registration> registrations) {
  final byPerson = <String, Set<String>>{};
  for (final r in registrations) {
    if (r.tournamentId == t.id && t.categories.contains(r.category)) byPerson.putIfAbsent(r.personKey, () => {}).add(r.category);
  }
  final clashes = <String, Set<String>>{};
  for (final cats in byPerson.values) {
    if (cats.length < 2) continue;
    for (final c in cats) {
      clashes.putIfAbsent(c, () => {}).addAll(cats.where((x) => x != c));
    }
  }
  return clashes;
}

/// The order "Tự xếp lịch" works through: kata, then kumite, then anything else; within each the age
/// groups one after the other, the youngest first (no age group last); within an age group the
/// individual categories, then the team ones; then the tournament's order. Each (discipline, age
/// group) is a block.
List<List<String>> _scheduleBlocks(Tournament t, List<String> held) {
  int ageRank(String c) {
    final a = t.categoryAges[c];
    return a == null ? 1 << 20 : (a.minAge ?? 0) * 200 + (a.maxAge ?? 199);
  }

  final index = {for (final (i, c) in t.categories.indexed) c: i};
  final sorted = [...held]..sort((x, y) {
      var r = CategoryDiscipline.of(x).index.compareTo(CategoryDiscipline.of(y).index);
      if (r == 0) r = ageRank(x).compareTo(ageRank(y));
      if (r == 0) r = (t.isTeam(x) ? 1 : 0).compareTo(t.isTeam(y) ? 1 : 0);
      return r == 0 ? index[x]!.compareTo(index[y]!) : r;
    });
  final blocks = <List<String>>[];
  String? key;
  for (final c in sorted) {
    final k = '${CategoryDiscipline.of(c).index}|${scheduleAgeKey(t, c)}';
    if (k != key) blocks.add([]);
    key = k;
    blocks.last.add(c);
  }
  return blocks;
}

/// The earliest start at or after [from] for a category of [length] minutes: the day's start, the
/// pauses and the day's end as [_startAt] has them, and away from [busy], the times of categories that
/// share athletes with it, with a category gap between for the athletes to change mats.
int _freeStart(int from, int length, ScheduleSettings s, int days, Iterable<(int, int)> busy) {
  final rest = s.categoryGapMinutes.ceil();
  var start = _startAt(from, length, s, days);
  if (length <= 0) return start;
  for (var guard = 0; guard < 200; guard++) {
    final hit = busy.where((x) => start < x.$2 + rest && start + length + rest > x.$1).firstOrNull;
    if (hit == null) break;
    start = _startAt(hit.$2 + rest, length, s, days);
  }
  return start;
}

/// "Tự xếp lịch". All mats work through the order of [_scheduleBlocks] together, so an age group is
/// done before the next starts and every mat sees every age group in turn. The mat that is free first
/// (the lowest number on a tie) takes, from the current block or the next (never one before a block
/// it has already taken from), the category that can start soonest: one that shares athletes with a category running elsewhere
/// waits ([clashes]), one that would run into the lunch break or a medal ceremony starts after it.
/// On a tie the current block, then the order. Categories without enough entries are left out.
List<ScheduleSlot> autoSchedule(Tournament t, Map<String, int> entries, ScheduleSettings s,
    {Map<String, Set<String>> clashes = const {}}) {
  final held = [for (final c in t.categories) if (scheduleBouts(entries[c] ?? 0, repechage: s.repechage) > 0) c];
  final blocks = _scheduleBlocks(t, held);
  final busy = List<int>.filled(s.mats, _minutesOf(s.start));
  final count = List<int>.filled(s.mats, 0);
  final placed = <String, (int, int)>{};
  final slots = <ScheduleSlot>[];
  // the latest block each mat has taken from: a mat never goes back to an earlier age group
  final level = List<int>.filled(s.mats, 0);
  var b = 0;
  while (b < blocks.length) {
    if (blocks[b].isEmpty) {
      b++;
      continue;
    }
    // the current block and the next, never one before where the mat stands; past both only when
    // they hold nothing more for it
    List<int> openFor(int m) {
      final from = math.max(b, level[m]);
      final open = [for (var k = from; k <= b + 1 && k < blocks.length; k++) if (blocks[k].isNotEmpty) k];
      return open.isNotEmpty ? open : [for (var k = from; k < blocks.length; k++) if (blocks[k].isNotEmpty) k].take(1).toList();
    }

    // the mat free first that still has something ahead of it; if none has, the one free first goes back
    final byFree = [for (var k = 0; k < s.mats; k++) k]..sort((x, y) => busy[x] != busy[y] ? busy[x].compareTo(busy[y]) : x.compareTo(y));
    var m = byFree.first;
    var open = <int>[];
    for (final k in byFree) {
      open = openFor(k);
      if (open.isNotEmpty) {
        m = k;
        break;
      }
    }
    if (open.isEmpty) {
      level[m] = b;
      open = openFor(m);
    }
    (int, int, int)? best;
    (int, String, int)? pick;
    // the last mat still on the current block stays on it while it has categories, so none is left
    // over for the end of the day
    final lastOnBlock = level[m] <= b && [for (var k = 0; k < s.mats; k++) if (k != m && level[k] <= b) k].isEmpty;
    for (final bi in open) {
      if (bi > b && lastOnBlock && open.contains(b)) continue;
      for (final (i, c) in blocks[bi].indexed) {
        final length = _duration(t, c, entries[c]!, s);
        final start = _freeStart(busy[m], length, s, t.days, [for (final x in clashes[c] ?? const <String>{}) ?placed[x]]);
        final score = (start, bi - b, i);
        if (best == null || score.$1 < best.$1 || (score.$1 == best.$1 && (score.$2 < best.$2 || (score.$2 == best.$2 && score.$3 < best.$3)))) {
          best = score;
          pick = (bi, c, start);
        }
      }
    }
    final (bi, c, start) = pick!;
    blocks[bi].remove(c);
    level[m] = bi;
    final length = _duration(t, c, entries[c]!, s);
    slots.add(ScheduleSlot(category: c, mat: m + 1, order: count[m]++));
    placed[c] = (start, start + length);
    busy[m] = start + length + s.categoryGapMinutes.ceil();
  }
  return slots;
}

/// Pairs of categories that share athletes and overlap in [timeline] (after a category was moved by
/// hand, or entries changed).
List<(ScheduledCategory, ScheduledCategory)> scheduleClashing(List<List<ScheduledCategory>> timeline, Map<String, Set<String>> clashes) {
  final all = [for (final mat in timeline) for (final c in mat) if (!c.empty) c];
  return [
    for (final (i, a) in all.indexed)
      for (final b in all.skip(i + 1))
        if ((clashes[a.category]?.contains(b.category) ?? false) && a.start < b.end && b.start < a.end) (a, b),
  ];
}

/// The pauses of every day, (from, to) in minutes after midnight: the lunch break and the medal
/// ceremonies in the middle of the morning and of the afternoon.
List<(int, int)> _pauses(ScheduleSettings s) => [
      if (s.breakFrom != null && s.breakTo != null && _minutesOf(s.breakTo!) > _minutesOf(s.breakFrom!))
        (_minutesOf(s.breakFrom!), _minutesOf(s.breakTo!)),
      for (final at in [s.awardMorning, s.awardAfternoon])
        if (at != null && s.awardMinutes > 0) (_minutesOf(at), _minutesOf(at) + s.awardMinutes.ceil()),
    ];

/// When a category of [length] minutes that could start at [clock] does start: not before the day's
/// start; after a pause it would start in or run into; on the next morning if it would end after
/// [ScheduleSettings.dayEnd] and the tournament has a day left ([days]). A category longer than a
/// whole day still starts at the day's start.
int _startAt(int clock, int length, ScheduleSettings s, int days) {
  if (length <= 0) return clock;
  final dayStart = _minutesOf(s.start);
  final dayEnd = s.dayEnd == null ? null : _minutesOf(s.dayEnd!);
  final pauses = _pauses(s);
  for (var guard = 0; guard < 50; guard++) {
    final day = clock ~/ kMinutesPerDay, at = clock % kMinutesPerDay;
    if (at < dayStart) {
      clock = day * kMinutesPerDay + dayStart;
      continue;
    }
    final pause = pauses.where((x) => at < x.$2 && at + length > x.$1).firstOrNull;
    if (pause != null) {
      clock = day * kMinutesPerDay + pause.$2;
      continue;
    }
    if (dayEnd != null && at + length > dayEnd && day + 1 < days && at > dayStart) {
      clock = (day + 1) * kMinutesPerDay + dayStart;
      continue;
    }
    break;
  }
  return clock;
}

/// A medal ceremony of the schedule; every mat stops for it.
class ScheduleAward {
  /// 'morning', 'afternoon' or 'end' (after the day's last category).
  final String kind;
  final int start;
  final int end;

  const ScheduleAward(this.kind, this.start, this.end);

  int get day => scheduleDay(start);

  String get label => switch (kind) {
        'morning' => 'Trao huy chương giữa buổi sáng',
        'afternoon' => 'Trao huy chương giữa buổi chiều',
        _ => 'Trao huy chương cuối ngày',
      };
}

/// The medal ceremonies of each day that holds categories: in the middle of the morning and of the
/// afternoon when a category of that day ended before them and the day goes on after them, and after
/// the day's last category.
List<ScheduleAward> scheduleAwards(List<List<ScheduledCategory>> timeline, ScheduleSettings s) {
  final held = [for (final mat in timeline) for (final c in mat) if (!c.empty) c];
  final days = {for (final c in held) scheduleDay(c.start)}.toList()..sort();
  final awards = <ScheduleAward>[];
  for (final day in days) {
    final base = (day - 1) * kMinutesPerDay;
    final ofDay = [for (final c in held) if (scheduleDay(c.start) == day) c];
    for (final (kind, at) in [('morning', s.awardMorning), ('afternoon', s.awardAfternoon)]) {
      if (at == null || s.awardMinutes <= 0) continue;
      final from = base + _minutesOf(at);
      // only while the day goes on after it: otherwise the ceremony at the end covers those medals
      if (ofDay.any((c) => c.end <= from) && ofDay.any((c) => c.end > from)) awards.add(ScheduleAward(kind, from, from + s.awardMinutes.ceil()));
    }
    if (s.awardEndMinutes > 0) {
      final last = ofDay.map((c) => c.end).reduce(math.max);
      awards.add(ScheduleAward('end', last, last + s.awardEndMinutes.ceil()));
    }
  }
  return awards;
}

/// Categories that end after [ScheduleSettings.dayEnd] (on the last day, or longer than a day).
List<ScheduledCategory> scheduleOverruns(List<List<ScheduledCategory>> timeline, ScheduleSettings s) {
  if (s.dayEnd == null) return const [];
  final end = _minutesOf(s.dayEnd!);
  return [
    for (final mat in timeline)
      for (final c in mat)
        if (!c.empty && (c.end - (scheduleDay(c.start) - 1) * kMinutesPerDay) > end) c,
  ];
}

/// The schedule as it runs now, mat by mat (index 0 is mat 1): each category's start and end from the
/// order on its mat, the pauses, the day's end and the current entries. The mats run together: the one
/// free first starts its next category, which waits for any category sharing its athletes
/// ([clashes]), as "Tự xếp lịch" placed it. Slots for a category the tournament no longer has, or on a
/// mat beyond [ScheduleSettings.mats], are left out.
List<List<ScheduledCategory>> scheduleTimeline(Tournament t, Map<String, int> entries, TournamentSchedule schedule,
    {Map<String, Set<String>> clashes = const {}}) {
  final s = schedule.settings;
  final queues = [
    for (var m = 1; m <= s.mats; m++)
      [for (final x in schedule.slots) if (x.mat == m && t.categories.contains(x.category)) x]..sort((a, b) => a.order.compareTo(b.order)),
  ];
  final next = List<int>.filled(s.mats, 0);
  final busy = List<int>.filled(s.mats, _minutesOf(s.start));
  final mats = [for (var m = 0; m < s.mats; m++) <ScheduledCategory>[]];
  final placed = <String, (int, int)>{};
  while (true) {
    int? m;
    for (var k = 0; k < s.mats; k++) {
      if (next[k] < queues[k].length && (m == null || busy[k] < busy[m])) m = k;
    }
    if (m == null) break;
    final x = queues[m][next[m]++];
    final n = entries[x.category] ?? 0;
    final bouts = scheduleBouts(n, repechage: s.repechage);
    final length = _duration(t, x.category, n, s);
    final start = _freeStart(busy[m], length, s, t.days, [for (final c in clashes[x.category] ?? const <String>{}) ?placed[c]]);
    mats[m].add(ScheduledCategory(category: x.category, mat: m + 1, entries: n, bouts: bouts, start: start, end: start + length));
    if (length > 0) {
      placed[x.category] = (start, start + length);
      busy[m] = start + length + s.categoryGapMinutes.ceil();
    }
  }
  return mats;
}

/// Categories with at least two entries that no mat holds yet (entered after the schedule was made).
List<String> unscheduledCategories(Tournament t, Map<String, int> entries, TournamentSchedule schedule) {
  final placed = {for (final x in schedule.slots) if (x.mat <= schedule.settings.mats) x.category};
  return [
    for (final c in t.categories)
      if (!placed.contains(c) && scheduleBouts(entries[c] ?? 0, repechage: schedule.settings.repechage) > 0) c,
  ];
}

/// [slots] with [category] moved to [mat] at [order] (the end when past it), each mat numbered again from 0.
List<ScheduleSlot> moveSlot(List<ScheduleSlot> slots, String category, int mat, int order) {
  final byMat = <int, List<String>>{};
  for (final x in [...slots]..sort((a, b) => a.mat != b.mat ? a.mat.compareTo(b.mat) : a.order.compareTo(b.order))) {
    if (x.category == category) continue;
    byMat.putIfAbsent(x.mat, () => []).add(x.category);
  }
  final target = byMat.putIfAbsent(mat, () => []);
  target.insert(order.clamp(0, target.length), category);
  return [
    for (final MapEntry(key: m, value: cats) in byMat.entries)
      for (final (i, c) in cats.indexed) ScheduleSlot(category: c, mat: m, order: i),
  ];
}
