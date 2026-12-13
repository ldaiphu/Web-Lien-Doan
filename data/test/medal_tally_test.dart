import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

TournamentResult _r(String category, int place, String? clubId, String name) =>
    TournamentResult(tournamentId: 't1', category: category, place: place, clubId: clubId, fullName: 'VĐV', clubName: name);

void main() {
  test('ranks units by gold, then silver, then bronze; equal medals share a rank', () {
    final tally = MedalTally.compute([
      _r('Kata nam', 1, 'a', 'CLB A'),
      _r('Kata nam', 2, 'b', 'CLB B'),
      _r('Kata nam', 3, 'c', 'CLB C'),
      _r('Kata nam', 4, 'c', 'CLB C'),
      _r('Kumite nữ', 1, 'b', 'CLB B'),
      _r('Kumite nữ', 2, 'a', 'CLB A'),
      _r('Kumite nữ', 3, 'd', 'CLB D'),
      _r('Kumite nữ', 4, null, 'Đơn vị khách'),
      _r('Kata đồng đội', 1, 'c', 'CLB C'), // a team medal is one row, so it counts once
    ], unitName: (r) => r.clubName!);
    expect([for (final r in tally.rows) r.name], ['CLB A', 'CLB B', 'CLB C', 'CLB D', 'Đơn vị khách']);
    expect([for (final r in tally.rows) r.rank], [1, 1, 3, 4, 4]); // A and B: 1 gold 1 silver each
    final c = tally.rows[2];
    expect((c.gold, c.silver, c.bronze, c.total), (1, 0, 2, 3)); // places 3 and 4 are both bronze
    expect(tally.rows.last.clubId, isNull);
    expect((tally.gold, tally.silver, tally.bronze, tally.total), (3, 2, 4, 9));
    expect(tally.categories, 3);
  });

  test('more gold ranks above more medals in all', () {
    final tally = MedalTally.compute([
      _r('A', 1, 'x', 'X'),
      _r('B', 2, 'y', 'Y'),
      _r('C', 2, 'y', 'Y'),
      _r('D', 3, 'y', 'Y'),
    ], unitName: (r) => r.clubName!);
    expect([for (final r in tally.rows) (r.name, r.rank)], [('X', 1), ('Y', 2)]);
  });

  test('a unit is found by club id, under the name the caller gives; no results, no rows', () {
    final tally = MedalTally.compute([
      _r('A', 1, 'x', 'Tên cũ'),
      _r('B', 1, 'x', 'Tên khác'),
    ], unitName: (r) => 'Đơn vị X');
    expect(tally.rows.single.name, 'Đơn vị X');
    expect(tally.rows.single.gold, 2);
    expect(MedalTally.compute(const [], unitName: (r) => '').isEmpty, isTrue);
  });
}
