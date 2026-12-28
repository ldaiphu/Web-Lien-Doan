import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/tournament_overview.dart';
import 'package:presentation/screen/admin/weigh_in_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

// Made-up units and people only.
const _k35 = 'Kumite cá nhân nam 11-15 tuổi 35kg';
const _k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _g40 = 'Kumite cá nhân nữ 11-15 tuổi 40kg';
const _teen = AgeGroup('11-15', minAge: 11, maxAge: 15);

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.tournamentList.add(Tournament(
    id: 'ts',
    name: 'Giải SET mẫu',
    startDate: DateTime(2099, 5, 1),
    days: 1,
    categories: const [_k35, _k40, _g40],
    categoryAges: const {_k35: _teen, _k40: _teen, _g40: _teen},
    categoryGenders: const {_k35: 'Nam', _k40: 'Nam', _g40: 'Nữ'},
  ));
  Registration r(String id, String club, String name, String category, {String gender = 'Nam'}) => Registration(
        id: id, tournamentId: 'ts', clubId: club, fullName: name, birthYear: 2086, gender: gender, category: category);
  repo.registrationList.addAll([
    r('a', 'c1', 'Nguyễn Văn An', _k40),
    r('b', 'c2', 'Trần Văn Bình', _k40),
    r('c', 'c1', 'Lê Văn Cường', _k35),
    r('d', 'c2', 'Phạm Thị Dung', _g40, gender: 'Nữ'),
  ]);
  return repo;
}

Future<AppState> _open(WidgetTester tester, FakeRepository repo, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

void main() {
  for (final size in const [Size(1440, 1800), Size(390, 1600)]) {
    testWidgets('changes since the last SET export at ${size.width.toInt()} px', (tester) async {
      final repo = _repo();
      final state = await _open(tester, repo, size);
      final t = state.tournamentById('ts')!;
      showTournamentExportsDialog(tester.element(find.byType(Scaffold).first), t);
      await tester.pumpAndSettle();

      // nothing exported yet
      await tester.ensureVisible(find.byKey(const ValueKey('set-changes-open')));
      await tester.tap(find.byKey(const ValueKey('set-changes-open')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('set-changes-none-yet')), findsOneWidget);
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
      await tester.pumpAndSettle();

      // the whole athletes file goes to SET: the site keeps it
      await tester.tap(find.byKey(const ValueKey('set-export:athletes')));
      await tester.pumpAndSettle();
      expect(repo.setExportList['ts']!.lines, hasLength(4));
      expect(find.textContaining('Web đã ghi nhận lần xuất này'), findsOneWidget);

      // after the weigh-in: An moves up, Cường withdraws, a late entry comes in
      repo.registrationList
        ..removeWhere((r) => r.id == 'c')
        ..add(Registration(id: 'e', tournamentId: 'ts', clubId: 'c2', fullName: 'Vũ Văn Em', birthYear: 2086, gender: 'Nam', category: _k35));
      final i = repo.registrationList.indexWhere((r) => r.id == 'a');
      repo.registrationList[i] = Registration(
          id: 'a', tournamentId: 'ts', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2086, gender: 'Nam', category: _k35);
      await state.refresh();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('set-changes-open')));
      await tester.tap(find.byKey(const ValueKey('set-changes-open')));
      await tester.pumpAndSettle();
      expect(find.text('1 thêm · 1 rút · 1 đổi nội dung'), findsOneWidget);
      expect(find.byKey(const ValueKey('set-change:2')), findsOneWidget);
      expect(find.text('Tải CSV bổ sung (2 dòng)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('set-changes-csv')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('set-changes-csv-done')), findsOneWidget);

      // SET brought up to date: the next list starts here
      await tester.tap(find.byKey(const ValueKey('set-changes-mark')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppButton, 'Đã cập nhật xong').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('set-changes-dialog')), findsNothing);
      expect(SetChanges.compare(repo.setExportList['ts']!.lines,
              SetEntryExport.of(state.tournamentById('ts')!, state.registrations, unitName: (u) => state.unitName('ts', u)).rows)
          .isEmpty, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('women get their own weigh-in tolerance', (tester) async {
    final repo = _repo();
    final state = await _open(tester, repo, const Size(1280, 1800));
    showWeighInDialog(tester.element(find.byType(Scaffold).first), state.tournamentById('ts')!);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weigh-tolerance:0.2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weigh-tolerance-female:0.5')));
    await tester.pumpAndSettle();
    final t = state.tournamentById('ts')!;
    expect((t.weighTolerance, t.weighToleranceFemale), (0.2, 0.5));
    expect(repo.tournamentList.firstWhere((x) => x.id == 'ts').weighToleranceFemale, 0.5);
    await tester.tap(find.byKey(const ValueKey('weigh-tolerance-female:same')));
    await tester.pumpAndSettle();
    expect(state.tournamentById('ts')!.weighToleranceFemale, isNull);
    expect(tester.takeException(), isNull);
  });
}
