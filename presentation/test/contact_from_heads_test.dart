import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/contact/contact_page.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

const _head = 'head@example.com';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.contactList
    ..clear()
    ..addAll(const [
      // the club left the person and phone empty: its verified Trưởng CLB fills them
      ClubContact(id: 'a', name: 'CLB An', area: 'Phường Xuân Hương - Đà Lạt'),
      // the club typed its own: they win
      ClubContact(id: 'b', name: 'CLB Bình', contactPerson: 'HLV Trực Ban', phone: '0911 222 333'),
    ]);
  for (final (id, club) in [('h1', 'a'), ('h2', 'b')]) {
    repo.headLinks.add(HeadClub(id: id, clubId: club, clubName: club, status: HeadClubStatus.approved, userId: _head));
  }
  repo.profiles['u-$_head'] = const AccountProfile(
    userId: 'u-head',
    fullName: 'Trần Văn Trưởng',
    birthYear: 1980,
    phone: '0905123456',
    status: ProfileStatus.approved,
  );
  return repo;
}

void main() {
  test('the page shows what the club typed, else its Trưởng CLB', () {
    const c = ClubContact(id: 'x', name: 'X');
    final withHead = c.withHead('Trần Văn Trưởng', '0905123456');
    expect(withHead.shownPerson, 'Trần Văn Trưởng');
    expect(withHead.shownPhone, '0905123456');
    expect(withHead.contactPerson, isNull, reason: 'a save keeps the club\'s own fields empty');
    expect(withHead.toParams()['p_phone'], isNull);
    final typed = withHead.copyWith(contactPerson: 'HLV A', phone: '0911');
    expect(typed.shownPerson, 'HLV A');
    expect(typed.shownPhone, '0911');
    expect(typed.headName, 'Trần Văn Trưởng', reason: 'copies keep the head');
  });

  testWidgets('"Liên hệ" fills the person in charge and the phone from the verified Trưởng CLB', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(_repo());
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Liên hệ')));
    await tester.pumpAndSettle();
    expect(find.byType(ClubContactCard), findsNWidgets(2));
    expect(find.text('Phụ trách: Trần Văn Trưởng'), findsOneWidget);
    expect(find.textContaining('0905'), findsOneWidget);
    expect(find.text('Phụ trách: HLV Trực Ban'), findsOneWidget);
    expect(find.text('Phường Xuân Hương - Đà Lạt'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('a club asked for with its commune gets it once approved', () async {
    final repo = FakeRepository();
    repo.users[_head] = (null, null, null);
    repo.linkCommunes['h9'] = 'Phường Lâm Viên - Đà Lạt';
    repo.headLinks.add(const HeadClub(id: 'h9', clubName: 'CLB Mới Toanh', userId: _head));
    repo.users[FakeRepository.masterEmail] = (StaffRole.master, null, null);
    await repo.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await repo.reviewHeadClub('h9', approve: true);
    final club = repo.headLinks.firstWhere((h) => h.id == 'h9').clubId!;
    expect(repo.contactList.firstWhere((c) => c.id == club).area, 'Phường Lâm Viên - Đà Lạt');
  });
}
