import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_todo.dart' show kAdminTabClubs, kAdminTabHeads;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/club_progress.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, {String login = FakeRepository.masterEmail, String? tab}) async {
  tester.view.physicalSize = const Size(1440, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(login, FakeRepository.password);
  state.go(AppPage.admin);
  if (tab != null) state.pickAdminTab(tab);
  await tester.pumpAndSettle();
  return state;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

AccountProfile _profile(String name, ProfileStatus status) =>
    AccountProfile(userId: '', fullName: name, birthYear: 1980, phone: '0900000000', status: status);

void main() {
  testWidgets('club accounts come ten a page, and a search goes back to the first', (tester) async {
    final repo = FakeRepository();
    for (var i = 10; i < 35; i++) {
      final email = loginToEmail('hlv$i');
      repo.users[email] = (null, 'c1', 'Huấn luyện $i');
      repo.positions[email] = MemberPosition.coach;
    }
    await _pump(tester, repo, tab: kAdminTabClubs);
    await _tap(tester, _key('clubs-view:accounts'));
    Finder rows() => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('account-row:'));
    expect(rows(), findsNWidgets(10));
    await _tap(tester, _key('club-accounts-page:2'));
    await tester.enterText(find.widgetWithText(TextField, 'Tìm tên, tên đăng nhập, câu lạc bộ'), 'huấn luyện 12');
    await tester.pumpAndSettle();
    expect(rows(), findsOneWidget);
    expect(_key('account-row:u-${loginToEmail('hlv12')}'), findsOneWidget);
  });

  testWidgets('profiles waiting for review come five a page, with a search', (tester) async {
    final repo = FakeRepository();
    for (var i = 10; i < 17; i++) {
      final email = loginToEmail('truong$i');
      repo.users[email] = (null, null, 'Trưởng Mẫu $i');
      repo.positions[email] = MemberPosition.clubHead;
      repo.profiles['u-$email'] = _profile('Trưởng Mẫu $i', ProfileStatus.pending);
    }
    await _pump(tester, repo, tab: kAdminTabHeads);
    Finder approve() =>
        find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('profile-approve:'));
    expect(approve(), findsNWidgets(5));
    await tester.enterText(_key('review-profiles-search'), 'truong mau 16');
    await tester.pumpAndSettle();
    expect(approve(), findsOneWidget);
  });

  testWidgets('a role changes only once confirmed, and a refusal puts the old one back', (tester) async {
    final repo = FakeRepository();
    final email = loginToEmail('ketoan');
    repo.users[email] = (StaffRole.accountant, null, null);
    await _pump(tester, repo, tab: 'Tài khoản quản trị');
    Finder field() => find.byWidgetPredicate((w) => w is DropdownButton<StaffRole> && w.value == StaffRole.accountant);

    Future<void> pick() async {
      await _tap(tester, field());
      await _tap(tester, find.text(StaffRole.board.label).last);
    }

    await pick();
    expect(find.textContaining('Từ: ${StaffRole.accountant.label}'), findsOneWidget);
    expect(find.textContaining(StaffRole.board.description), findsWidgets);
    await _tap(tester, find.text('Hủy').last);
    expect(repo.users[email]!.$1, StaffRole.accountant);
    expect(field(), findsOneWidget);

    await pick();
    await _tap(tester, find.widgetWithText(FilledButton, 'Đổi vai trò').evaluate().isEmpty
        ? find.text('Đổi vai trò')
        : find.widgetWithText(FilledButton, 'Đổi vai trò'));
    expect(repo.users[email]!.$1, StaffRole.board);
  });

  testWidgets('a new password comes in a message ready for Zalo', (tester) async {
    final repo = FakeRepository()..addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    await _pump(tester, repo, tab: kAdminTabClubs);
    await _tap(tester, _key('clubs-view:accounts'));
    await _tap(tester, _key('account-menu:u-${loginToEmail('truong.clb')}'));
    await _tap(tester, find.text('Đặt lại mật khẩu'));
    await _tap(tester, find.text('Đặt mật khẩu'));
    final password = repo.resets['u-${loginToEmail('truong.clb')}']!;
    expect(_key('head-message-dialog'), findsOneWidget);
    expect(find.textContaining('Tên đăng nhập: truong.clb\nMật khẩu: $password'), findsOneWidget);
    // shown once: a tap outside keeps it
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(_key('head-message-dialog'), findsOneWidget);
  });

  test('the progress of each club, the least far first', () async {
    final repo = FakeRepository();
    repo.clubList
      ..clear()
      ..addAll(const [Club(id: 'c1', name: 'CLB Một'), Club(id: 'c2', name: 'CLB Hai'), Club(id: 'c3', name: 'CLB Ba')]);
    repo.athleteList
      ..clear()
      ..add(const Athlete(id: 'a1', clubId: 'c1', fullName: 'Võ Sinh', birthYear: 2012));
    repo
      ..addClubHead('mot', 'c1', 'Trưởng Một')
      ..addClubHead('hai', 'c2', 'Trưởng Hai');
    for (final (login, name) in [('mot', 'Trưởng Một'), ('hai', 'Trưởng Hai')]) {
      repo.profiles['u-${loginToEmail(login)}'] = _profile(name, ProfileStatus.approved);
    }
    for (final (login, status) in [('cho', ProfileStatus.pending), ('tra', ProfileStatus.rejected), ('moi', ProfileStatus.approved)]) {
      final email = loginToEmail(login);
      repo.users[email] = (null, null, 'Trưởng $login');
      repo.positions[email] = MemberPosition.clubHead;
      repo.profiles['u-$email'] = _profile('Trưởng $login', status);
    }
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final got = {for (final p in clubProgress(state)) p.title: p};
    expect({for (final e in got.entries) e.key: e.value.stage}, {
      'CLB Ba': ClubStage.notRegistered,
      'Trưởng tra': ClubStage.noProfile,
      'Trưởng cho': ClubStage.waiting,
      'Trưởng moi': ClubStage.noClub,
      'CLB Hai': ClubStage.noMembers,
      'CLB Một': ClubStage.done,
    });
    expect(got.keys.first, 'CLB Ba');
    expect(got.keys.last, 'CLB Một');
    expect(got['CLB Một']!.students, 1);
    final file = clubProgressExport([got['CLB Một']!, got['CLB Ba']!, got['Trưởng cho']!]);
    expect(file.rows[0], [1, 'CLB Một', 'Trưởng Một', '0900000000', 'Hồ sơ đã xác thực', 'Đã có hồ sơ võ sinh', 'Đã nhập võ sinh']);
    expect(file.rows[1].sublist(4), ['Chưa có tài khoản', 'Chưa có hồ sơ võ sinh', 'Chưa đăng ký']);
    expect(file.rows[2].sublist(1, 5), ['Chưa có câu lạc bộ', 'Trưởng cho', '0900000000', 'Hồ sơ chờ xác thực']);
    // nothing to ask those who wait for the federation, or who are done
    expect(got['Trưởng cho']!.message, isNull);
    expect(got['CLB Một']!.message, isNull);
    expect(got['CLB Hai']!.message, contains('chưa có võ sinh'));
    state.dispose();
  });

  testWidgets('the office follows the progress and writes to a club; only masters send notices', (tester) async {
    final repo = FakeRepository()..addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    await _pump(tester, repo, login: 'ketoan', tab: kAdminTabClubs);
    expect(_key('clubs-notice'), findsNothing);
    expect(_key('admin-tab:Nhật ký'), findsNothing);
    await _tap(tester, _key('clubs-view:progress'));
    expect(_key('progress-export'), findsOneWidget);
    await _tap(tester, _key('progress-message:club:c2'));
    expect(_key('head-message-dialog'), findsOneWidget);
  });

  testWidgets('a notice reaches only the clubs ticked, and the log says who sent it', (tester) async {
    final repo = FakeRepository()..addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    final state = await _pump(tester, repo, tab: kAdminTabClubs);
    await _tap(tester, _key('clubs-notice'));
    await tester.enterText(_key('notice-title'), 'Nghỉ Tết');
    await tester.enterText(_key('notice-body'), 'Văn phòng nghỉ một tuần.');
    await _tap(tester, _key('notice-target:some'));
    await _tap(tester, _key('notice-send'));
    expect(find.text('Chọn ít nhất một câu lạc bộ.'), findsOneWidget);
    await _tap(tester, _key('notice-club:c1'));
    await _tap(tester, _key('notice-send'));
    expect(_key('notice-dialog'), findsNothing);
    expect(repo.noticeClubs.values, ['c1']);

    state.pickAdminTab('Nhật ký');
    await tester.pumpAndSettle();
    expect(find.text('Gửi thông báo: Nghỉ Tết'), findsOneWidget);

    await state.signOut();
    await state.signIn('truong.clb', FakeRepository.password);
    expect(state.notifications.map((n) => n.title), contains('Nghỉ Tết'));
    await tester.pumpAndSettle();
  });
}
