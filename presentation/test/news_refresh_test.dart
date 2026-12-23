import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/head_clubs_admin.dart';
import 'package:presentation/screen/shell/notification_bell.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/state/page_history.dart';

import 'fake_repository.dart';

void main() {
  /// A Trưởng CLB sends a profile from another computer: the office gets a notification.
  void profileArrives(FakeRepository repo) {
    final login = loginToEmail('truong.moi');
    repo.users[login] = (null, null, 'Trần Văn Mẫu');
    repo.positions[login] = MemberPosition.clubHead;
    repo.profiles['u-$login'] =
        const AccountProfile(userId: '', fullName: 'Trần Văn Mẫu', birthYear: 1980, status: ProfileStatus.pending);
    repo.notificationList.insert(0,
        AppNotification(id: 7, createdAt: DateTime(2026, 12, 23, 9), title: 'Hồ sơ Trưởng CLB chờ xác thực', body: 'Trần Văn Mẫu', page: 'admin'));
  }

  Future<(FakeRepository, AppState)> open(WidgetTester tester, {MemoryHistoryBackend? browser}) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    final state = AppState(repo, history: browser);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    return (repo, state);
  }

  testWidgets('a new notification brings its data in without a page reload', (tester) async {
    final (repo, state) = await open(tester);
    state.openAdminTab(kAdminTabHeads);
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ Trưởng CLB chờ xác thực (0)'), findsOneWidget);

    profileArrives(repo);
    await state.checkNews();
    expect(state.loading, isFalse); // in the background
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ Trưởng CLB chờ xác thực (1)'), findsOneWidget);
    expect(state.unreadNotifications, 1);
  });

  testWidgets('a notification opens the admin tab it is about, from any page and from another tab', (tester) async {
    final (repo, state) = await open(tester);
    profileArrives(repo);
    Future<void> tapIt() async {
      await tester.tap(find.byType(NotificationNavItem));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notification:7')));
      await tester.pumpAndSettle();
      expect(state.page, AppPage.admin);
      expect(find.byType(HeadClubsAdmin), findsOneWidget);
      expect(find.text('Hồ sơ Trưởng CLB chờ xác thực (1)'), findsOneWidget);
    }

    await tapIt(); // from Trang chủ
    await tester.tap(find.byKey(const ValueKey('admin-tab:$kAdminTabExams')));
    await tester.pumpAndSettle();
    expect(find.byType(HeadClubsAdmin), findsNothing);
    await tapIt(); // already on the admin page
  });

  testWidgets('the address names the admin tab: a reload stays on it, a sign-out clears it', (tester) async {
    final browser = MemoryHistoryBackend();
    final (repo, state) = await open(tester, browser: browser);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    expect(browser.location, '/quan-tri');
    await tester.tap(find.byKey(const ValueKey('admin-tab:$kAdminTabHeads')));
    await tester.pumpAndSettle();
    expect(browser.location, '/quan-tri/xac-thuc-truong-clb');
    expect(browser.entries.length, 2); // tabs add no entry of their own

    // leaving and coming back finds the tab again
    state.go(AppPage.exams);
    await tester.pumpAndSettle();
    browser.back();
    await tester.pumpAndSettle();
    expect(find.byType(HeadClubsAdmin), findsOneWidget);

    final reloaded = AppState(repo); // the session is restored
    await tester.pumpWidget(LienDoanApp(key: UniqueKey(), state: reloaded, location: Uri.parse('https://karatelamdong.com/quan-tri/xac-thuc-truong-clb')));
    await reloaded.init();
    await tester.pumpAndSettle();
    expect(reloaded.page, AppPage.admin);
    expect(find.byType(HeadClubsAdmin), findsOneWidget);

    await reloaded.signOut();
    expect(reloaded.addressOf(AppPage.admin), '/quan-tri');
    await reloaded.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.byType(HeadClubsAdmin), findsNothing);
  });

  testWidgets('a background reload never brings data back after a sign-out', (tester) async {
    final (_, state) = await open(tester);
    final reload = state.refresh(quiet: true);
    await state.signOut();
    await reload;
    expect(state.athletes, isEmpty);
    expect(state.isStaff, isFalse);
  });

  test('admin notifications know their tab', () {
    AppNotification n(String title, String page) => AppNotification(id: 1, createdAt: DateTime(2026), title: title, page: page);
    expect(adminTabOf(n('Tài khoản câu lạc bộ mới: A', 'admin')), kAdminTabClubs);
    expect(adminTabOf(n('Quyết định thành lập CLB chờ xác nhận', 'admin')), kAdminTabHeads);
    expect(adminTabOf(n('Kết quả', 'exams')), isNull);
  });
}
