import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/tournaments/certificate_print.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _kumite40 = 'Kumite cá nhân nam từ 11-15 tuổi 40kg';
const _kataBoys = 'Kata cá nhân nam từ 11-15 tuổi';
const _kumiteTeam = 'Kumite đồng đội nam từ 11-15 tuổi';
const _kataGirls = 'Kata cá nhân nữ từ 11-15 tuổi';
const _kataTeam = 'Kata đồng đội nam từ 11-15 tuổi';
const _kumite45 = 'Kumite cá nhân nam từ 11-15 tuổi 45kg';

Future<AppState> _signedIn() async {
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  final state = AppState(repo);
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  return state;
}

void main() {
  test('the results sheet: categories in the order results came in, four places each, a team member per row', () async {
    final state = await _signedIn();
    final table = tournamentResultsExport(state, state.tournamentById('t1')!);

    final lines = [
      for (final (i, r) in table.rows.indexed)
        table.headingAt(i) ?? '${r[0]} | ${r[1]} | ${r[2]}',
    ];
    expect(lines, [
      '1. $_kumite40',
      'Huy chương vàng | Tạ Văn Mười Một | CLB Karate Mẫu Ba',
      'Huy chương bạc | Nguyễn Văn Một | Quang Trung Karate',
      'Huy chương đồng |  | ',
      'Huy chương đồng |  | ',
      '2. $_kataBoys',
      'Huy chương vàng | Nguyễn Văn Một | Quang Trung Karate',
      'Huy chương bạc | Bùi Văn Tám | Karate Center',
      'Huy chương đồng | Lý Văn Mười Hai | CLB Karate Mẫu Ba',
      'Huy chương đồng | Hồ Văn Mười Ba | CLB Karate Mẫu Ba',
      '3. $_kumiteTeam',
      'Huy chương vàng | Đỗ Văn Sáu | Quang Trung Karate',
      'Huy chương vàng | Lê Văn Ba | Quang Trung Karate',
      'Huy chương vàng | Võ Văn Năm | Quang Trung Karate',
      'Huy chương bạc | Hồ Văn Mười Ba | CLB Karate Mẫu Ba',
      'Huy chương bạc | Lý Văn Mười Hai | CLB Karate Mẫu Ba',
      'Huy chương bạc | Tạ Văn Mười Một | CLB Karate Mẫu Ba',
      'Huy chương đồng | Bùi Văn Tám | Karate Center',
      'Huy chương đồng | Hoàng Văn Bảy | Karate Center',
      'Huy chương đồng | Mai Văn Chín | Karate Center',
      'Huy chương đồng |  | ',
      '4. $_kataGirls',
      'Huy chương vàng | Trần Thị Hai | Quang Trung Karate',
      'Huy chương bạc | Đinh Thị Mười | Karate Center',
      'Huy chương đồng |  | ',
      'Huy chương đồng |  | ',
      '5. $_kataTeam',
      'Huy chương vàng | Bùi Văn Tám | Karate Center',
      'Huy chương vàng | Hoàng Văn Bảy | Karate Center',
      'Huy chương vàng | Mai Văn Chín | Karate Center',
      'Huy chương bạc | Lê Văn Ba | Quang Trung Karate',
      'Huy chương bạc | Nguyễn Văn Một | Quang Trung Karate',
      'Huy chương bạc | Phạm Văn Bốn | Quang Trung Karate',
      'Huy chương đồng | Hồ Văn Mười Ba | CLB Karate Mẫu Ba',
      'Huy chương đồng | Lý Văn Mười Hai | CLB Karate Mẫu Ba',
      'Huy chương đồng | Tạ Văn Mười Một | CLB Karate Mẫu Ba',
      'Huy chương đồng |  | ',
      // entries but no results yet: last
      '6. $_kumite45',
      'Huy chương vàng |  | ',
      'Huy chương bạc |  | ',
      'Huy chương đồng |  | ',
      'Huy chương đồng |  | ',
    ]);

    // a team's medal and unit print once over its members; individual rows and the empty bronze
    // places never merge, nor does a heading
    final medal = [for (var r = 0; r < table.rows.length; r++) table.spanAt(r, 0)];
    expect(medal.sublist(0, 11), everyElement(1));
    expect(medal.sublist(11, 21), [3, 0, 0, 3, 0, 0, 3, 0, 0, 1]);
    expect([for (var r = 11; r < 21; r++) table.spanAt(r, 2)], [3, 0, 0, 3, 0, 0, 3, 0, 0, 1]);
    expect([for (var r = 11; r < 21; r++) table.spanAt(r, 1)], everyElement(1));
    expect(table.summary, '6 nội dung thi đấu, 1 nội dung đã nhập đủ 4 thành tích.');

    // every format writes the headings across the table
    expect(table.toHtml(), contains('<td class="hr" colspan="3">3. $_kumiteTeam</td>'));
    expect(table.toXlsx(), isNotEmpty);
    expect(table.toDocx(), isNotEmpty);
  });

  test("one unit's results sheet: only its medals, only the categories it won one in", () async {
    final state = await _signedIn();
    final table = tournamentResultsExport(state, state.tournamentById('t1')!, clubId: 'c3');
    final lines = [
      for (final (i, r) in table.rows.indexed)
        table.headingAt(i) ?? '${r[0]} | ${r[1]} | ${r[2]}',
    ];
    expect(table.title, 'Kết quả thi đấu – CLB Karate Mẫu Ba');
    expect(lines.first, '1. $_kumite40');
    expect(lines, isNot(contains('Huy chương đồng |  | ')));
    expect(lines.where((l) => l.contains(' | ')).every((l) => l.endsWith('CLB Karate Mẫu Ba')), isTrue);
    expect(lines.any((l) => l.contains(_kataGirls) || l.contains(_kumite45)), isFalse);
  });

  test('a category keeps its place when a result is fixed or added later; the print run follows the sheet', () async {
    final state = await _signedIn();
    final t = state.tournamentById('t1')!;

    // the first category gets its bronze much later, and its gold is changed to someone else
    final gold = state.resultsOf('t1').firstWhere((r) => r.category == _kumite40 && r.place == 1);
    await state.saveResult(
      TournamentResult(tournamentId: 't1', category: _kumite40, place: 1, registrationId: 'r11', clubId: 'c2', fullName: 'Hoàng Văn Bảy'),
      id: gold.id,
    );
    await state.saveResult(
      const TournamentResult(tournamentId: 't1', category: _kumite40, place: 3, registrationId: 'r20', clubId: 'c3', fullName: 'Tạ Văn Mười Một'),
    );
    // a category entered last goes to the bottom of those with results
    await state.saveResult(
      const TournamentResult(tournamentId: 't1', category: _kumite45, place: 1, registrationId: 'r5', clubId: 'c1', fullName: 'Phạm Văn Bốn'),
    );
    expect(resultCategoryOrder(state, t), [_kumite40, _kataBoys, _kumiteTeam, _kataGirls, _kataTeam, _kumite45]);

    // "In lên phôi" prints in the same order, place by place
    final printed = [for (final e in certificatePrintEntries(state, t)) e.result.category];
    expect(printed.toSet().toList(), [_kumite40, _kataBoys, _kumiteTeam, _kataGirls, _kataTeam, _kumite45]);
    expect([for (final e in certificatePrintEntries(state, t)) if (e.result.category == _kumite40) e.result.place], [1, 2, 3]);
  });
}
