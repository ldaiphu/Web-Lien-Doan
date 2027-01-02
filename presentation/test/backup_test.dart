import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/local_store.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('masters download a backup of every table, and "Việc cần xử lý" reminds them after 7 days', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = DateTime(2099, 1, 10, 9, 30);
    writeLocal('karatelamdong.lastBackup', '');
    final repo = FakeRepository()..backupFailures.add('entry_seeds');
    final state = AppState(repo, clock: () => now);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();

    // never backed up on this computer: the reminder opens "Xuất dữ liệu"
    expect(find.byKey(const ValueKey('admin-todo:backup')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('admin-todo-open:backup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-panel')), findsOneWidget);
    expect(find.text('Máy này chưa sao lưu lần nào.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('backup-download')));
    await tester.pumpAndSettle();
    final summary = tester.widget<Text>(find.byKey(const ValueKey('backup-summary'))).data!;
    expect(summary, contains('Đã tải bản sao lưu: ${kBackupTables.length - 1} bảng'));
    expect(find.byKey(const ValueKey('backup-failed')), findsOneWidget); // the table it could not read is named
    expect(state.lastBackup, now);
    expect(find.byKey(const ValueKey('admin-todo:backup')), findsNothing);

    // a week later the reminder is back, with the days counted
    now = now.add(const Duration(days: 8));
    state.markBackedUp(state.lastBackup!); // repaint
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('admin-todo:backup')), findsOneWidget);
    expect(find.textContaining('ngày chưa sao lưu dữ liệu trên máy này'), findsOneWidget);
    expect(find.textContaining('(8 ngày trước)'), findsOneWidget);

    // other staff neither back up nor get the reminder
    await state.signOut();
    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    expect(state.canBackup, isFalse);
    expect(find.byKey(const ValueKey('admin-todo:backup')), findsNothing);
    expect(find.byKey(const ValueKey('backup-panel')), findsNothing);
  });
}
