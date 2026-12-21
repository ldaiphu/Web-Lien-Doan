import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const ['Kata cá nhân nam 11-15 tuổi', 'Kata đồng đội nam 11-15 tuổi', 'Kumite đồng đội nam', 'Kumite cá nhân nữ (40kg)'],
  categoryKinds: const {'Kata đồng đội nam 11-15 tuổi': CategoryKind.team4, 'Kumite đồng đội nam': CategoryKind.team4},
);

var _n = 0;
Registration _r(String club, String name, int year, String category, {int? team}) => Registration(
      id: 'r${++_n}',
      tournamentId: 't1',
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: 'Nam',
      category: category,
      teamNo: team,
    );

const _head = '"event";"category";"team";"place";"place_real";"person";"birth";"club";"team_name"\r\n';

String _line(List<String> f) => '${f.map((x) => '"${x.replaceAll('"', '""')}"').join(';')}\r\n';

void main() {
  final units = {'a': 'CLB Karate Mẫu A', 'b': 'CLB Karate Mẫu B (Phường Một)', 'c': 'Võ đường C'};
  String unit(String id) => units[id]!;

  test('parses the tool\'s file: quotes, a byte order mark, CRLF; places outside 1–4 are left out', () {
    final text = '\uFEFF$_head'
        '${_line(['Giải "mẫu"', 'Kata cá nhân nam 11-15 tuổi', '', '1', '1', 'Hồ_Văn_Mười Ba', '2012-01-01', 'CLB Karate Mẫu A(CLB Karate Mẫu A)', ''])}'
        '${_line(['Giải "mẫu"', 'Kata đồng đội nam 11-15 tuổi', 't', '3', '0', '', '', 'Võ đường C(Võ đường C)', 'Võ đường C - Đội 1(Một_Hai; Ba)'])}'
        '${_line(['Giải "mẫu"', 'Kata cá nhân nam 11-15 tuổi', '', '5', '5', 'X Y', '', 'Z', ''])}';
    final lines = SetResultLine.parse(text);
    expect(lines, hasLength(2));
    expect(lines.first.event, 'Giải "mẫu"');
    expect(lines.first.personName, 'Hồ Văn Mười Ba');
    expect(lines.first.clubName, 'CLB Karate Mẫu A');
    expect(lines.first.birthYear, 2012);
    expect(lines.last.team, isTrue);
    expect(lines.last.teamLabel, 'Võ đường C - Đội 1');
    expect(SetResultLine.eventsOf(lines), ['Giải "mẫu"']);
  });

  test('another CSV is refused with a message', () {
    expect(() => SetResultLine.parse('CLB A;A;VIE;An;Nguyễn Văn;m\n'), throwsA(isA<FormatException>()));
    expect(() => SetResultLine.parse(''), throwsA(isA<FormatException>()));
  });

  test('people match by name and unit; the two bronzes become places 3 and 4', () {
    const c = 'Kata cá nhân nam 11-15 tuổi';
    final regs = [
      _r('a', 'Hồ Văn Mười Ba', 2012, c),
      _r('b', 'Bùi Văn Tám', 2012, c),
      _r('c', 'Nguyễn Văn Một', 2011, c),
      _r('c', 'Lê Văn Ba', 2013, c),
      _r('a', 'Lê Văn Ba', 2013, c), // a namesake in another unit
    ];
    final lines = [
      SetResultLine(event: 'e', category: c, place: 3, placeReal: 4, person: 'Lê_Văn Ba', birthYear: 2013, club: 'Võ đường C(Võ đường C)'),
      SetResultLine(event: 'e', category: c, place: 1, placeReal: 1, person: 'Hồ_Văn_Mười Ba', club: 'CLB Karate Mẫu A(CLB Karate Mẫu A)'),
      SetResultLine(event: 'e', category: c, place: 2, placeReal: 2, person: 'Bùi_Văn Tám', club: 'CLB Karate Mẫu B - Phường Một(CLB Karate Mẫu B)'),
      SetResultLine(event: 'e', category: c, place: 3, placeReal: 3, person: 'Nguyễn_Văn Một', club: 'Võ đường C(Võ đường C)'),
    ];
    final x = SetResultImport.of(_t, regs, lines, unitName: unit);
    expect(x.problems, isEmpty);
    expect([for (final m in x.matches) (m.place, m.registration.id)], [(1, regs[0].id), (2, regs[1].id), (3, regs[2].id), (4, regs[3].id)]);
  });

  test('a person whose unit was changed in SET is found by name and birth year, and flagged', () {
    const c = 'Kata cá nhân nam 11-15 tuổi';
    final regs = [_r('a', 'Trần An', 2012, c)];
    final x = SetResultImport.of(_t, regs, [
      SetResultLine(event: 'e', category: c, place: 1, person: 'Trần An', birthYear: 2012, club: 'Đổi tên(Đổi tên)'),
    ], unitName: unit);
    expect(x.matches.single.otherClub, isTrue);
  });

  test('teams match by the name the export gave them, or as the unit\'s only team', () {
    const kata = 'Kata đồng đội nam 11-15 tuổi';
    const kumite = 'Kumite đồng đội nam';
    final regs = [
      _r('a', 'Một', 2012, kata, team: 1),
      _r('a', 'Hai', 2012, kata, team: 1),
      _r('a', 'Ba', 2012, kata, team: 2),
      _r('a', 'Bốn', 2012, kumite, team: 1),
      _r('c', 'Năm', 2012, kata, team: 1),
    ];
    final x = SetResultImport.of(_t, regs, [
      SetResultLine(event: 'e', category: kata, team: true, place: 1, club: 'CLB Karate Mẫu A(x)', teamName: 'CLB Karate Mẫu A - Đội 2 - Kata đồng đội nam 11-15 tuổi(Ba)'),
      SetResultLine(event: 'e', category: kata, team: true, place: 2, club: 'Võ đường C(Võ đường C)', teamName: 'Đội đã đổi tên(Năm)'),
      SetResultLine(event: 'e', category: kumite, team: true, place: 1, club: 'CLB Karate Mẫu A(x)', teamName: 'CLB Karate Mẫu A - Đội 1 - Kumite đồng đội nam(Bốn)'),
    ], unitName: unit);
    expect(x.problems, isEmpty);
    expect([for (final m in x.matches) (m.category, m.place, m.registration.fullName)], [
      (kata, 1, 'Ba'),
      (kata, 2, 'Năm'),
      (kumite, 1, 'Bốn'),
    ]);
  });

  test('unknown categories and people, a second gold and a third bronze are problems, not guesses', () {
    const c = 'Kata cá nhân nam 11-15 tuổi';
    final regs = [for (final n in ['A Một', 'B Hai', 'C Ba', 'D Bốn', 'E Năm']) _r('a', n, 2012, c)];
    SetResultLine l(int place, String person) => SetResultLine(event: 'e', category: c, place: place, person: person, club: 'CLB Karate Mẫu A(A)');
    final x = SetResultImport.of(_t, regs, [
      l(1, 'A Một'),
      l(1, 'B Hai'),
      l(3, 'C Ba'),
      l(3, 'D Bốn'),
      l(3, 'E Năm'),
      l(2, 'Không Có'),
      const SetResultLine(event: 'e', category: 'Nội dung lạ', place: 1, person: 'A Một'),
    ], unitName: unit);
    expect([for (final m in x.matches) m.registration.fullName], ['A Một', 'C Ba', 'D Bốn']);
    expect(x.problems, hasLength(4));
    expect(x.problems.map((p) => p.reason).join('\n'), allOf(contains('vàng'), contains('đồng'), contains('Không Có'), contains('Nội dung lạ')));
  });

  test('a category name SET got through the export (brackets become dashes) still matches', () {
    const c = 'Kumite cá nhân nữ (40kg)';
    final regs = [_r('a', 'Trần Thị Bình', 2012, c)];
    final x = SetResultImport.of(_t, regs, [
      SetResultLine(event: 'e', category: SetEntryExport.categoryName(c), place: 1, person: 'Trần_Thị Bình', club: 'CLB Karate Mẫu A(A)'),
    ], unitName: unit);
    expect(x.matches.single.category, c);
  });
}
