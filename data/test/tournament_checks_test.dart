import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:image/image.dart' as img;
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

  test('the weigh-in sheet goes unit by unit, in the order and numbers of the units list', () {
    final sheet = weighInSheet(_t, _regs, unitName: (id) => _units[id]!);
    expect(sheet.title, 'Danh sách cân ký');
    expect(sheet.headingRows, {0, 4});
    expect(sheet.rows[0].single, '1. CLB Mẫu A (3 VĐV)');
    expect([for (final r in sheet.rows.sublist(1, 4)) r[1]], ['Đỗ Em', 'Nguyễn An', 'Nguyễn An']);
    expect(sheet.rows[1], [1, 'Đỗ Em', 2013, _t.categoryLabel(_kNam), 'Đến 40 kg', '', '', '']);
    expect(sheet.rows[4].single, '2. CLB Mẫu B (2 VĐV)');
    // by the tournament's category order within the unit
    expect([for (final r in sheet.rows.sublist(5)) (r[1], r[4])], [('Trần Bình', 'Đến 40 kg'), ('Lê Chi', 'Trên 45 kg')]);
    expect(sheet.summary, 'Tổng cộng: 5 lượt cân của 2 đơn vị.');
    // the order of "Tên các đơn vị tham gia", numbers included, also for one unit
    final ordered = weighInSheet(_t, _regs, unitName: (id) => _units[id]!, unitOrder: const ['b', 'a']);
    expect([for (final i in ordered.headingRows) ordered.rows[i].single], ['1. CLB Mẫu B (2 VĐV)', '2. CLB Mẫu A (3 VĐV)']);
    final one = weighInSheet(_t, _regs, unitName: (id) => _units[id]!, clubId: 'a', unitOrder: const ['b', 'a']);
    expect(one.rows.first.single, '2. CLB Mẫu A (3 VĐV)');
    expect(sheet.signers, ['Đại diện CLB', 'Tổ kiểm tra']);
    // signed the day the sheet is printed
    expect(sheet.placeDate, matches(RegExp(r'^Lâm Đồng, ngày \d{2} tháng \d{2} năm \d{4}$')));
    // one unit only
    expect(weighInSheet(_t, _regs, unitName: (id) => _units[id]!, clubId: 'b').rows.length, 3);
    // the PDF and Word files build
    expect(sheet.toXlsx(), isNotEmpty);
    expect(sheet.toDocx(), isNotEmpty);
  });
  test('the weigh-in sheet carries the verdicts marked on the web, and counts them', () {
    final verdicts = {'Đỗ Em': WeighResult.over, 'Trần Bình': WeighResult.ok, 'Lê Chi': WeighResult.under};
    final sheet = weighInSheet(_t, _regs, unitName: (id) => _units[id]!, verdictOf: (r) => verdicts[r.fullName]);
    expect(sheet.columns[6].title, 'Kết quả cân');
    expect({for (final r in sheet.rows) if (r.length > 1) r[1]: r[6]}, {'Đỗ Em': 'Vượt cân', 'Nguyễn An': '', 'Trần Bình': 'Đạt', 'Lê Chi': 'Thiếu cân'});
    // the actual weight stays for the scales
    expect({for (final r in sheet.rows) if (r.length > 1) r[5]}, {''});
    expect(sheet.summary, 'Tổng cộng: 5 lượt cân của 2 đơn vị. Kết quả cân trên web: 1 đạt, 1 vượt cân, 1 thiếu cân, 2 chưa cân.');
  });

  test('a unit weigh-in sheet prints the weights and the signature of its trưởng đoàn', () {
    final png = img.encodePng(img.Image(width: 200, height: 60, numChannels: 4));
    final confirmation = WeighInConfirmation(
        tournamentId: _t.id!, clubId: 'b', signerName: 'Phan Văn Mẫu', signature: png, confirmedAt: DateTime(2026, 12, 20, 8, 5));
    final sheet = weighInSheet(_t, _regs,
        unitName: (id) => _units[id]!,
        clubId: 'b',
        weightOf: (r) => r.fullName == 'Lê Chi' ? 47.5 : null,
        confirmationOf: (u) => u == 'b' ? confirmation : null);
    expect({for (final r in sheet.rows) if (r.length > 1) r[1]: r[5]}, {'Trần Bình': '', 'Lê Chi': '47,5'});
    expect(sheet.signerNames, ['Phan Văn Mẫu', '']);
    expect(sheet.signerImage(0), png);
    expect(sheet.signerImage(1), isNull);
    expect(sheet.summary, endsWith('Đơn vị đã xác nhận kết quả cân trên web: Phan Văn Mẫu, lúc 08:05 ngày 20/12/2026.'));
    // Word carries the picture with its relationship; the page shows it; the PDF builds
    final files = ZipDecoder().decodeBytes(sheet.toDocx());
    expect(files.findFile('word/media/sig0.png'), isNotNull);
    expect(utf8.decode(files.findFile('word/_rels/document.xml.rels')!.content as List<int>), contains('rIdSig0'));
    expect(utf8.decode(files.findFile('word/document.xml')!.content as List<int>), contains('r:embed="rIdSig0"'));
    expect(sheet.toHtml(), contains('data:image/png;base64,'));
    // the per-unit book keeps each part's signature apart
    final book = ExportTable(title: 'b', columns: const [ExportColumn('')], rows: const [], parts: [sheet, sheet]);
    final bookFiles = ZipDecoder().decodeBytes(book.toDocx());
    expect([bookFiles.findFile('word/media/sigp0s0.png'), bookFiles.findFile('word/media/sigp1s0.png')], everyElement(isNotNull));
    // without a confirmation there is no signature, nor in another unit
    expect(weighInSheet(_t, _regs, unitName: (id) => _units[id]!, clubId: 'a', confirmationOf: (u) => u == 'b' ? confirmation : null).signerNames, isEmpty);
  });
}

