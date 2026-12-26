import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

/// The template as a club would fill it in.
PickedFile _filled(AppState state, List<List<Object?>> rows) {
  final t = memberImportTemplate(state, 'c1');
  final bytes = ExportTable(issuer: t.issuer, title: t.title, subtitle: t.subtitle, columns: t.columns, rows: rows).toXlsx();
  return PickedFile(bytes, 'danh sach.xlsx', kXlsxMime);
}

void main() {
  testWidgets('a master imports members from Excel: new rows are saved, the others are shown and left out', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.adminClubId = 'c1';
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    final before = repo.athleteList.where((a) => a.clubId == 'c1').length;

    await tester.tap(find.byKey(const ValueKey('member-import-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-import-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-import-save')), findsNothing, reason: 'nothing to save before a file is read');

    debugPickFile = () async => _filled(state, [
          ['Lâm Văn Mẫu', 2013, 'Nam', '', 'vàng', '', '', '', '', '912345678'],
          ['Đinh Thị Mẫu', 2011, 'nu', 'Trợ giảng', 'Đai cam'],
          ['NGUYEN VAN AN', 2010, 'Nam'],
          ['Tạ Văn Mẫu', ''],
        ]);
    addTearDown(() => debugPickFile = null);
    await tester.tap(find.byKey(const ValueKey('member-import-pick')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đọc được 4 dòng: 2 hồ sơ mới, 1 đã có hồ sơ (bỏ qua), 1 dòng cần sửa'), findsOneWidget);
    expect(find.text('Đã có hồ sơ'), findsOneWidget);
    expect(find.text('Thiếu năm sinh.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('member-import-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-import-dialog')), findsNothing);
    expect(find.textContaining('Đã lưu 2 hồ sơ'), findsOneWidget);
    final mine = repo.athleteList.where((a) => a.clubId == 'c1').toList();
    expect(mine, hasLength(before + 2));
    final lam = mine.firstWhere((a) => a.fullName == 'Lâm Văn Mẫu');
    expect((lam.birthYear, lam.gender, lam.beltRank, lam.phone, lam.position), (2013, 'Nam', 'Đai vàng', '0912345678', MemberPosition.student));
    final dinh = mine.firstWhere((a) => a.fullName == 'Đinh Thị Mẫu');
    expect((dinh.gender, dinh.position, dinh.beltRank), ('Nữ', MemberPosition.assistant, 'Đai cam'));
  });

  testWidgets('only a master who picked a club has the import button', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    expect(find.text('Thêm hồ sơ'), findsWidgets);
    expect(find.byKey(const ValueKey('member-import-open')), findsNothing);
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.adminClubId = null;
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-import-open')), findsNothing);
    state.adminClubId = 'c1';
    state.go(AppPage.home);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-import-open')), findsOneWidget);
    expect(find.widgetWithText(AppOutlineButton, 'Nhập từ Excel'), findsOneWidget);
  });
}
