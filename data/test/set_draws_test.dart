import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const ['Kata cá nhân nam 11-15 tuổi', 'Kumite đồng đội nam'],
  categoryKinds: const {'Kumite đồng đội nam': CategoryKind.team4},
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

const _head = '"event";"category";"team";"pool";"pos";"person";"birth";"club";"team_name"\r\n';

String _line(List<String> f) => '${f.map((x) => '"${x.replaceAll('"', '""')}"').join(';')}\r\n';

void main() {
  final units = {'a': 'CLB Karate Mẫu A', 'b': 'CLB Karate Mẫu B'};
  String unit(String id) => units[id]!;

  // the lines SET 13 drew on, read off its own sheets on 2026-12-29 (index in SET's order, null = bye)
  test('the first round is laid out as SET draws it: byes beside seed 1, 2, 3…, above the entrant', () {
    expect(setDrawLayout(1), [0]);
    expect(setDrawLayout(2), [0, 1]);
    expect(setDrawLayout(3), [0, 1, null, 2]);
    expect(setDrawLayout(7), [0, 1, 2, 3, 4, 5, null, 6]);
    expect(setDrawLayout(9), [0, 1, null, 2, null, 3, null, 4, null, 5, null, 6, null, 7, null, 8]);
    expect(setDrawLayout(12), [0, 1, null, 2, 3, 4, null, 5, 6, 7, null, 8, 9, 10, null, 11]);
    final l17 = setDrawLayout(17);
    expect(l17.sublist(0, 4), [0, 1, null, 2]);
    expect(l17.where((x) => x == null), hasLength(15));
    expect(l17.last, 16);
    for (final n in [5, 6, 13, 24, 31, 40, 64]) {
      final l = setDrawLayout(n);
      expect(l.whereType<int>().toList(), List.generate(n, (i) => i), reason: '$n');
      for (var p = 0; p < l.length ~/ 2; p++) {
        expect(l[2 * p] == null && l[2 * p + 1] == null, isFalse, reason: 'two byes in a bout, $n');
      }
    }
  });

  test('parses the tool\'s file; another CSV is refused', () {
    final lines = SetDrawLine.parse('\uFEFF$_head'
        '${_line(['Giải mẫu', 'Kata cá nhân nam 11-15 tuổi', '', '1', '0', 'Hồ_Văn_Mười Ba', '2012-01-01', 'CLB Karate Mẫu A(CLB Karate Mẫu A)', ''])}');
    expect(lines.single.label, 'Hồ Văn Mười Ba (CLB Karate Mẫu A)');
    expect(lines.single.birthYear, 2012);
    expect(() => SetDrawLine.parse('"event";"category"\r\n'), throwsA(isA<FormatException>()));
  });

  test('a category is taken over with SET\'s order on its lines; one that differs from the site is a problem', () {
    const c = 'Kata cá nhân nam 11-15 tuổi';
    const team = 'Kumite đồng đội nam';
    final regs = [
      _r('a', 'Hồ Văn Mười Ba', 2012, c),
      _r('b', 'Bùi Văn Tám', 2012, c),
      _r('a', 'Nguyễn Văn Một', 2011, c),
      _r('a', 'Lê Văn Hai', 2000, team, team: 1),
      _r('a', 'Lê Văn Ba', 2000, team, team: 1),
      _r('b', 'Trần Văn Bốn', 2000, team, team: 1),
    ];
    final text = _head +
        _line(['Giải mẫu', c, '', '1', '0', 'Bùi_Văn Tám', '2012-01-01', 'CLB Karate Mẫu B(B)', '']) +
        _line(['Giải mẫu', c, '', '1', '1', 'Nguyễn_Văn Một', '2011-01-01', 'CLB Karate Mẫu A(A)', '']) +
        _line(['Giải mẫu', c, '', '1', '2', 'Hồ_Văn_Mười Ba', '2012-01-01', 'CLB Karate Mẫu A(A)', '']) +
        // the site has two teams, SET only one
        _line(['Giải mẫu', team, 't', '1', '0', '', '', 'CLB Karate Mẫu A(A)', 'CLB Karate Mẫu A - Đội 1']) +
        _line(['Giải mẫu', 'Kumite cá nhân nữ', '', '1', '0', 'X_Y', '', 'Z', '']);
    final d = SetDrawImport.of(_t, regs, SetDrawLine.parse(text), unitName: unit);
    expect(d.categories, hasLength(1));
    expect(d.categories.single.registrationIds, [regs[1].id, regs[2].id, null, regs[0].id]);
    expect(d.categories.single.labels.last, 'Hồ Văn Mười Ba (CLB Karate Mẫu A)');
    expect(d.problems.map((p) => p.category), unorderedEquals(['Kumite cá nhân nữ', _t.categoryLabel(team)]));
  });
}
