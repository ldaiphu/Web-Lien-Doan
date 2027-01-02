import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

BeltExamEntry _entry(int i, String level, {int year = 2015}) =>
    BeltExamEntry(id: 'n$i', examId: 'e1', clubId: 'c1', fullName: 'Mẫu $i', birthYear: year, targetBelt: level);

void main() {
  final entries = [
    for (var i = 0; i < 20; i++) _entry(i, 'Đai vàng', year: 2010 + i % 9),
    for (var i = 20; i < 27; i++) _entry(i, 'Đai cam'),
    _entry(27, 'Đai đỏ'),
  ];

  test('groups keep one level, are even, close in age and numbered through', () {
    final g = ExamGrouping.divide([...entries]..shuffle(), size: 6, mats: 2);
    expect([for (final x in g.groups) (x.level, x.seats.length, x.mat)], [
      ('Đai vàng', 5, 1), ('Đai vàng', 5, 2), ('Đai vàng', 5, 1), ('Đai vàng', 5, 2), //
      ('Đai cam', 4, 1), ('Đai cam', 3, 2), ('Đai đỏ', 1, 1),
    ]);
    expect([for (final x in g.groups) for (final s in x.seats) s.number], [for (var n = 1; n <= 28; n++) n]);
    final years = [
      for (final x in g.groups.take(4)) for (final s in x.seats) entries.firstWhere((e) => e.id == s.entryId).birthYear,
    ];
    expect(years, [...years]..sort((a, b) => b.compareTo(a)));
    expect(g.after(1)!.no, 3);
    expect(g.after(7), isNull);
  });

  test('late and withdrawn candidates leave the others where they are', () {
    final g = ExamGrouping.divide(entries);
    final gone = g.groups.first.seats.first.entryId;
    final late = [_entry(50, 'Đai vàng'), _entry(51, 'Đai xanh lá')];
    final after = g.synced([for (final e in entries) if (e.id != gone) e, ...late]);
    expect(after.groupOf(gone), isNull);
    expect((after.groupOf('n50')!.no, after.numberOf('n50')), (1, 29));
    expect((after.groupOf('n51')!.no, after.groupOf('n51')!.level), (8, 'Đai xanh lá'));
    for (final e in entries) {
      if (e.id != gone) expect((after.groupOf(e.id)!.no, after.numberOf(e.id)), (g.groupOf(e.id)!.no, g.numberOf(e.id)));
    }
  });

  test('moving by hand, and saving', () {
    final g = ExamGrouping.divide(entries, mats: 2);
    final id = g.groups.first.seats.first.entryId;
    final m = g.moved(id, 2);
    expect((m.groupOf(id)!.no, m.numberOf(id)), (2, 1));
    expect(m.groups.first.seats, hasLength(4));
    final s = g.shifted(2, up: true);
    expect(s.groups.first.seats.first.entryId, g.groups[1].seats.first.entryId);
    expect([for (final x in s.groups) x.no], [1, 2, 3, 4, 5, 6, 7]);
    expect(g.shifted(1, up: true).groupOf(id)!.no, 1);
    expect(g.onMat(1, 2).groups.first.mat, 2);
    expect(ExamGrouping.fromJson(jsonDecode(jsonEncode(m.toJson()))).toJson(), m.toJson());
    expect(ExamGrouping.fromJson(null).isEmpty, isTrue);
  });

  test('the screen gives away neither the honours nor who did not pass', () {
    ExamScreenPerson p(String n, ExamResult r) => ExamScreenPerson(name: n, birthYear: 2015, level: 'Đai vàng', photo: 'x.jpg', result: r);
    final people = [p('A', ExamResult.top), p('B', ExamResult.failed), p('C', ExamResult.pending), p('D', ExamResult.runnerUp)];
    final f = ExamScreenFrame.ofGroup(exam: 'Kỳ thi', heading: 'Nhóm 1', people: people);
    expect([for (final x in f.people) (x.name, x.result)], [('A', ExamResult.passed), ('D', ExamResult.passed)]);
    final sent = jsonEncode(f.toJson());
    expect(sent, isNot(contains('"top"')));
    expect(sent, isNot(contains('runner_up')));
    expect(ExamScreenFrame.fromJson(jsonDecode(sent) as Map<String, dynamic>).people, hasLength(2));
    expect(ExamScreenFrame.ofGroup(exam: '', heading: '', people: people, showFailed: true).people, hasLength(3));
  });
}
