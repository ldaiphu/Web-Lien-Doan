import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';

// Made-up tournament, unit and people only.
const _kata = 'Kata cá nhân nam';
const _kumite = 'Kumite cá nhân nam 35kg';
const _team = 'Kumite đồng đội nam';
const _senior = 'Kata cá nhân nam trên 15';

FakeRepository _repo({bool head = true}) {
  final repo = FakeRepository();
  if (head) repo.positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
  final now = DateTime.now();
  repo.tournamentList
    ..clear()
    ..add(Tournament(
      id: 'tl',
      name: 'Giải Karate mở rộng mẫu',
      startDate: now.add(const Duration(days: 20)),
      days: 1,
      categories: const [_kata, _kumite, _team, _senior],
      categoryAges: const {
        _kata: AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
        _kumite: AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
        _team: AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
        _senior: AgeGroup('Trên 15', minAge: 16),
      },
      categoryKinds: const {_team: CategoryKind.team7},
      registrationDeadline: now.add(const Duration(days: 5)),
    ));
  repo.athleteList.add(const Athlete(id: 'lead', clubId: 'c1', fullName: 'Trần Văn Đoàn', birthYear: 1985, phone: '0123 456 789'));
  Registration r(String id, String name, int year, String category, {int? team, bool coach = false, String? athleteId, String gender = 'Nam'}) =>
      Registration(
        id: id,
        tournamentId: 'tl',
        clubId: 'c1',
        athleteId: athleteId,
        fullName: name,
        birthYear: year,
        gender: gender,
        category: category,
        teamNo: team,
        isCoach: coach,
      );
  repo.registrationList.addAll([
    r('s1', 'Võ Sinh Bốn', 2009, _senior),
    r('k2', 'Võ Sinh Hai', 2013, _kata),
    r('k1', 'Võ Sinh Một', 2014, _kata),
    r('k3', 'Võ Sinh Mai', 2013, _kata, gender: 'Nữ'),
    r('m1', 'Võ Sinh Một', 2014, _kumite),
    r('t1', 'Võ Sinh Một', 2014, _team, team: 1),
    r('t2', 'Võ Sinh Hai', 2013, _team, team: 1),
    r('t3', 'Võ Sinh Ba', 2012, _team, team: 2),
    r('o1', 'Trần Văn Đoàn', 1985, 'Trưởng đoàn', coach: true, athleteId: 'lead'),
  ]);
  return repo;
}

/// A signature on white paper, as a phone would photograph it.
Uint8List _signature() {
  final page = img.Image(width: 400, height: 200)..clear(img.ColorRgb8(240, 238, 232));
  for (var x = 80; x < 320; x++) {
    img.fillCircle(page, x: x, y: 100 + (x % 40) - 20, radius: 2, color: img.ColorRgb8(15, 30, 120));
  }
  return signatureFromPicture(Uint8List.fromList(img.encodeJpg(page)))!;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  state.go(AppPage.tournaments);
  await tester.pumpAndSettle();
  final tab = find.byKey(const ValueKey('reg-tab:signed'));
  await tester.ensureVisible(tab);
  await tester.tap(tab);
  await tester.pumpAndSettle();
  return state;
}

Future<void> _open(WidgetTester tester) async {
  final open = find.byKey(const ValueKey('entry-list-open'));
  await tester.ensureVisible(open);
  await tester.tap(open);
  await tester.pumpAndSettle();
}

void main() {
  test('the group heading names the group and its ages', () {
    expect(entryGroupHeading(const AgeGroup('Nhóm 2', minAge: 11, maxAge: 15)), 'Nhóm 2: từ 11 đến 15 tuổi');
    expect(entryGroupHeading(const AgeGroup('11-15', minAge: 11, maxAge: 15)), 'Từ 11 đến 15 tuổi');
    expect(entryGroupHeading(const AgeGroup('Trên 15', minAge: 16)), 'Trên 15: từ 16 tuổi trở lên');
    expect(entryGroupHeading(const AgeGroup('Đến 10 tuổi', maxAge: 10)), 'Đến 10 tuổi');
  });

  testWidgets('the list follows the entries: by age group, Kata before Kumite, a team numbered once over its members',
      (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    final l = tournamentEntryList(state, state.tournamentById('tl')!, 'c1');
    // the men's list, then the women's, each by age group
    expect([for (final x in l.sections) x.title], ['DANH SÁCH NAM', 'DANH SÁCH NỮ']);
    expect([for (final g in l.sections.first.groups) g.heading], ['Nhóm 2: từ 11 đến 15 tuổi', 'Trên 15: từ 16 tuổi trở lên']);
    expect([for (final r in l.sections.last.groups.single.rows) '${r.category}: ${r.people.single.name}'], ['$_kata: Võ Sinh Mai']);
    expect([for (final r in l.sections.first.groups.first.rows) '${r.category}: ${r.people.map((p) => p.name).join(', ')}'], [
      '$_kata: Võ Sinh Hai',
      '$_kata: Võ Sinh Một',
      '$_kumite: Võ Sinh Một',
      '$_team 1: Võ Sinh Một, Võ Sinh Hai',
      '$_team 2: Võ Sinh Ba',
    ]);
    expect((l.leaderName, l.leaderPhone, l.signerTitle), ('Trần Văn Đoàn', '0123 456 789', 'TRƯỞNG CÂU LẠC BỘ'));
    expect((l.entries, l.athletes, l.men, l.women), (7, 5, 4, 1));
    expect(l.totalLine, 'Tổng cộng: 5 vận động viên (4 nam, 1 nữ).');
  });

  testWidgets('the Trưởng CLB puts their signature on the list and sends it as the signed list', (tester) async {
    final repo = _repo();
    repo.signatures['u-${FakeRepository.coachEmail}'] = _signature();
    await _pump(tester, repo);
    await _open(tester);
    final toggle = find.byKey(const ValueKey('entry-list-toggle'));
    expect(toggle, findsOneWidget);
    // without the signature it is not sent
    await tester.tap(find.byKey(const ValueKey('entry-list-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('để gửi bản có chữ ký điện tử'), findsOneWidget);
    expect(repo.documentList.where((d) => d.kind == DocumentKind.tournamentList), isEmpty);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('entry-list-send')));
    await tester.pumpAndSettle();
    final sent = repo.documentList.last;
    expect(sent.kind, DocumentKind.tournamentList);
    expect(sent.tournamentId, 'tl');
    expect(sent.title, startsWith('Danh sách đăng ký thi đấu (bản tự tạo, chữ ký điện tử, 5 VĐV)'));
  });

  testWidgets('an HLV downloads the list to sign by hand: no signature and no sending from here', (tester) async {
    await _pump(tester, _repo(head: false));
    await _open(tester);
    expect(find.byKey(const ValueKey('entry-list-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('entry-list-send')), findsNothing);
    expect(find.byKey(const ValueKey('entry-list-download-pdf')), findsOneWidget);
  });
}
