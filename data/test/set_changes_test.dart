import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up units and people only.
List<String> _line(String unit, String first, String last, String category, {String team = '', String seed = ''}) =>
    [unit, unit, 'VIE', first, last, 'm', '2013-01-01', category, 'm', team.isEmpty ? '' : 't', team, '11', '16', if (seed.isNotEmpty) ...['', '', '', '', '', '', '', '', '', '', seed]];

void main() {
  const kata = 'Kata cá nhân nam 11-15 tuổi';
  const k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
  const k45 = 'Kumite cá nhân nam 11-15 tuổi 45kg';

  test('added, removed and moved entries, the lines to import and the list', () {
    final before = [
      _line('CLB Mẫu Một', 'An', 'Nguyễn Văn', kata),
      _line('CLB Mẫu Một', 'An', 'Nguyễn Văn', k40),
      _line('CLB Mẫu Hai', 'Bình', 'Trần Văn', k40),
      _line('CLB Mẫu Hai', 'Cường', 'Lê Văn', kata),
    ];
    final now = [
      // a seed given later is no change
      _line('CLB Mẫu Một', 'An', 'Nguyễn Văn', kata, seed: '1'),
      // moved up a class after the weigh-in
      _line('CLB Mẫu Một', 'An', 'Nguyễn Văn', k45),
      _line('CLB Mẫu Hai', 'Bình', 'Trần Văn', k40),
      // a late entry
      _line('CLB Mẫu Hai', 'Dũng', 'Phạm Văn', kata),
    ];
    final c = SetChanges.compare(before, now);
    // by unit, then added, removed, moved
    expect([for (final x in c.changes) (x.kind, x.name)], [
      (SetChangeKind.added, 'Phạm Văn Dũng'),
      (SetChangeKind.removed, 'Lê Văn Cường'),
      (SetChangeKind.moved, 'Nguyễn Văn An'),
    ]);
    expect(c.count(SetChangeKind.added), 1);
    expect(c.count(SetChangeKind.removed), 1);
    expect(c.count(SetChangeKind.moved), 1);
    final moved = c.changes.singleWhere((x) => x.kind == SetChangeKind.moved);
    expect((moved.name, moved.categoryBefore, moved.categoryNow), ('Nguyễn Văn An', k40, k45));
    final removed = c.changes.singleWhere((x) => x.kind == SetChangeKind.removed);
    expect((removed.name, removed.categoryBefore), ('Lê Văn Cường', kata));
    final added = c.changes.singleWhere((x) => x.kind == SetChangeKind.added);
    expect((added.name, added.birthYear, added.categoryNow), ('Phạm Văn Dũng', '2013', kata));
    // SET gets the new lines only: the late entry and the new class of the move
    expect([for (final l in c.csvLines) '${l[4]} ${l[3]}|${l[7]}'], ['Phạm Văn Dũng|$kata', 'Nguyễn Văn An|$k45']);
    final table = c.toTable(tournament: 'Giải mẫu', since: DateTime(2027, 4, 1, 9, 5));
    expect(table.rows, hasLength(3));
    expect(table.subtitle, contains('09:05 ngày 01/04/2027'));
    expect(table.summary, '1 thêm, 1 rút, 1 đổi nội dung.');
  });

  test('the same entries give no change, and a snapshot reads back', () {
    final lines = [_line('CLB Mẫu Một', 'An', 'Nguyễn Văn', kata, team: 'CLB Mẫu Một - Đội 1')];
    expect(SetChanges.compare(lines, [...lines]).isEmpty, isTrue);
    final s = SetExportSnapshot.fromJson({'lines': lines, 'exported_at': '2027-04-01T02:05:00Z'});
    expect(s.lines, lines);
    expect(s.exportedAt.isUtc, isFalse);
  });
}
