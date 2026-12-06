import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, {Size size = const Size(1440, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

Future<void> _openNav(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home page shows the federation name and sidebar links', (tester) async {
    await _pump(tester, FakeRepository());
    expect(find.text('LIÊN ĐOÀN KARATE LÂM ĐỒNG'), findsOneWidget);
    for (final label in ['Trang chủ', 'Tổng quan', 'Hồ sơ', 'Giải đấu', 'Quản trị viên']) {
      expect(find.text(label), findsWidgets);
    }
  });

  testWidgets('overview shows public numbers without a code', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Tổng quan');
    expect(find.text('Tổng hồ sơ'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // 3 athletes
    expect(find.text('Giải vô địch các CLB năm 2027'), findsWidgets);
  });

  testWidgets('profiles need a club code; a valid code shows only that club', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Hồ sơ');
    expect(find.text('Xác nhận câu lạc bộ'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'wrong-code');
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Mã không hợp lệ hoặc đã hết hạn.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, FakeRepository.validCode);
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    expect(find.text('Trần Thị Bình'), findsOneWidget);
    expect(find.text('Lê Văn Cường'), findsNothing); // other club
  });

  testWidgets('search filters profiles ignoring diacritics', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.claimClub(FakeRepository.validCode);
    await _openNav(tester, 'Hồ sơ');
    await tester.enterText(find.byType(TextFormField).first, 'binh');
    await tester.pumpAndSettle();
    expect(find.text('Trần Thị Bình'), findsOneWidget);
    expect(find.text('Nguyễn Văn An'), findsNothing);
  });

  testWidgets('club registers an athlete for a tournament', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo, size: const Size(1440, 2400));
    await state.claimClub(FakeRepository.validCode);
    await _openNav(tester, 'Giải đấu');
    expect(find.text('Đăng ký vận động viên'), findsOneWidget);

    await state.saveRegistration(const Registration(
      tournamentId: 't1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Danh sách đã đăng ký (1 vận động viên)'), findsOneWidget);
    expect(find.text('Thẻ VĐV'), findsOneWidget);
  });

  testWidgets('admin login rejects wrong password and accepts the right one', (tester) async {
    await _pump(tester, FakeRepository(), size: const Size(1440, 2400));
    await _openNav(tester, 'Quản trị viên');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), FakeRepository.adminEmail);
    await tester.enterText(fields.at(1), 'nope');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);

    await tester.enterText(fields.at(1), FakeRepository.adminPassword);
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Không gian quản trị viên'), findsOneWidget);
    expect(find.text('Mã xác nhận câu lạc bộ'), findsOneWidget);
    expect(find.text('Karate Center'), findsWidgets);
  });

  testWidgets('phone width uses a drawer instead of the sidebar', (tester) async {
    await _pump(tester, FakeRepository(), size: const Size(390, 844));
    expect(find.byType(Drawer), findsNothing);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();
    expect(find.text('Tổng hồ sơ'), findsOneWidget);
  });
}
