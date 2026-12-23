import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
const _kNam = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _kNu = 'Kumite cá nhân nữ 11-15 tuổi trên 45kg';
const _kata = 'Kata cá nhân nam đến 10 tuổi';
const _kataGirls = 'Kata cá nhân nữ đến 10 tuổi';
const _kataTeam = 'Kata đồng đội nam 11-15 tuổi';
const _kumiteTeam = 'Kumite đồng đội nam';

final _t = Tournament(
  id: 't1',
  name: 'Giải mẫu',
  startDate: DateTime(2026, 12, 20),
  days: 1,
  categories: const [_kNam, _kNu, _kata, _kataGirls, _kataTeam, _kumiteTeam],
  categoryAges: const {
    _kNam: AgeGroup('11-15', minAge: 11, maxAge: 15),
    _kNu: AgeGroup('11-15', minAge: 11, maxAge: 15),
    _kata: AgeGroup('Đến 10 tuổi', maxAge: 10),
    _kataGirls: AgeGroup('Đến 10 tuổi', maxAge: 10),
    _kataTeam: AgeGroup('11-15', minAge: 11, maxAge: 15),
  },
  categoryKinds: const {_kataTeam: CategoryKind.team4, _kumiteTeam: CategoryKind.team7},
  categoryGenders: const {_kNam: 'Nam', _kNu: 'Nữ', _kata: 'Nam', _kataGirls: 'Nữ', _kataTeam: 'Nam', _kumiteTeam: 'Nam'},
  // the organisers' rule here: 3 athletes (teams) from 2 units
  minCategoryEntries: 3,
  minCategoryUnits: 2,
);

Registration _r(String club, String name, int year, String gender, String category,
        {int? team, bool coach = false, String? portrait = 'p.jpg'}) =>
    Registration(
      tournamentId: 't1',
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: gender,
      category: category,
      teamNo: team,
      isCoach: coach,
      portraitPath: portrait,
    );

final _regs = [
  _r('a', 'Nguyễn An', 2013, 'Nam', _kNam),
  _r('b', 'Trần Bình', 2012, 'Nam', _kNam),
  _r('a', 'Nguyễn An', 2013, 'Nam', _kNam), // entered twice
  _r('b', 'Lê Chi', 2012, 'Nữ', _kNu), // alone in the category
  _r('a', 'Phạm Dũng', 2016, 'Nam', _kata, portrait: null),
  _r('a', 'Hồ Giang', 2016, '', _kata, portrait: null),
  _r('a', 'Đỗ Em', 2013, 'Nữ', _kNam), // a girl in a men's category
  for (final n in ['Một', 'Hai', 'Ba']) _r('b', 'Đội Kata $n', 2012, 'Nam', _kataTeam, team: 1),
  // three teams, one of them short
  for (final n in ['Một', 'Hai']) _r('b', 'Đội Kumite $n', 2008, 'Nam', _kumiteTeam, team: 1),
  for (final n in ['Ba', 'Bốn', 'Năm']) _r('a', 'Đội Kumite $n', 2008, 'Nam', _kumiteTeam, team: 1),
  for (final n in ['Sáu', 'Bảy', 'Tám']) _r('a', 'Đội Kumite $n', 2008, 'Nam', _kumiteTeam, team: 2),
  _r('a', 'Huấn Luyện Viên', 1990, 'Nam', 'Huấn luyện viên', coach: true, portrait: null),
];

const _units = {'a': 'CLB Mẫu A', 'b': 'CLB Mẫu B'};

void main() {
  test('the checks before closing name what to fix, in order', () {
    final checks = tournamentChecks(_t, _regs, unitName: (id) => _units[id]!, signedUnits: {'a'}, paidUnits: {});
    final byKey = {for (final c in checks) c.key: c.lines};
    expect([for (final c in checks) c.key], ['single', 'short-team', 'duplicate', 'unfit', 'no-gender', 'no-portrait', 'unsigned', 'unpaid', 'empty']);
    // in the tournament's order: Kata before Kumite
    expect(byKey['single'], [
      '${_t.categoryLabel(_kata)} · 2 VĐV, 1 đơn vị (Phạm Dũng (2016) · CLB Mẫu A; Hồ Giang (2016) · CLB Mẫu A)',
      '${_t.categoryLabel(_kataTeam)} · 1 đội, 1 đơn vị (CLB Mẫu B Đội 1)',
      '${_t.categoryLabel(_kNu)} · 1 VĐV, 1 đơn vị (Lê Chi (2012) · CLB Mẫu B)',
    ]);
    expect(checks.first.title, 'Nội dung chưa đủ 3 VĐV từ 2 đơn vị (đồng đội: 3 đội từ 2 đơn vị)');
    expect(byKey['short-team'], ['${_t.categoryLabel(_kumiteTeam)} · CLB Mẫu B · Đội 1: 2/3 người']);
    expect(byKey['duplicate'], ['Nguyễn An (2013) · CLB Mẫu A · ${_t.categoryLabel(_kNam)}']);
    expect(byKey['unfit'], ['Đỗ Em (2013) · CLB Mẫu A · Nữ · ${_t.categoryLabel(_kNam)}']);
    expect(byKey['no-gender'], ['Hồ Giang (2016) · CLB Mẫu A']);
    expect(byKey['no-portrait'], ['Phạm Dũng (2016) · CLB Mẫu A', 'Hồ Giang (2016) · CLB Mẫu A']);
    expect(byKey['unsigned'], ['CLB Mẫu B']);
    expect(byKey['unpaid'], ['CLB Mẫu A', 'CLB Mẫu B']);
    expect(byKey['empty'], [_t.categoryLabel(_kataGirls)]);
    expect(checks.last.warn, isFalse);

    // fees not shown: no fee check; a clean tournament gives nothing
    expect(tournamentChecks(_t, _regs, unitName: (id) => _units[id]!).map((c) => c.key), isNot(contains('unpaid')));
    expect(tournamentChecks(_t, const [], unitName: (id) => id).map((c) => c.key), ['empty']);
  });

  test('team minimums: Kumite men 3, Kumite women 2, Kata 3', () {
    expect(teamMinimum('Kumite đồng đội nam', CategoryKind.team7), 3);
    expect(teamMinimum('Kumite đồng đội nữ', CategoryKind.team4), 2);
    expect(teamMinimum('Kata đồng đội nam', CategoryKind.team4), 3);
    expect(teamMinimum('Kata đồng đội nữ', CategoryKind.team4), 3);
  });

  test('the weigh-in sheet lists the Kumite weight categories with their athletes', () {
    final sheet = weighInSheet(_t, _regs, unitName: (id) => _units[id]!);
    expect(sheet.title, 'Danh sách cân ký');
    expect(sheet.headingRows, {0, 5});
    expect(sheet.rows[0].single, '${_t.categoryLabel(_kNam)} · Đến 40 kg (4 VĐV)');
    expect([for (final r in sheet.rows.sublist(1, 5)) (r[1], r[3])], [
      ('Đỗ Em', 'CLB Mẫu A'),
      ('Nguyễn An', 'CLB Mẫu A'),
      ('Nguyễn An', 'CLB Mẫu A'),
      ('Trần Bình', 'CLB Mẫu B'),
    ]);
    expect(sheet.rows[1], [1, 'Đỗ Em', 2013, 'CLB Mẫu A', 'Đến 40 kg', '', '', '']);
    expect(sheet.rows[5].single, '${_t.categoryLabel(_kNu)} · Trên 45 kg (1 VĐV)');
    expect(sheet.rows[6][1], 'Lê Chi');
    expect(sheet.summary, 'Tổng cộng: 5 lượt cân, 2 hạng cân.');
    expect(sheet.signers, ['Trọng tài cân', 'Thư ký giải']);
    // one unit only
    expect(weighInSheet(_t, _regs, unitName: (id) => _units[id]!, clubId: 'b').rows.length, 4);
    // the PDF and Word files build
    expect(sheet.toXlsx(), isNotEmpty);
    expect(sheet.toDocx(), isNotEmpty);
  });
}
