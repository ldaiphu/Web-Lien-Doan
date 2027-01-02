import 'package:data/data.dart';

import 'fake_repository.dart';

/// 5,000 made-up members over the demo clubs, as when every club has put its list on the site.
FakeRepository manyMembersDemo() {
  final repo = FakeRepository();
  final clubs = {for (final a in repo.athleteList) a.clubId}.toList();
  repo.athleteList.addAll([
    for (var i = 1; i <= 5000; i++)
      Athlete(
        id: 'many$i',
        clubId: clubs[i % clubs.length],
        fullName: 'Võ Sinh Mẫu $i',
        birthYear: 2005 + i % 14,
        gender: i.isEven ? 'Nam' : 'Nữ',
        beltRank: kBeltRanks[i % kBeltRanks.length],
      ),
  ]);
  return repo;
}
