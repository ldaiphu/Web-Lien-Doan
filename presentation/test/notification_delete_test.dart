import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/shell/notification_bell.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  Future<(FakeRepository, AppState)> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    final now = DateTime(2026, 12, 22, 9);
    repo.notificationList.addAll([
      for (var i = 1; i <= 4; i++)
        AppNotification(id: i, createdAt: now.subtract(Duration(hours: i)), title: 'Thông báo thử $i', page: 'exams'),
    ]);
    repo.readIds.addAll([3, 4]);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn('coach@example.com', FakeRepository.password);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NotificationNavItem));
    await tester.pumpAndSettle();
    return (repo, state);
  }

  Future<void> confirm(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FilledButton, label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('"Xóa thông báo" removes the ticked notifications from this account\'s bell only', (tester) async {
    final (repo, state) = await open(tester);
    expect(find.byKey(const ValueKey('notification:1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('notifications-select')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('notification-pick:1')), findsOneWidget);
    // Nothing ticked yet: the delete button is off.
    expect(tester.widget<FilledButton>(find.descendant(
        of: find.byKey(const ValueKey('notifications-delete')), matching: find.byType(FilledButton))).onPressed, isNull);

    // A tap on a row ticks it instead of opening its page.
    await tester.tap(find.byKey(const ValueKey('notification:2')));
    await tester.pumpAndSettle();
    expect(state.page, isNot(AppPage.exams));
    await tester.tap(find.byKey(const ValueKey('notifications-delete')));
    await tester.pumpAndSettle();
    await confirm(tester, 'Xóa');
    expect(repo.hiddenIds, {2});
    expect(find.byKey(const ValueKey('notification:2')), findsNothing);
    expect(find.byKey(const ValueKey('notification:1')), findsOneWidget);

    // "Chọn thông báo đã đọc" ticks the read ones only.
    await tester.tap(find.byKey(const ValueKey('notifications-pick-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notifications-delete')));
    await tester.pumpAndSettle();
    await confirm(tester, 'Xóa');
    expect(repo.hiddenIds, {2, 3, 4});
    expect(state.notifications.map((n) => n.id), [1]);

    // Reloading keeps them gone.
    await state.loadNotifications();
    expect(state.notifications.map((n) => n.id), [1]);
    expect(repo.notificationList, hasLength(4));
  });

  testWidgets('"Xóa tất cả" clears the bell after a confirmation', (tester) async {
    final (repo, state) = await open(tester);
    await tester.tap(find.byKey(const ValueKey('notifications-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notifications-delete-all')));
    await tester.pumpAndSettle();
    await confirm(tester, 'Xóa tất cả');
    expect(repo.hiddenIds, {1, 2, 3, 4});
    expect(state.notifications, isEmpty);
    expect(state.unreadNotifications, 0);
    expect(find.text('Chưa có thông báo'), findsOneWidget);
    expect(find.byKey(const ValueKey('notifications-select')), findsNothing);
  });
}
