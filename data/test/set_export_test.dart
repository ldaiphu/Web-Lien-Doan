import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const ['Kumite nữ 11-15 tuổi 40kg', 'Kata cá nhân nam đến 10 tuổi', 'Kata đồng đội nam 11-15 tuổi', 'Kumite đồng đội nam'],
  categoryAges: const {
    'Kata cá nhân nam đến 10 tuổi': AgeGroup('Đến 10 tuổi', maxAge: 10),
    'Kumite nữ 11-15 tuổi 40kg': AgeGroup('11-15', minAge: 11, maxAge: 15),
    'Kata đồng đội nam 11-15 tuổi': AgeGroup('11-15', minAge: 11, maxAge: 15),
  },
  categoryKinds: const {'Kata đồng đội nam 11-15 tuổi': CategoryKind.team4, 'Kumite đồng đội nam': CategoryKind.team4},
  categoryGenders: const {'Kumite nữ 11-15 tuổi 40kg': 'Nữ'},
);

Registration _r(String club, String name, int year, String gender, String category, {int? team, bool coach = false, String t = 't1'}) =>
    Registration(tournamentId: t, clubId: club, fullName: name, birthYear: year, gender: gender, category: category, teamNo: team, isCoach: coach);

/// The gap SET names get before the age.
const _g = SetEntryExport.ageGap;

void main() {
  final units = {'a': 'CLB Karate Mẫu A', 'b': 'CLB Karate Mẫu B (Phường Một)'};

  test('one line per athlete entry in SET order: units, then categories, teams together', () {
    final x = SetEntryExport.of(_t, [
      _r('b', 'Lê Minh Cường', 2012, 'Nam', 'Kata đồng đội nam 11-15 tuổi', team: 1),
      _r('a', 'Trần Thị Bình', 2013, 'Nữ', 'Kumite nữ 11-15 tuổi 40kg'),
      _r('a', 'Nguyễn Văn An', 2017, 'Nam', 'Kata cá nhân nam đến 10 tuổi'),
      _r('b', 'Phạm Quốc Dũng', 2011, 'Nam', 'Kata đồng đội nam 11-15 tuổi', team: 1),
      _r('a', 'Huấn Luyện Viên', 1990, 'Nam', 'Huấn luyện viên', coach: true), // officials are left out
      _r('a', 'Khác Giải', 2015, 'Nam', 'Kata cá nhân nam đến 10 tuổi', t: 't2'), // another tournament
    ], unitName: (id) => units[id]!);

    expect(x.csv.split('\n'), [
      'CLB Karate Mẫu A;CLB Karate Mẫu A;VIE;An;Nguyễn Văn;m;2017-01-01;Kata cá nhân nam$_g$_gđến 10 tuổi;m;;;0;11',
      'CLB Karate Mẫu A;CLB Karate Mẫu A;VIE;Bình;Trần Thị;f;2013-01-01;Kumite nữ${_g}11-15 tuổi 40kg;f;;;0;16',
      'CLB Karate Mẫu B - Phường Một;CLB Karate Mẫu B;VIE;Cường;Lê Minh;m;2012-01-01;Kata đồng đội nam${_g}11-15 tuổi;m;t;CLB Karate Mẫu B - Phường Một - Đội 1;0;16',
      'CLB Karate Mẫu B - Phường Một;CLB Karate Mẫu B;VIE;Dũng;Phạm Quốc;m;2011-01-01;Kata đồng đội nam${_g}11-15 tuổi;m;t;CLB Karate Mẫu B - Phường Một - Đội 1;0;16',
      '',
    ]);
    expect((x.athletes, x.teams), (4, 1));
    // no byte order mark, and the fields split on ';' as SET splits them
    expect(x.bytes.take(3), isNot([0xEF, 0xBB, 0xBF]));
    expect(utf8.decode(x.bytes), x.csv);
  });

  test('seeds go into column 24 ("Seeding"); team members carry the team seed', () {
    final regs = [
      Registration(id: 'r1', tournamentId: 't1', clubId: 'a', fullName: 'Nguyễn Văn An', birthYear: 2017, gender: 'Nam', category: 'Kata cá nhân nam đến 10 tuổi'),
      Registration(id: 'r2', tournamentId: 't1', clubId: 'a', fullName: 'Lê Văn Bảo', birthYear: 2017, gender: 'Nam', category: 'Kata cá nhân nam đến 10 tuổi'),
      Registration(id: 'r3', tournamentId: 't1', clubId: 'b', fullName: 'Lê Minh Cường', birthYear: 2012, gender: 'Nam', category: 'Kata đồng đội nam 11-15 tuổi', teamNo: 1),
      Registration(id: 'r4', tournamentId: 't1', clubId: 'b', fullName: 'Phạm Quốc Dũng', birthYear: 2011, gender: 'Nam', category: 'Kata đồng đội nam 11-15 tuổi', teamNo: 1),
    ];
    final seeds = {'r1': 2, 'r3': 1, 'r4': 1};
    final x = SetEntryExport.of(_t, regs, unitName: (id) => units[id]!, seedOf: (r) => seeds[r.id]);
    final byName = {for (final row in x.rows) row[3]: row};
    expect(byName['An']!.length, 24);
    expect(byName['An']![SetEntryExport.seedColumn], '2');
    expect(byName['An']!.sublist(13, 23), everyElement(''));
    expect(byName['Bảo']!.length, 13); // no seed: the line stays as before
    expect([byName['Cường']![23], byName['Dũng']![23]], ['1', '1']);

    // the entries a seed is given to: one per person, one per team
    expect(seedEntries(_t, 'Kata đồng đội nam 11-15 tuổi', regs).map((e) => (e.team, e.members.length)), [(true, 2)]);
    expect(seedEntries(_t, 'Kata cá nhân nam đến 10 tuổi', regs).map((e) => e.key), ['r1', 'r2']);
    expect(seedableCategories(_t, regs), ['Kata cá nhân nam đến 10 tuổi', 'Kata đồng đội nam 11-15 tuổi']);
  });

  test('ages: one group up lowers "age from"; without moving up it is the group itself', () {
    expect(SetEntryExport.ages(_t, 'Kumite nữ 11-15 tuổi 40kg'), (0, 16)); // the group below starts at 0
    expect(SetEntryExport.ages(_t, 'Kata cá nhân nam đến 10 tuổi'), (0, 11));
    expect(SetEntryExport.ages(_t, 'Kumite đồng đội nam'), (0, 100)); // no age group
    final strict = Tournament(
      id: 't1',
      name: 'x',
      startDate: DateTime(2026),
      days: 1,
      categories: _t.categories,
      categoryAges: _t.categoryAges,
      allowAgeUp: false,
    );
    expect(SetEntryExport.ages(strict, 'Kumite nữ 11-15 tuổi 40kg'), (11, 16));
  });

  test('a club with teams in two team categories names its teams by category too', () {
    final x = SetEntryExport.of(_t, [
      _r('a', 'Một Hai', 2012, 'Nam', 'Kata đồng đội nam 11-15 tuổi', team: 1),
      _r('a', 'Ba Bốn', 2012, 'Nam', 'Kumite đồng đội nam', team: 1),
    ], unitName: (id) => units[id]!);
    expect([for (final r in x.rows) r[10]], [
      'CLB Karate Mẫu A - Đội 1 - Kata đồng đội nam 11-15 tuổi',
      'CLB Karate Mẫu A - Đội 1 - Kumite đồng đội nam',
    ]);
    expect(x.teams, 2);
  });

  test('categories file: the youngest age group first, with sex, ages and team mark', () {
    expect(SetEntryExport.csvOf(SetEntryExport.categoryRows(_t)).split('\n'), [
      'Kata cá nhân nam$_g$_gđến 10 tuổi;m;0;11;',
      'Kata đồng đội nam${_g}11-15 tuổi;m;0;16;t',
      'Kumite nữ${_g}11-15 tuổi 40kg;f;0;16;',
      'Kumite đồng đội nam;m;0;100;t',
      '',
    ]);
  });

  test('SET sorts categories by name: the spaces put the youngest first within each kind', () {
    const groups = {'trên 15 tuổi': AgeGroup('Trên 15', minAge: 16), 'từ 11-15 tuổi': AgeGroup('11-15', minAge: 11, maxAge: 15), 'đến 10 tuổi': AgeGroup('Đến 10', maxAge: 10)};
    const kinds = ['Kumite đồng đội nam', 'Kumite cá nhân nam', 'Kata đồng đội nam', 'Kata cá nhân nữ', 'Kata cá nhân nam'];
    final t = Tournament(
      id: 't3',
      name: 'Giải mẫu',
      startDate: DateTime(2026, 12, 20),
      days: 1,
      categories: [for (final k in kinds) for (final g in groups.keys) '$k $g', 'Kumite đồng đội nữtừ 11-15 tuổi'],
      categoryAges: {for (final k in kinds) for (final g in groups.entries) '$k ${g.key}': g.value, 'Kumite đồng đội nữtừ 11-15 tuổi': groups['từ 11-15 tuổi']!},
      categoryKinds: {for (final k in kinds) if (k.contains('đồng đội')) for (final g in groups.keys) '$k $g': CategoryKind.team4},
    );
    const g = SetEntryExport.ageGap;
    expect(SetEntryExport.spacedNames(t).values.toList()..sort(), [
      for (final k in kinds.reversed) ...['$k$g$g$gđến 10 tuổi', '$k$g${g}từ 11-15 tuổi', '$k${g}trên 15 tuổi'],
      'Kumite đồng đội nữ$g${g}từ 11-15 tuổi',
    ]);
    // SET's athletes import makes two plain spaces one: none may touch.
    for (final name in SetEntryExport.spacedNames(t).values) {
      expect(name.contains('  '), isFalse, reason: name);
    }
  });

  test('categories file: within an age group Kata before Kumite, individual before team', () {
    const kids = AgeGroup('Đến 10 tuổi', maxAge: 10), teens = AgeGroup('11-15', minAge: 11, maxAge: 15);
    final names = [
      for (final age in ['đến 10 tuổi', '11-15 tuổi'])
        for (final kind in ['Kata cá nhân nam', 'Kata đồng đội nam', 'Kumite cá nhân nam', 'Kumite đồng đội nam']) '$kind $age',
    ];
    final t = Tournament(
      id: 't2',
      name: 'Giải mẫu',
      startDate: DateTime(2026, 12, 20),
      days: 1,
      categories: names.reversed.toList(),
      categoryAges: {for (final n in names) n: n.contains('đến 10') ? kids : teens},
      categoryKinds: {for (final n in names) if (n.contains('đồng đội')) n: CategoryKind.team4},
    );
    expect(SetEntryExport.youngestFirst(t), names);
  });

  test('officials file: coaches as coach, other positions as officials named in Vietnamese', () {
    final rows = SetEntryExport.officialRows(_t, [
      _r('a', 'Lê Văn Săn', 1985, 'Nam', 'Săn sóc viên', coach: true),
      _r('a', 'Phạm Thị Huấn', 1990, 'Nữ', 'Huấn luyện viên', coach: true),
      _r('a', 'Võ Văn Đoàn', 1980, 'Nam', 'Trưởng đoàn', coach: true),
      _r('a', 'Nguyễn Văn An', 2017, 'Nam', 'Kata cá nhân nam đến 10 tuổi'), // athletes are left out
    ], unitName: (id) => units[id]!);
    expect(SetEntryExport.csvOf(rows).split('\n'), [
      'CLB Karate Mẫu A;CLB Karate Mẫu A;VIE;Đoàn;Võ Văn;m;1980-01-01;official;5;Trưởng đoàn',
      'CLB Karate Mẫu A;CLB Karate Mẫu A;VIE;Huấn;Phạm Thị;f;1990-01-01;coach;5;',
      'CLB Karate Mẫu A;CLB Karate Mẫu A;VIE;Săn;Lê Văn;m;1985-01-01;official;5;Săn sóc viên',
      '',
    ]);
  });

  test('names: SET forbidden characters removed, combining marks composed, sex from words', () {
    // "Nguyễn" typed with combining marks, plus characters SET refuses in names
    expect(SetEntryExport.splitName('Nguye\u0302\u0303n  Văn. "An"'), ('An', 'Nguyễn Văn'));
    expect(SetEntryExport.splitName('Ly'), ('Ly', ''));
    expect(SetEntryExport.categoryName('Kata: nữ; (mở rộng)*'), 'Kata nữ - mở rộng');
    expect(SetEntryExport.sex('Nu\u0303'), 'f');
    expect(SetEntryExport.sex(null), '');
    expect(SetEntryExport.categorySex(_t, 'Kata cá nhân nam đến 10 tuổi'), 'm'); // from the name
    expect(SetEntryExport.categorySex(_t, 'Kumite đồng đội nam'), 'm');
    expect(SetEntryExport.shortName('Câu lạc bộ Karate Phường Xuân Hương Đà Lạt'), 'Câu lạc bộ Karate Phường');
  });
}
