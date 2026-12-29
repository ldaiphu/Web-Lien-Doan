import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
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

  testWidgets('full birth dates are saved, added to a profile that only had the year, and shown in the form', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.adminClubId = 'c1';
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-import-open')));
    await tester.pumpAndSettle();
    debugPickFile = () async => _filled(state, [
          ['Lâm Văn Mẫu', '15/03/2013', 'Nam'],
          ['Đinh Thị Mẫu', 2011, 'Nữ'],
          ['NGUYEN VAN AN', '20/11/2010', 'Nam'],
        ]);
    addTearDown(() => debugPickFile = null);
    await tester.tap(find.byKey(const ValueKey('member-import-pick')));
    await tester.pumpAndSettle();
    expect(find.text('Bổ sung ngày sinh cho hồ sơ đang có.'), findsOneWidget);
    expect(find.textContaining('Sinh 15/03/2013'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-import-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã lưu 2 hồ sơ, bổ sung 1 ngày sinh'), findsOneWidget);
    Athlete who(String name) => repo.athleteList.firstWhere((a) => a.fullName == name);
    expect((who('Lâm Văn Mẫu').birthYear, who('Lâm Văn Mẫu').birthDate), (2013, DateTime(2013, 3, 15)));
    expect((who('Đinh Thị Mẫu').birthYear, who('Đinh Thị Mẫu').birthDate), (2011, null));
    expect(who('Nguyễn Văn An').birthDate, DateTime(2010, 11, 20));

    showDialog<void>(
      context: tester.element(find.byKey(const ValueKey('member-import-open'))),
      builder: (_) => AthleteFormDialog(athlete: who('Lâm Văn Mẫu')),
    );
    await tester.pumpAndSettle();
    final field = find.widgetWithText(AppTextField, 'Năm sinh *');
    expect(find.descendant(of: field, matching: find.text('15/03/2013')), findsOneWidget);
    await tester.enterText(field, '16/04/2012');
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect((who('Lâm Văn Mẫu').birthYear, who('Lâm Văn Mẫu').birthDate), (2012, DateTime(2012, 4, 16)));
  });

  testWidgets('portraits of the file are shown, can be left out, and are saved with new and existing profiles', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.adminClubId = 'c1';
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-import-open')));
    await tester.pumpAndSettle();

    // the QR pictures of an exported list stand in for photos: one per row, in the last column
    final bytes = ExportTable(
      title: 'Danh sách',
      columns: [for (final c in ['Họ và tên', 'Năm sinh', 'Giới tính']) ExportColumn(c)],
      rows: [
        ['Lâm Văn Mẫu', 2013, 'Nam'],
        ['Đinh Thị Mẫu', 2011, 'Nữ'],
        ['Nguyễn Văn An', 2010, 'Nam'],
      ],
      qrLinks: ['a', 'b', 'c'],
      qrTitle: 'Ảnh chân dung',
    ).toXlsx();
    debugPickFile = () async => PickedFile(bytes, 'co anh.xlsx', kXlsxMime);
    addTearDown(() => debugPickFile = null);
    await tester.tap(find.byKey(const ValueKey('member-import-pick')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Có 3 ảnh chân dung'), findsOneWidget);
    expect(find.textContaining('1 đã có hồ sơ (bổ sung ảnh, ngày sinh cho 1 người)'), findsOneWidget);
    expect(find.text('Lưu 2 hồ sơ, bổ sung 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('member-import-picture-toggle:7')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Có 2 ảnh chân dung'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('member-import-save')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã lưu 2 hồ sơ, 2 ảnh chân dung'), findsOneWidget);
    String? portrait(String name) => repo.athleteList.firstWhere((a) => a.fullName == name).portraitPath;
    expect(portrait('Lâm Văn Mẫu'), isNotNull);
    expect(portrait('Đinh Thị Mẫu'), isNull, reason: 'left out by the master');
    expect(portrait('Nguyễn Văn An'), isNotNull);
    expect(repo.athleteList.where((a) => a.fullName == 'Nguyễn Văn An'), hasLength(1));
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
