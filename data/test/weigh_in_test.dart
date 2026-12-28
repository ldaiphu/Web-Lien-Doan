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
    expect(w.toJson(), {'registration_id': 'r1', 'tournament_id': 't1', 'category': _k40, 'result': 'over', 'weight_kg': null});
    expect(_r('x', 'a', 'A', 2013, _k40).withCategory(_k45).category, _k45);
    final kg = WeighIn.fromJson(const {'registration_id': 'r1', 'tournament_id': 't1', 'category': _k40, 'result': 'ok', 'weight_kg': 39.8});
    expect(kg.weightKg, 39.8);
  });

  test('a typed weight gives the verdict, with the tournament tolerance', () {
    expect([parseKg('40,3'), parseKg('40.25 kg'), parseKg(' 41 '), parseKg('4'), parseKg('abc'), parseKg('40,333')], [40.3, 40.25, 41, null, null, null]);
    expect([formatKg(40), formatKg(40.3), formatKg(40.25)], ['40', '40,3', '40,25']);
    // "đến 40kg": over above 40, under at or below the 35kg class below it
    expect(verdictFromWeight(_t, _k40, 40), WeighResult.ok);
    expect(verdictFromWeight(_t, _k40, 40.1), WeighResult.over);
    expect(verdictFromWeight(_t, _k40, 35.1), WeighResult.ok);
    expect(verdictFromWeight(_t, _k40, 35), WeighResult.under);
    // the lightest class has nothing below it
    expect(verdictFromWeight(_t, _k35, 20), WeighResult.ok);
    // "trên 45kg": under at or below 45
    expect(verdictFromWeight(_t, _k45up, 45), WeighResult.under);
    expect(verdictFromWeight(_t, _k45up, 60), WeighResult.ok);
    // a tolerance of 0.2 kg lets 40.2 pass, not 40.3
    final lenient = _t.copyWith(weighTolerance: 0.2);
    expect(verdictFromWeight(lenient, _k40, 40.2), WeighResult.ok);
    expect(verdictFromWeight(lenient, _k40, 40.3), WeighResult.over);
    // the tolerance works below too: 34.9 is still in "đến 40kg", 34.8 belongs below
    expect(verdictFromWeight(lenient, _k40, 34.9), WeighResult.ok);
    expect(verdictFromWeight(lenient, _k40, 34.8), WeighResult.under);
  });

  test('women may have their own tolerance', () {
    final t = _t.copyWith(weighTolerance: 0.2, weighToleranceFemale: 0.5);
    expect((t.weighToleranceFor('Nam'), t.weighToleranceFor('Nữ'), t.weighToleranceFor(null)), (0.2, 0.5, 0.2));
    // the athlete's gender, else the category's
    expect(verdictFromWeight(t, _kGirls, 40.5), WeighResult.ok);
    expect(verdictFromWeight(t, _kGirls, 40.6), WeighResult.over);
    expect(verdictFromWeight(t, _k40, 40.5, gender: 'Nam'), WeighResult.over);
    // without their own, women share the men's
    expect(_t.copyWith(weighTolerance: 0.2).weighToleranceFor('Nữ'), 0.2);
    expect(Tournament.fromJson(const {'id': 'x', 'name': 'x', 'start_date': '2027-01-01', 'days': 1, 'categories': [], 'weigh_tolerance_female': 0.5}).weighToleranceFemale, 0.5);
  });

  test('a unit confirmation keeps the signature', () {
    final c = WeighInConfirmation.fromJson(const {
      'tournament_id': 't1',
      'club_id': 'a',
      'signer_name': 'Phan Văn Mẫu',
      'signature_png': 'iVBORw0KGgo=',
      'confirmed_at': '2026-12-20T01:30:00Z',
    });
    expect((c.signerName, c.signature.length, c.confirmedAt!.isUtc), ('Phan Văn Mẫu', 8, false));
    expect(c.toJson(), {'tournament_id': 't1', 'club_id': 'a', 'signer_name': 'Phan Văn Mẫu', 'signature_png': 'iVBORw0KGgo='});
  });
}
