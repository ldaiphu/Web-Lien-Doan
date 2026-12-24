import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

void main() {
  test('the athlete list goes unit by unit, Kata then Kumite, individual then team; individual rows keep their category, a team prints once', () async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải mẫu Karate mở rộng 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      location: 'Nhà thi đấu mẫu',
      // typed in no particular order, as a real tournament had them
      categories: const ['Kumite đồng đội nam từ 11-15 tuổi', 'Kumite cá nhân nam từ 11-15 tuổi 40kg', 'Kata đồng đội nam từ 11-15 tuổi', 'Kata cá nhân nam từ 11-15 tuổi'],
      categoryKinds: const {'Kata đồng đội nam từ 11-15 tuổi': CategoryKind.team4, 'Kumite đồng đội nam từ 11-15 tuổi': CategoryKind.team7},
      feeIndividual1: 200000,
      feeIndividual2: 100000,
      feeTeam4: 400000,
      feeTeam7: 600000,
    );
    var n = 0;
    Registration reg(String club, String name, String category, {int? team}) => Registration(
          id: 'r${++n}',
          tournamentId: 't1',
          clubId: club,
          fullName: name,
          birthYear: 2012,
          gender: 'Nam',
          category: category,
          teamNo: team,
          createdAt: DateTime(2099, 1, 1, 0, n),
        );
    const kata = 'Kata cá nhân nam từ 11-15 tuổi';
    const kumite = 'Kumite cá nhân nam từ 11-15 tuổi 40kg';
    const kataTeam = 'Kata đồng đội nam từ 11-15 tuổi';
    const kumiteTeam = 'Kumite đồng đội nam từ 11-15 tuổi';
    repo.registrationList.addAll([
      reg('c1', 'Nguyễn Văn Một', kumite),
      reg('c1', 'Nguyễn Văn Một', kata),
      reg('c1', 'Trần Văn Hai', kata),
      reg('c1', 'Lê Văn Ba', kumiteTeam, team: 1),
      reg('c1', 'Võ Văn Năm', kumiteTeam, team: 1),
      reg('c1', 'Đỗ Văn Sáu', kumiteTeam, team: 1),
      reg('c1', 'Lê Văn Ba', kataTeam, team: 1),
      reg('c1', 'Phạm Văn Bốn', kataTeam, team: 1),
      reg('c1', 'Nguyễn Văn Một', kataTeam, team: 1),
      reg('c1', 'Võ Văn Năm', kataTeam, team: 2),
      reg('c1', 'Đỗ Văn Sáu', kataTeam, team: 2),
      reg('c1', 'Trần Văn Hai', kataTeam, team: 2),
      reg('c1', 'Phạm Văn Bốn', kumite),
      reg('c2', 'Hoàng Văn Bảy', kumite),
      reg('c2', 'Hoàng Văn Bảy', kataTeam, team: 1),
      reg('c2', 'Bùi Văn Tám', kataTeam, team: 1),
      reg('c2', 'Mai Văn Chín', kataTeam, team: 1),
    ]);
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final table = tournamentExport(state, state.tournamentById('t1')!);
    // columns: STT, name, year, gender, unit, category, team, fee
    expect([for (final r in table.rows) '${r[4]} | ${r[5]} | ${r[6]} | ${r[1]} | ${r[7]}'], [
      'Karate Center | $kataTeam | Đội 1 | Hoàng Văn Bảy | 400000',
      'Karate Center | $kataTeam | Đội 1 | Bùi Văn Tám | 0',
      'Karate Center | $kataTeam | Đội 1 | Mai Văn Chín | 0',
      'Karate Center | $kumite |  | Hoàng Văn Bảy | 200000',
      'Quang Trung Karate | $kata |  | Nguyễn Văn Một | 100000',
      'Quang Trung Karate | $kata |  | Trần Văn Hai | 200000',
      // members in the order they were entered: the team fee heads the team
      'Quang Trung Karate | $kataTeam | Đội 1 | Lê Văn Ba | 400000',
      'Quang Trung Karate | $kataTeam | Đội 1 | Phạm Văn Bốn | 0',
      'Quang Trung Karate | $kataTeam | Đội 1 | Nguyễn Văn Một | 0',
      'Quang Trung Karate | $kataTeam | Đội 2 | Võ Văn Năm | 400000',
      'Quang Trung Karate | $kataTeam | Đội 2 | Đỗ Văn Sáu | 0',
      'Quang Trung Karate | $kataTeam | Đội 2 | Trần Văn Hai | 0',
      'Quang Trung Karate | $kumite |  | Nguyễn Văn Một | 200000',
      'Quang Trung Karate | $kumite |  | Phạm Văn Bốn | 200000',
      'Quang Trung Karate | $kumiteTeam | Đội 1 | Lê Văn Ba | 600000',
      'Quang Trung Karate | $kumiteTeam | Đội 1 | Võ Văn Năm | 0',
      'Quang Trung Karate | $kumiteTeam | Đội 1 | Đỗ Văn Sáu | 0',
    ]);
    // a team prints its category and number once over its members; individual rows never merge
    expect([for (var r = 0; r < 17; r++) table.spanAt(r, 5)], [3, 0, 0, 1, 1, 1, 3, 0, 0, 3, 0, 0, 1, 1, 3, 0, 0]);
    expect([for (var r = 0; r < 17; r++) table.spanAt(r, 6)], [3, 0, 0, 1, 1, 1, 3, 0, 0, 3, 0, 0, 1, 1, 3, 0, 0]);
    // 5 individual entries and 4 teams of three: a team counts once
    expect(table.summary, contains('9 nội dung thi đấu (mỗi đội tính 1, trong đó 4 đội)'));
  });
}
