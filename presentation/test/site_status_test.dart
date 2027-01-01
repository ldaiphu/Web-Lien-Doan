import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Future<AppState> _admin(WidgetTester tester, FakeRepository repo, String email, {Size size = const Size(1440, 2400)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(email, FakeRepository.password);
  state.go(AppPage.admin);
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('"Tình trạng web" shows masters the build and the storage used, on a phone too', (tester) async {
    final repo = FakeRepository()..storageBytes = 90 * 1024 * 1024 * 1024;
    await _admin(tester, repo, FakeRepository.masterEmail, size: const Size(390, 2400));
    expect(find.byKey(const ValueKey('site-status')), findsOneWidget);
    expect(find.textContaining('bản chạy thử trên máy'), findsOneWidget);
    expect(find.textContaining('90,0 GB / 100 GB (90 %)'), findsOneWidget);
    // near the plan's limit it says what to do
    expect(find.textContaining('Sắp hết dung lượng'), findsOneWidget);
  });

  testWidgets('without the backend function the storage line stays hidden', (tester) async {
    final repo = FakeRepository()..storageBytes = null;
    await _admin(tester, repo, FakeRepository.masterEmail);
    expect(find.byKey(const ValueKey('site-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('site-status-storage')), findsNothing);
  });

  testWidgets('other staff do not see "Tình trạng web"', (tester) async {
    final repo = FakeRepository();
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    await _admin(tester, repo, loginToEmail('ketoan'));
    expect(find.byKey(const ValueKey('site-status')), findsNothing);
  });
}
