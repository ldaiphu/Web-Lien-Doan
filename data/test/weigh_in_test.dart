import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
const _k35 = 'Kumite cá nhân nam 11-15 tuổi 35kg';
const _k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _k45 = 'Kumite cá nhân nam 11-15 tuổi 45kg';
const _k45up = 'Kumite cá nhân nam 11-15 tuổi trên 45kg';
const _kSmall = 'Kumite cá nhân nam đến 10 tuổi 30kg';
const _kGirls = 'Kumite cá nhân nữ 11-15 tuổi 40kg';
const _kata = 'Kata cá nhân nam 11-15 tuổi';
const _kumiteTeam = 'Kumite đồng đội nam';
const _kataTeam = 'Kata đồng đội nam 11-15 tuổi';

const _teen = AgeGroup('11-15', minAge: 11, maxAge: 15);
final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const [_k45up, _k40, _k35, _k45, _kSmall, _kGirls, _kata, _kumiteTeam, _kataTeam],
  categoryAges: const {
    _k35: _teen, _k40: _teen, _k45: _teen, _k45up: _teen, _kGirls: _teen, _kata: _teen, _kataTeam: _teen,
    _kSmall: AgeGroup('Đến 10 tuổi', maxAge: 10),
  },
  categoryKinds: const {_kumiteTeam: CategoryKind.team7, _kataTeam: CategoryKind.team4},
  categoryGenders: const {_k35: 'Nam', _k40: 'Nam', _k45: 'Nam', _k45up: 'Nam', _kSmall: 'Nam', _kGirls: 'Nữ'},
);

Registration _r(String id, String club, String name, int year, String category, {int? team}) => Registration(
      id: id,
      tournamentId: 't1',
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: 'Nam',
      category: category,
      teamNo: team,
    );

void main() {
  test('the weight classes of a family, and where an entry moves after the weigh-in', () {
    expect(weightFamily(_t, _k40), [_k35, _k40, _k45, _k45up]);
    expect(weightFamily(_t, _kata), isEmpty);
    expect(weighInTarget(_t, _k40, WeighResult.over), _k45);
    expect(weighInTarget(_t, _k40, WeighResult.under), _k35);
    expect(weighInTarget(_t, _k45, WeighResult.over), _k45up);
    expect(weighInTarget(_t, _k45up, WeighResult.over), isNull);
    expect(weighInTarget(_t, _k35, WeighResult.under), isNull);
    expect(weighInTarget(_t, _k40, WeighResult.ok), isNull);
    expect(isWeightCategory(_t, _kSmall), isTrue);
    expect(weightFamily(_t, _kSmall), [_kSmall], reason: 'another age group is another family');
  });

  test('categories short of the organisers rule (3 from 3 units by default), and short teams', () {
    // Kumite đồng đội has three teams from three units, so only its short team is cancelled
    final regs = [
      _r('1', 'a', 'Nguyễn An', 2013, _k35),
      _r('2', 'a', 'Trần Bình', 2013, _k40),
      _r('3', 'b', 'Lê Chi', 2012, _k40),
      for (final (i, n) in ['Một', 'Hai'].indexed) _r('t$i', 'b', 'Đội Kata $n', 2012, _kataTeam, team: 1),
      for (final (i, n) in ['Một', 'Hai', 'Ba'].indexed) _r('k$i', 'a', 'Đội A $n', 2008, _kumiteTeam, team: 1),
      for (final (i, n) in ['Một', 'Hai'].indexed) _r('m$i', 'b', 'Đội B $n', 2008, _kumiteTeam, team: 1),
      for (final (i, n) in ['Một', 'Hai', 'Ba'].indexed) _r('n$i', 'c', 'Đội C $n', 2008, _kumiteTeam, team: 1),
    ];
    final thin = thinCategories(_t, regs);
    expect([for (final c in thin) (c.category, c.reason, c.entries.length)], [
      (_kataTeam, 'Có 1 đội từ 1 đơn vị, cần 3 đội từ 3 đơn vị', 2),
      (_k35, 'Có 1 VĐV từ 1 đơn vị, cần 3 VĐV từ 3 đơn vị', 1),
      (_k40, 'Có 2 VĐV từ 2 đơn vị, cần 3 VĐV từ 3 đơn vị', 2),
      (_kumiteTeam, 'Đội 1 chỉ có 2/3 người', 2),
    ]);
    expect(thin.last.teamNo, 1);
    expect(thin.last.entries.first.clubId, 'b');
    // two full teams are still not enough: the whole category is cancelled
    final two = thinCategories(_t, [
      for (final (i, n) in ['Một', 'Hai', 'Ba'].indexed) _r('x$i', 'a', 'Đội A $n', 2008, _kumiteTeam, team: 1),
      for (final (i, n) in ['Một', 'Hai', 'Ba'].indexed) _r('y$i', 'b', 'Đội B $n', 2008, _kumiteTeam, team: 1),
    ]);
    expect([for (final c in two) (c.reason, c.entries.length, c.teamNo)], [('Có 2 đội từ 2 đơn vị, cần 3 đội từ 3 đơn vị', 6, null)]);
    // three athletes from two units are not enough either; the rule may be lowered per tournament
    final threeOfTwo = [_r('p1', 'a', 'Một', 2013, _k45), _r('p2', 'a', 'Hai', 2013, _k45), _r('p3', 'b', 'Ba', 2013, _k45)];
    expect(thinCategories(_t, threeOfTwo).map((c) => c.category), [_k45]);
    expect(thinCategories(_t.copyWith(minCategoryUnits: 2), threeOfTwo), isEmpty);
  });

  test('an individual category merges where every athlete fits: same age group, nearest weight first', () {
    final regs = [
      _r('1', 'a', 'Nguyễn An', 2013, _k35),
      _r('2', 'b', 'Trần Bình', 2013, _k45),
      _r('3', 'b', 'Nguyễn An', 2013, _k40), // a namesake of another unit
    ];
    final options = mergeOptions(_t, _k35, regs);
    expect([for (final o in options) o.category], [_k40, _k45, _k45up, _kSmall]);
    expect(options.first.sameAge, isTrue);
    expect(options.first.allowed, isTrue);
    // too old for the 10-and-under group
    expect(options.last.allowed, isFalse);
    expect(options.last.unfit.single.fullName, 'Nguyễn An');
    // never another discipline, gender or kind
    expect(options.map((o) => o.category), isNot(anyOf(contains(_kGirls), contains(_kata), contains(_kumiteTeam))));
    // already entered in the target: not allowed there
    final twice = mergeOptions(_t, _k35, [...regs, _r('4', 'a', 'Nguyễn An', 2013, _k40)]);
    expect(twice.firstWhere((o) => o.category == _k40).allowed, isFalse);
    expect(mergeOptions(_t, _kataTeam, regs), isEmpty);
  });

  test('a weigh-in verdict reads back from its row', () {
    final w = WeighIn.fromJson(const {'registration_id': 'r1', 'tournament_id': 't1', 'category': _k40, 'result': 'over', 'weighed_at': '2026-12-20T01:00:00Z'});
    expect((w.result, w.category), (WeighResult.over, _k40));
    expect(w.toJson(), {'registration_id': 'r1', 'tournament_id': 't1', 'category': _k40, 'result': 'over'});
    expect(_r('x', 'a', 'A', 2013, _k40).withCategory(_k45).category, _k45);
  });
}
