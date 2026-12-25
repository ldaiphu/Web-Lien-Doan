import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up categories and entries only.
const _kataKids = 'Kata cá nhân nam đến 10 tuổi';
const _kataTeen = 'Kata cá nhân nữ 11-15 tuổi';
const _kumiteKids = 'Kumite cá nhân nam đến 10 tuổi 30kg';
const _kumiteTeen = 'Kumite cá nhân nam 11-15 tuổi 45kg';
const _kumiteSenior = 'Kumite cá nhân nam trên 15 tuổi 60kg';
const _teamMen = 'Kumite đồng đội nam trên 15 tuổi';
const _teamWomen = 'Kumite đồng đội nữ trên 15 tuổi';
const _alone = 'Kata cá nhân nam trên 15 tuổi';

const _kids = AgeGroup('Đến 10 tuổi', maxAge: 10);
const _teen = AgeGroup('11-15', minAge: 11, maxAge: 15);
const _senior = AgeGroup('Trên 15', minAge: 16);
final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const [_kataKids, _kataTeen, _alone, _kumiteKids, _kumiteTeen, _kumiteSenior, _teamMen, _teamWomen],
  categoryAges: const {
    _kataKids: _kids, _kumiteKids: _kids, _kataTeen: _teen, _kumiteTeen: _teen,
    _kumiteSenior: _senior, _teamMen: _senior, _teamWomen: _senior, _alone: _senior,
  },
  categoryKinds: const {_teamMen: CategoryKind.team7, _teamWomen: CategoryKind.team4},
  categoryGenders: const {_teamMen: 'Nam', _teamWomen: 'Nữ'},
);

void main() {
  test('bouts: single elimination, plus the repechage on each side and the bronze bouts', () {
    expect(scheduleBouts(0), 0);
    expect(scheduleBouts(1), 0);
    expect(scheduleBouts(2), 1);
    expect(scheduleBouts(3), 2);
    expect(scheduleBouts(8), 7 + 4); // three rounds: two losers to each finalist
    expect(scheduleBouts(9), 8 + 6);
    expect(scheduleBouts(8, repechage: false), 7);
  });

  test('minutes per bout follow the discipline, the age and the team size', () {
    const s = ScheduleSettings();
    expect(boutMinutes(_t, _kataKids, s), 4.5);
    expect(boutMinutes(_t, _kumiteKids, s), 3); // 1.5 + 1.5
    expect(boutMinutes(_t, _kumiteTeen, s), 3.5); // 2 + 1.5
    expect(boutMinutes(_t, _kumiteSenior, s), 4.5); // 3 + 1.5
    expect(boutMinutes(_t, _teamMen, s), 5 * 4.5);
    expect(boutMinutes(_t, _teamWomen, s), 3 * 4.5);
  });

  test('"Tự xếp lịch" spreads the categories on the free mat in the tournament order, and times follow', () {
    const s = ScheduleSettings(mats: 2, start: '08:00', breakFrom: '11:30', breakTo: '13:30');
    final entries = {_kataKids: 8, _kataTeen: 5, _alone: 1, _kumiteKids: 6, _kumiteTeen: 12, _kumiteSenior: 3, _teamMen: 2, _teamWomen: 3};
    final slots = autoSchedule(_t, entries, s);
    expect(slots.map((x) => x.category), isNot(contains(_alone)), reason: 'one entry: nothing to hold');
    expect(slots.firstWhere((x) => x.category == _kataKids).mat, 1);
    expect(slots.firstWhere((x) => x.category == _kataTeen).mat, 2);
    final timeline = scheduleTimeline(_t, entries, TournamentSchedule(tournamentId: 't1', settings: s, slots: slots));
    expect(timeline.length, 2);
    final first = timeline[0].first;
    expect((first.category, first.start, first.bouts), (_kataKids, 8 * 60, 11));
    expect(first.end, 8 * 60 + (11 * 4.5).ceil());
    for (final mat in timeline) {
      for (final (i, c) in mat.indexed.skip(1)) {
        expect(c.start, greaterThanOrEqualTo(mat[i - 1].end + 5), reason: 'the gap between categories');
        // nothing starts in the lunch break, and nothing runs into it
        expect(c.start >= 13 * 60 + 30 || c.end <= 11 * 60 + 30, isTrue, reason: c.category);
      }
    }
    final ends = [for (final mat in timeline) mat.last.end];
    expect((ends[0] - ends[1]).abs(), lessThan(90), reason: 'the mats end about together');
  });

  test('"Tự xếp lịch": one age group after the other on all mats, and no athlete in two places', () {
    const groups = [
      ('đến 10 tuổi', AgeGroup('Đến 10 tuổi', maxAge: 10)),
      ('11-13 tuổi', AgeGroup('11-13', minAge: 11, maxAge: 13)),
      ('14-17 tuổi', AgeGroup('14-17', minAge: 14, maxAge: 17)),
      ('từ 18 tuổi', AgeGroup('Từ 18', minAge: 18)),
    ];
    final cats = <String>[];
    final ages = <String, AgeGroup>{};
    final kinds = <String, CategoryKind>{};
    for (final d in ['Kata', 'Kumite']) {
      for (final (name, age) in groups) {
        for (final g in ['nam', 'nữ']) {
          for (final w in d == 'Kata' ? [''] : [' 40kg', ' 50kg', ' trên 50kg']) {
            final c = '$d cá nhân $g $name$w';
            cats.add(c);
            ages[c] = age;
          }
        }
        final team = '$d đồng đội nam $name';
        cats.add(team);
        ages[team] = age;
        kinds[team] = d == 'Kata' ? CategoryKind.team4 : CategoryKind.team7;
      }
    }
    final t = Tournament(id: 't2', name: 'Giải mẫu', startDate: DateTime(2026, 12, 20), days: 2, categories: cats, categoryAges: ages, categoryKinds: kinds);
    // made-up athletes: the kata men of an age group also fight kumite 40kg, and make its kata team
    // and its kumite team
    final regs = <Registration>[];
    for (final (i, c) in cats.indexed) {
      if (kinds.containsKey(c)) continue;
      final kumite40 = c.startsWith('Kumite cá nhân nam') && c.endsWith(' 40kg');
      final name = kumite40 ? c.replaceFirst('Kumite', 'Kata').replaceFirst(' 40kg', '') : c;
      for (var k = 0; k < (kumite40 ? 5 : 3 + i % 6); k++) {
        regs.add(Registration(id: 'r${regs.length}', tournamentId: 't2', clubId: 'c$k', fullName: '$name $k', birthYear: 2010, gender: 'Nam', category: c));
      }
    }
    for (final (name, _) in groups) {
      for (final (from, team) in [('Kata cá nhân nam $name', 'Kata đồng đội nam $name'), ('Kata cá nhân nam $name', 'Kumite đồng đội nam $name')]) {
        for (final r in [...regs.where((r) => r.category == from)]) {
          regs.add(Registration(id: 'r${regs.length}', tournamentId: 't2', clubId: r.clubId, fullName: r.fullName, birthYear: 2010, gender: 'Nam', category: team, teamNo: 1));
        }
      }
    }
    final clashes = scheduleClashes(t, regs);
    expect(clashes['Kata cá nhân nam 11-13 tuổi'],
        {'Kata đồng đội nam 11-13 tuổi', 'Kumite cá nhân nam 11-13 tuổi 40kg', 'Kumite đồng đội nam 11-13 tuổi'}, reason: 'kata and kumite too');
    expect(clashes.containsKey('Kata cá nhân nữ 11-13 tuổi'), isFalse);
    final entries = scheduleEntries(t, regs);
    const s = ScheduleSettings(mats: 4, awardMorning: null, awardAfternoon: null);
    final timeline = scheduleTimeline(t, entries, TournamentSchedule(tournamentId: 't2', settings: s, slots: autoSchedule(t, entries, s, clashes: clashes)),
        clashes: clashes);
    expect(timeline.expand((m) => m).length, cats.length);
    expect(scheduleClashing(timeline, clashes), isEmpty, reason: 'an athlete never has two categories at once');
    int rank(String c) => CategoryDiscipline.of(c).index * groups.length + groups.indexWhere((g) => g.$2 == ages[c]);
    for (final (i, mat) in timeline.indexed) {
      final ranks = [for (final c in mat) rank(c.category)];
      for (var k = 1; k < ranks.length; k++) {
        expect(ranks[k], greaterThanOrEqualTo(ranks[k - 1]), reason: 'mat ${i + 1} goes back to an earlier age group or to kata: $ranks');
      }
      // a block may have fewer categories than mats, so a mat can miss one
      expect({for (final c in mat) ages[c.category]}.length, greaterThanOrEqualTo(groups.length - 1), reason: 'mat ${i + 1} sees the age groups');
    }
    // across the mats too: an age group starts only once the one two before has all started
    final all = [for (final mat in timeline) ...mat];
    for (final c in all) {
      final late = all.where((x) => rank(x.category) <= rank(c.category) - 2 && x.start > c.start);
      expect(late, isEmpty, reason: '${c.category} starts before ${late.map((x) => x.category)}');
    }
    // moved by hand onto the same time on another mat: reported
    final schedule = TournamentSchedule(tournamentId: 't2', settings: s, slots: const [
      ScheduleSlot(category: 'Kata cá nhân nam 11-13 tuổi', mat: 1, order: 0),
      ScheduleSlot(category: 'Kata đồng đội nam 11-13 tuổi', mat: 2, order: 0),
    ]);
    expect(scheduleClashing(scheduleTimeline(t, entries, schedule), clashes), hasLength(1), reason: 'without the clashes the timeline overlaps them');
    expect(scheduleClashing(scheduleTimeline(t, entries, schedule, clashes: clashes), clashes), isEmpty, reason: 'with them the team waits');
  });

  test('medal ceremonies stop the mats; the day ends, and the rest goes to the next morning', () {
    final cats = [for (var i = 0; i < 12; i++) 'Kumite cá nhân nam trên 15 tuổi ${50 + i}kg'];
    final ages = {for (final c in cats) c: _senior};
    final entries = {for (final c in cats) c: 8}; // 7 + 4 = 11 bouts × 4.5 min = 50 min
    const s = ScheduleSettings(mats: 1, start: '08:00', breakFrom: '11:30', breakTo: '13:30', dayEnd: '17:00',
        awardMorning: '10:00', awardAfternoon: '15:30', awardMinutes: 15, awardEndMinutes: 20);
    for (final days in [1, 2]) {
      final t = Tournament(id: 't3', name: 'Giải mẫu', startDate: DateTime(2026, 12, 20), days: days, categories: cats, categoryAges: ages);
      final timeline = scheduleTimeline(t, entries, TournamentSchedule(tournamentId: 't3', settings: s, slots: autoSchedule(t, entries, s)));
      final mat = timeline.single;
      for (final c in mat) {
        final day = (scheduleDay(c.start) - 1) * kMinutesPerDay;
        final from = c.start - day, to = c.end - day;
        for (final (a, b) in [(600, 615), (690, 810), (930, 945)]) {
          expect(from >= b || to <= a, isTrue, reason: '${clockOf(c.start)}–${clockOf(c.end)} runs into a pause');
        }
      }
      final awards = scheduleAwards(timeline, s);
      if (days == 1) {
        expect(mat.every((c) => scheduleDay(c.start) == 1), isTrue);
        expect(scheduleOverruns(timeline, s), isNotEmpty, reason: 'one day is not enough');
        expect([for (final a in awards) a.kind], ['morning', 'afternoon', 'end']);
      } else {
        expect(scheduleOverruns(timeline, s), isEmpty);
        expect(mat.where((c) => scheduleDay(c.start) == 2).first.start, kMinutesPerDay + 8 * 60, reason: 'the next morning');
        expect(mat.where((c) => scheduleDay(c.start) == 1).every((c) => c.end <= 17 * 60), isTrue);
        final end1 = awards.firstWhere((a) => a.kind == 'end' && a.day == 1);
        expect(end1.start, mat.where((c) => scheduleDay(c.start) == 1).last.end);
        expect(end1.end - end1.start, 20);
        expect(awards.where((a) => a.day == 2).map((a) => a.kind).last, 'end');
      }
    }
    final back = ScheduleSettings.fromJson(s.toJson());
    expect((back.dayEnd, back.awardMorning, back.awardAfternoon, back.awardMinutes, back.awardEndMinutes), ('17:00', '10:00', '15:30', 15.0, 20.0));
    expect(ScheduleSettings.fromJson(const {'award_morning': null}).awardMorning, isNull, reason: 'turned off stays off');
    expect(clockOf(kMinutesPerDay + 8 * 60), '08:00');
  });

  test('moving a category, and categories entered after the schedule was made', () {
    const s = ScheduleSettings(mats: 2);
    final entries = {_kataKids: 4, _kataTeen: 4, _kumiteKids: 4};
    final slots = autoSchedule(_t, entries, s);
    final moved = moveSlot(slots, _kumiteKids, 2, 0);
    final onTwo = [for (final x in moved) if (x.mat == 2) x]..sort((a, b) => a.order.compareTo(b.order));
    expect(onTwo.first.category, _kumiteKids);
    expect(onTwo.map((x) => x.order), [0, 1]);
    final later = {...entries, _kumiteSenior: 2};
    expect(unscheduledCategories(_t, later, TournamentSchedule(tournamentId: 't1', settings: s, slots: moved)), [_kumiteSenior]);
  });

  test('settings read back as written; times are typed loosely', () {
    const s = ScheduleSettings(mats: 4, start: '07:30', breakFrom: null, breakTo: null, kataMinutes: 2.5, repechage: false);
    final back = ScheduleSettings.fromJson(s.toJson());
    expect((back.mats, back.start, back.breakFrom, back.kataMinutes, back.repechage), (4, '07:30', null, 2.5, false));
    expect(ScheduleSettings.fromJson(const {'mats': 40}).mats, kMaxMats);
    expect(scheduleTime('7h30'), '07:30');
    expect(scheduleTime('13:05'), '13:05');
    expect(scheduleTime('25:00'), isNull);
    expect(clockOf(13 * 60 + 5), '13:05');
  });

  test('what is saved carries the figures and times, which visitors see', () {
    const s = ScheduleSettings(mats: 2);
    final entries = {_kataKids: 4, _kataTeen: 3, _kumiteKids: 2};
    final schedule = TournamentSchedule(tournamentId: 't1', settings: s, slots: autoSchedule(_t, entries, s));
    final live = scheduleTimeline(_t, entries, schedule);
    final saved = TournamentSchedule.fromJson({
      'tournament_id': 't1',
      'settings': s.toJson(),
      'slots': [for (final x in schedule.withSnapshot(live).slots) x.toJson()],
      'published_at': '2026-12-25T03:00:00Z',
    });
    expect(saved.published, isTrue);
    final seen = saved.savedTimeline;
    expect([for (final m in seen) [for (final c in m) (c.category, c.entries, c.bouts, c.start, c.end)]],
        [for (final m in live) [for (final c in m) (c.category, c.entries, c.bouts, c.start, c.end)]]);
  });
}
