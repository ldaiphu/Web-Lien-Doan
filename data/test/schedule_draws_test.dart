import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up category names in the style SET prints them; no athlete is read or written.
const _kata = 'Kata cá nhân nam';
const _kumite35 = 'Kumite cá nhân nam lứa tuổi 8-12 tuổi hạng cân 35kg';
const _kumite40 = 'Kumite cá nhân nam lứa tuổi 8-12 tuổi hạng cân 40kg';
const _team = 'Kumite đồng đội nam';

DrawPageText _page(String title, {String? second}) => DrawPageText(width: 842, height: 595, items: [
      (text: 'Referees:', x: 500, y: 40, size: 8),
      (text: 'Tatami', x: 715, y: 575, size: 7),
      (text: 'Pool', x: 760, y: 575, size: 7),
      // the title, sometimes split into runs on one baseline
      if (second == null) (text: title, x: 25, y: 572, size: 11) else ...[
        (text: title, x: 25, y: 572, size: 11),
        (text: second, x: 200, y: 572.3, size: 11),
      ],
      (text: 'GIẢI MẪU, VIE', x: 25, y: 563, size: 6),
      (text: 'Final', x: 420, y: 440, size: 9),
    ]);

void main() {
  test('the category name at the top of a SET sheet', () {
    expect(drawPageTitle(_page(_kata)), _kata);
    expect(drawPageTitle(_page('Kumite cá nhân nam lứa tuổi', second: '8-12 tuổi hạng cân 35kg')), 'Kumite cá nhân nam lứa tuổi 8-12 tuổi hạng cân 35kg');
    expect(drawPageTitle(const DrawPageText(width: 842, height: 595, items: [(text: 'x', x: 1, y: 10, size: 9)])), isNull);
  });

  test('a sheet finds its category: same words, SET\'s cleaned name, or nearly all words', () {
    final t = Tournament(
      id: 't1',
      name: 'Giải mẫu',
      startDate: DateTime(2027, 1, 1),
      days: 1,
      categories: const [_kata, _kumite35, _kumite40, _team, 'Kumite cá nhân nữ lứa tuổi 8-12 tuổi hạng cân 35kg'],
    );
    expect(matchDrawTitle(t, 'KATA CÁ NHÂN NAM'), _kata, reason: 'case');
    expect(matchDrawTitle(t, 'Kumite ca nhan nam lua tuoi  8-12 tuoi hang can 35kg'), _kumite35, reason: 'accents and spaces');
    expect(matchDrawTitle(t, 'Kumite đồng đội nam - Đội'), _team, reason: 'nearly all its words');
    expect(matchDrawTitle(t, 'Kumite cá nhân lứa tuổi 8-12 tuổi hạng cân 35kg'), isNull, reason: 'men and women fit as well: not guessed');
    expect(matchDrawTitle(t, 'Kata đồng đội nữ'), isNull);
  });

  test('pages go to their mats in the order of the schedule; pools stay together', () {
    const timeline = [
      [
        ScheduledCategory(category: _kumite35, mat: 1, entries: 8, bouts: 11, start: 480, end: 530),
        ScheduledCategory(category: _kata, mat: 1, entries: 8, bouts: 11, start: 535, end: 580),
      ],
      [ScheduledCategory(category: _kumite40, mat: 2, entries: 20, bouts: 27, start: 480, end: 600)],
    ];
    // SET's order: by name; the 40kg category has two pools
    final categoryOf = [_kata, _kumite35, _kumite40, _kumite40, null, _team];
    final sheets = drawSheets(timeline, categoryOf);
    expect([for (final p in sheets[0]) (p.page, p.order, p.start)], [(1, 1, 480), (0, 2, 535)]);
    expect([for (final p in sheets[1]) p.page], [2, 3]);
    expect(unplacedDrawPages(timeline, categoryOf), [4, 5], reason: 'unknown, and on no mat');
    final zip = zipFiles({'a.pdf': sheets.isEmpty ? throw StateError('') : Uint8List.fromList([1, 2, 3])});
    expect(zip.take(2), [0x50, 0x4b], reason: 'a ZIP');
  });
}
