import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const chief = TournamentReferee(name: 'Người Mẫu Một', level: RefereeLevel.international, role: TournamentReferee.chief);
  const people = [
    TournamentReferee(name: 'Thư Ký Mẫu', role: TournamentReferee.secretary, mat: 1),
    TournamentReferee(name: 'Người Mẫu Ba', level: RefereeLevel.provincial, mat: 1),
    TournamentReferee(name: 'Người Mẫu Hai', level: RefereeLevel.national, role: TournamentReferee.matChief, mat: 1),
    TournamentReferee(name: 'Người Mẫu Bốn', mat: 2),
    chief,
  ];

  test('the report counts referees by rank and secretaries apart', () {
    expect(
      refereeReportText(people),
      '- Tổng trọng tài: Người Mẫu Một;\n'
      '- Số lượng: 04 trọng tài. Trong đó:\n'
      '+ Trọng tài quốc tế: 01 trọng tài;\n'
      '+ Trọng tài quốc gia: 01 trọng tài;\n'
      '+ Trọng tài tỉnh: 01 trọng tài;\n'
      '+ Trọng tài khác: 01 trọng tài.\n'
      '- Thư ký sàn: 01 người.',
    );
  });

  test('shared out evenly around the heads placed by hand; the chief stays without a mat', () {
    final group = [
      chief.copyWith(mat: () => 2),
      const TournamentReferee(name: 'Trưởng 3', role: TournamentReferee.matChief, mat: 3),
      const TournamentReferee(name: 'Trưởng 1', role: TournamentReferee.matChief, mat: 1),
      const TournamentReferee(name: 'Trưởng ?', role: TournamentReferee.matChief),
      const TournamentReferee(name: 'Phó 2', role: TournamentReferee.matDeputy, mat: 2),
      for (var i = 0; i < 14; i++)
        TournamentReferee(
          name: 'Người $i',
          unit: 'CLB ${i % 5}',
          level: i < 3 ? RefereeLevel.national : RefereeLevel.provincial,
          licence: i.isEven ? 'Kata A, Kumite chính B' : 'Kata B',
        ),
      for (var i = 0; i < 4; i++) TournamentReferee(name: 'Thư ký $i', role: TournamentReferee.secretary),
      for (var i = 0; i < 6; i++) TournamentReferee(name: 'Bảng điểm $i', role: TournamentReferee.scoreboard),
    ];
    final out = spreadReferees(group, 3, byRank: true);
    expect(out, hasLength(group.length));
    expect({for (final p in out) p.name}, {for (final p in group) p.name});
    expect(out.first.role, TournamentReferee.chief);
    expect(out.first.mat, isNull);
    List<int> perMat(bool Function(TournamentReferee) test) => [for (var m = 1; m <= 3; m++) out.where((p) => p.mat == m && test(p)).length];
    int gap(List<int> n) => (n.toList()..sort()).last - (n.toList()..sort()).first;
    expect(perMat((p) => !p.atTable)..sort(), [6, 6, 6]);
    expect(perMat((p) => p.role == TournamentReferee.secretary)..sort(), [1, 1, 2]);
    expect(perMat((p) => p.role == TournamentReferee.scoreboard), [2, 2, 2]);
    expect(perMat((p) => p.role == TournamentReferee.matChief), [1, 1, 1]);
    expect(perMat((p) => p.role == TournamentReferee.matDeputy), [0, 1, 0], reason: 'nobody is promoted');
    int? matOf(String name) => out.firstWhere((p) => p.name == name).mat;
    expect([matOf('Trưởng 1'), matOf('Trưởng 3'), matOf('Trưởng ?'), matOf('Phó 2')], [1, 3, 2, 2]);
    expect(refereeReportText(out), contains('- Tổ bảng điểm: 06 người.'));
    expect(perMat((p) => p.level == RefereeLevel.national), [1, 1, 1]);
    expect(gap(perMat((p) => p.licence.contains('Kumite chính'))), lessThanOrEqualTo(1));
    expect(refereeMatLines(out), hasLength(3));

    expect(spreadReferees(const [chief], 4).single.mat, isNull);
    // fewer people than mats
    expect(spreadReferees(group.sublist(5, 7), 5).map((p) => p.mat).toSet(), hasLength(2));
  });

  test('without ranks only numbers and units count, and the report gives the number alone', () {
    const plain = [
      TournamentReferee(name: 'A', unit: 'X'),
      TournamentReferee(name: 'B', unit: 'X'),
      TournamentReferee(name: 'C', unit: 'Y'),
      TournamentReferee(name: 'D', unit: 'Y'),
    ];
    final out = spreadReferees(plain, 2);
    for (final m in [1, 2]) {
      expect({for (final p in out) if (p.mat == m) p.unit}, {'X', 'Y'});
    }
    expect(refereeReportText(plain), '- Số lượng: 04 trọng tài.');
  });

  test('any mix stays even and loses nobody', () {
    for (var seed = 0; seed < 200; seed++) {
      final r = Random(seed);
      final mats = 1 + r.nextInt(6);
      final group = [
        for (var i = 0; i < r.nextInt(40); i++)
          TournamentReferee(
            name: 'P$i',
            unit: 'U${r.nextInt(6)}',
            level: RefereeLevel.values[r.nextInt(4)],
            licence: r.nextBool() ? 'Kumite chính A' : '',
            role: r.nextInt(5) == 0 ? TournamentReferee.scoreboard : TournamentReferee.judge,
          ),
      ];
      final byRank = seed.isEven;
      final out = spreadReferees(group, mats, byRank: byRank);
      expect(out.map((p) => p.name).toSet(), group.map((p) => p.name).toSet());
      for (final table in [true, false]) {
        final n = [for (var m = 1; m <= mats; m++) out.where((p) => p.mat == m && p.atTable == table).length]..sort();
        expect(n.last - n.first, lessThanOrEqualTo(1), reason: 'seed $seed');
        if (!byRank) continue;
        final main = [for (var m = 1; m <= mats; m++) out.where((p) => p.mat == m && p.atTable == table && p.licence.isNotEmpty).length]..sort();
        expect(main.last - main.first, lessThanOrEqualTo(1), reason: 'seed $seed');
      }
    }
  });

  test('licences are read back from their text', () {
    const text = 'Kata A, Kumite phụ A, Kumite chính B';
    expect(licenceGrades(text), {'Kata': 'A', 'Kumite phụ': 'A', 'Kumite chính': 'B'});
    expect(licenceText(licenceGrades(text)), text);
    expect(licenceGrades(''), isEmpty);
  });

  test('listed with the chief first, then mat by mat', () {
    final names = ([...people]..sort(TournamentReferee.compare)).map((p) => p.name);
    expect(names, ['Người Mẫu Một', 'Người Mẫu Hai', 'Người Mẫu Ba', 'Thư Ký Mẫu', 'Người Mẫu Bốn']);
  });

  test('an entry keeps its fields through json and knows its person', () {
    const r = Referee(id: 'r1', fullName: 'Trần Mẫu', unit: 'CLB Mẫu', level: RefereeLevel.national, licence: 'Kata A');
    final p = TournamentReferee.of(r).copyWith(role: TournamentReferee.matChief, mat: () => 3);
    final back = TournamentReferee.fromJson(p.toJson());
    expect((back.name, back.unit, back.level, back.licence, back.role, back.mat, back.refereeId),
        ('Trần Mẫu', 'CLB Mẫu', RefereeLevel.national, 'Kata A', TournamentReferee.matChief, 3, 'r1'));
    expect(back.isPerson(r), isTrue);
    expect(const TournamentReferee(name: 'tran mau').isPerson(r), isTrue);
    expect(back.copyWith(mat: () => null).mat, isNull);
  });
}
