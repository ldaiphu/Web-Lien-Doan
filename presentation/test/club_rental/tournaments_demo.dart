// Made-up tournaments for the try-out, with dates around today: one open for entries, one being
// prepared (entries closed: draws, schedule, weigh-in, scoreboard), one just finished with its medals.
import 'package:data/data.dart';

import '../fake_repository.dart';
import '../preview_schedule.dart' show seedScheduleDemo;
import '../weigh_station_demo.dart' show seedWeighStationDemo;

const kOpenTournament = 't7';
const kDoneTournament = 't8';
const kReadyTournament = 't9';

void addDemoTournaments(FakeRepository repo, {required PaymentAccount account}) {
  final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
  DateTime d(int days) => DateTime(today.year, today.month, today.day + days);
  DateTime endOf(int days) => d(days).add(const Duration(hours: 23, minutes: 59));
  repo.clubList.addAll(const [Club(id: 'c2', name: 'CLB Karate Mẫu Hai'), Club(id: 'c3', name: 'CLB Karate Mẫu Ba')]);

  Tournament make(String id, String name, int starts, int closes, List<String> categories,
          {Map<String, AgeGroup> ages = const {}, Map<String, CategoryKind> kinds = const {}, Map<String, String> genders = const {}, int days = 1, String cover = 'kumite'}) =>
      Tournament(
        id: id,
        name: name,
        startDate: d(starts),
        days: days,
        location: 'Nhà thi đấu Mẫu',
        registrationDeadline: endOf(closes),
        categories: categories,
        categoryAges: ages,
        categoryKinds: kinds,
        categoryGenders: genders,
        drawsInSet: false,
        feeIndividual1: 150000,
        feeIndividual2: 250000,
        feeTeam4: 400000,
        feeTeam7: 500000,
        cardLayout: CardLayout.standard.copyWith(cover: cover),
      );

  // being prepared: 40 categories entered by five clubs
  seedScheduleDemo(repo);
  seedWeighStationDemo(repo, id: kReadyTournament);
  final i = repo.tournamentList.indexWhere((t) => t.id == kReadyTournament), ready = repo.tournamentList[i];
  repo.tournamentList[i] = make(kReadyTournament, 'Giải Karate các lứa tuổi Mẫu', 8, -2, ready.categories,
      ages: ready.categoryAges, kinds: ready.categoryKinds, genders: ready.categoryGenders, days: 2);
  for (final (i, r) in repo.registrationList.indexed.toList()) {
    repo.registrationList[i] = Registration(
      id: r.id,
      tournamentId: r.tournamentId,
      clubId: r.clubId,
      fullName: r.fullName,
      birthYear: r.birthYear,
      gender: r.gender,
      category: r.category,
      teamNo: r.teamNo,
      cardCode: r.cardCode,
      isCoach: r.isCoach,
      createdAt: d(-9).add(Duration(hours: 8, minutes: i % 60)),
    );
  }

  const kids = AgeGroup('7-11 tuổi', minAge: 7, maxAge: 11), teens = AgeGroup('12-17 tuổi', minAge: 12, maxAge: 17);
  const open = {
    'Kata cá nhân nam 7-11 tuổi': kids,
    'Kata cá nhân nữ 7-11 tuổi': kids,
    'Kata cá nhân nam 12-17 tuổi': teens,
    'Kata cá nhân nữ 12-17 tuổi': teens,
    'Kumite cá nhân nam 12-17 tuổi 45kg': teens,
    'Kumite cá nhân nam 12-17 tuổi 55kg': teens,
    'Kumite cá nhân nữ 12-17 tuổi 45kg': teens,
    'Kata đồng đội nam 12-17 tuổi': teens,
  };
  repo.tournamentList.insert(
      0,
      make(kOpenTournament, 'Giải Karate mở rộng Mẫu', 40, 25, open.keys.toList(),
          ages: open, kinds: const {'Kata đồng đội nam 12-17 tuổi': CategoryKind.team4}, genders: const {'Kata đồng đội nam 12-17 tuổi': 'Nam'}, cover: 'kata'));

  var n = 0;
  String enter(String tournament, String club, String name, int age, String gender, String category, int daysAgo) {
    final id = 'dm${++n}';
    repo.registrationList.add(Registration(
      id: id,
      tournamentId: tournament,
      clubId: club,
      athleteId: club != 'c1' ? null : repo.athleteList.where((a) => a.fullName == name).firstOrNull?.id,
      fullName: name,
      birthYear: now.year - age,
      gender: gender,
      category: category,
      cardCode: 'MAU${2000 + n}',
      createdAt: d(-daysAgo).add(const Duration(hours: 9)),
    ));
    return id;
  }

  enter(kOpenTournament, 'c2', 'Nguyễn Văn Ví Dụ', 14, 'Nam', 'Kata cá nhân nam 12-17 tuổi', 1);
  enter(kOpenTournament, 'c2', 'Nguyễn Văn Ví Dụ', 14, 'Nam', 'Kumite cá nhân nam 12-17 tuổi 45kg', 1);
  enter(kOpenTournament, 'c3', 'Trần Thị Ví Dụ', 9, 'Nữ', 'Kata cá nhân nữ 7-11 tuổi', 1);

  // finished three days ago: results stay on show for seven days
  const done = {
    'Kata cá nhân nam 7-11 tuổi': ('Nam', 10, kids),
    'Kata cá nhân nữ 7-11 tuổi': ('Nữ', 10, kids),
    'Kumite cá nhân nam 12-17 tuổi 45kg': ('Nam', 14, teens),
    'Kumite cá nhân nữ 12-17 tuổi 45kg': ('Nữ', 14, teens),
  };
  repo.tournamentList.add(make(kDoneTournament, 'Giải Karate thiếu niên Mẫu', -3, -12, done.keys.toList(),
      ages: {for (final e in done.entries) e.key: e.value.$3}, cover: 'podium'));
  // the units in the order they finished, per category
  const podiums = [
    ['c1', 'c2', 'c3', 'c4'],
    ['c2', 'c1', 'c4', 'c3'],
    ['c1', 'c3', 'c2', 'c4'],
    ['c3', 'c1', 'c2', 'c4'],
  ];
  for (final (c, MapEntry(key: category, value: (gender, age, _))) in done.entries.indexed) {
    final mine = repo.athleteList.where((a) => a.id!.startsWith('v') && a.gender == gender).toList();
    for (var place = 1; place <= 4; place++) {
      final club = podiums[c][place - 1];
      final name = club == 'c1' ? mine[c % mine.length].fullName : '${gender == 'Nam' ? 'Lê Văn' : 'Lê Thị'} Mẫu ${'ABCDEFGHIJKLMNOP'[c * 4 + place - 1]}';
      final id = enter(kDoneTournament, club, name, age, gender, category, 15);
      repo.resultList.add(TournamentResult(
        id: 'dr$c$place',
        tournamentId: kDoneTournament,
        category: category,
        place: place,
        registrationId: id,
        clubId: club,
        fullName: name,
        clubName: repo.clubList.firstWhere((x) => x.id == club).name,
        enteredAt: d(-3).add(Duration(hours: 9 + c, minutes: place)),
      ));
    }
  }

  repo.feeList.add(FeeConfirmation(kind: FeeKind.tournament, eventId: kReadyTournament, clubId: 'c1', confirmedAt: d(-4)));
  for (final id in [kOpenTournament, kReadyTournament, kDoneTournament]) {
    repo.accountList.add(PaymentAccount(tournamentId: id, bankBin: account.bankBin, accountNo: account.accountNo, accountName: account.accountName));
  }
}
