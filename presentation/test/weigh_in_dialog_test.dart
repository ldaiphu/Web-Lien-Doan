import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/weigh_in_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

// Made-up units and people only.
const _k35 = 'Kumite cá nhân nam 11-15 tuổi 35kg';
const _k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _k45 = 'Kumite cá nhân nam 11-15 tuổi 45kg';
const _team = 'Kumite đồng đội nam';
const _teen = AgeGroup('11-15', minAge: 11, maxAge: 15);

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.tournamentList.add(Tournament(
    id: 'tw',
    name: 'Giải cân ký mẫu',
    startDate: DateTime(2099, 5, 1),
    days: 1,
    categories: const [_k35, _k40, _k45, _team],
    categoryAges: const {_k35: _teen, _k40: _teen, _k45: _teen},
    categoryGenders: const {_k35: 'Nam', _k40: 'Nam', _k45: 'Nam', _team: 'Nam'},
    categoryKinds: const {_team: CategoryKind.team7},
  ));
  Registration r(String id, String club, String name, String category, {int? team}) => Registration(
        id: id,
        tournamentId: 'tw',
        clubId: club,
        fullName: name,
        birthYear: 2086,
        gender: 'Nam',
        category: category,
        teamNo: team,
      );
  repo.registrationList.addAll([
    r('a', 'c1', 'Nguyễn Văn An', _k40),
    r('b', 'c2', 'Trần Văn Bình', _k40),
    r('c', 'c1', 'Lê Văn Cường', _k35),
    r('d', 'c2', 'Võ Văn Dũng', _k45),
    for (final (i, n) in ['Một', 'Hai'].indexed) r('t$i', 'c1', 'Đội Viên $n', _team, team: 1),
    for (final (i, n) in ['Ba', 'Bốn', 'Năm'].indexed) r('u$i', 'c2', 'Đội Viên $n', _team, team: 1),
  ]);
  return repo;
}

Future<void> _confirm(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(AppButton, label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('weigh-in: mark off the weight, move up a class or cancel the entry', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();

    showWeighInDialog(tester.element(find.byType(Scaffold).first), state.tournamentById('tw')!);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weigh-in-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('weigh-row:t0')), findsNothing, reason: 'teams are not weighed');

    await tester.tap(find.byKey(const ValueKey('weigh:a:over')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weigh:c:ok')));
    await tester.pumpAndSettle();
    expect([for (final w in repo.weighInList) (w.registrationId, w.result)], [('a', WeighResult.over), ('c', WeighResult.ok)]);
    // tapping the chosen verdict again clears it
    await tester.tap(find.byKey(const ValueKey('weigh:c:ok')));
    await tester.pumpAndSettle();
    expect(repo.weighInList.map((w) => w.registrationId), ['a']);

    await tester.tap(find.byKey(const ValueKey('weigh-filter:wrong')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weigh-row:a')), findsOneWidget);
    expect(find.byKey(const ValueKey('weigh-row:b')), findsNothing);

    // over the weight: up to 45kg; the verdict goes with the old class
    await tester.tap(find.byKey(const ValueKey('weigh-move:a')));
    await tester.pumpAndSettle();
    await _confirm(tester, 'Chuyển');
    expect(repo.registrationList.firstWhere((r) => r.id == 'a').category, _k45);
    expect(repo.weighInList, isEmpty);

    // under the weight, and the organisers allow no change: the entry is cancelled
    await tester.tap(find.byKey(const ValueKey('weigh-filter:all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weigh:b:under')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weigh-cancel:b')));
    await tester.pumpAndSettle();
    await _confirm(tester, 'Hủy nội dung');
    expect(repo.registrationList.any((r) => r.id == 'b'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('categories short of athletes: merge an individual one, cancel a team', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();

    showThinCategoriesDialog(tester.element(find.byType(Scaffold).first), state.tournamentById('tw')!);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('thin-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('thin:$_k35')), findsOneWidget);
    expect(find.byKey(const ValueKey('thin:$_k45')), findsOneWidget);
    // two teams only: the whole category is cancelled
    expect(find.byKey(const ValueKey('thin:$_team')), findsOneWidget);

    // the 35kg athlete merges into the nearest class of his age group: 40kg
    await tester.tap(find.byKey(const ValueKey('thin-merge:$_k35')));
    await tester.pumpAndSettle();
    await _confirm(tester, 'Gộp');
    expect(repo.registrationList.firstWhere((r) => r.id == 'c').category, _k40);
    expect(find.byKey(const ValueKey('thin:$_k35')), findsNothing);

    final cancel = find.byKey(const ValueKey('thin-cancel:$_team'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    await _confirm(tester, 'Hủy nội dung');
    expect(repo.registrationList.where((r) => r.category == _team), isEmpty);
    expect(find.byKey(const ValueKey('thin:$_team')), findsNothing);

    // the organisers lower the rule to 1 athlete from 1 unit: nothing is short any more
    await tester.tap(find.byKey(const ValueKey('thin-min-entries')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('thin-min-units')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.pumpAndSettle();
    final saved = repo.tournamentList.firstWhere((x) => x.id == 'tw');
    expect((saved.minCategoryEntries, saved.minCategoryUnits), (1, 1));
    expect(state.tournamentById('tw')!.minCategoryUnits, 1);
    expect(find.byKey(const ValueKey('thin:$_k45')), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the signer filled in for a unit: the trưởng đoàn, else another official, else nobody', (tester) async {
    final repo = _repo();
    repo.registrationList.addAll(const [
      Registration(id: 'hlv', tournamentId: 'tw', clubId: 'c1', fullName: 'Đỗ Văn Mẫu', birthYear: 2060, gender: 'Nam', category: 'Huấn luyện viên', isCoach: true),
      Registration(id: 'lead2', tournamentId: 'tw', clubId: 'c1', fullName: 'Phan Văn Mẫu', birthYear: 2060, gender: 'Nam', category: 'Trưởng đoàn', isCoach: true),
      Registration(id: 'hlv2', tournamentId: 'tw', clubId: 'c2', fullName: 'Lê Thị Mẫu', birthYear: 2060, gender: 'Nữ', category: 'Huấn luyện viên', isCoach: true),
    ]);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    final t = state.tournamentById('tw')!;
    expect(weighSignerName(state, t, 'c1'), 'Phan Văn Mẫu', reason: 'the trưởng đoàn comes before the HLV');
    expect(weighSignerName(state, t, 'c2'), 'Lê Thị Mẫu', reason: 'without a trưởng đoàn, the HLV');
    expect(tester.takeException(), isNull);
  });
  testWidgets('weigh-in by unit: the typed weight gives the verdict, and the trưởng đoàn signs on the screen', (tester) async {
    tester.view.physicalSize = const Size(1280, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();
    repo.registrationList.add(const Registration(
        id: 'lead', tournamentId: 'tw', clubId: 'c1', fullName: 'Phan Văn Mẫu', birthYear: 2060, gender: 'Nam', category: 'Trưởng đoàn', isCoach: true));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();

    showWeighInDialog(tester.element(find.byType(Scaffold).first), state.tournamentById('tw')!);
    await tester.pumpAndSettle();
    // one group per unit, each with its own confirm button
    expect(find.byKey(const ValueKey('weigh-unit:c1')), findsOneWidget);
    expect(find.byKey(const ValueKey('weigh-unit:c2')), findsOneWidget);

    // 40,3 kg in "40kg": over; with a tolerance of 0.5 kg the next weight passes
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('weigh-kg:a')), matching: find.byType(TextField)), '40,3');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(state.weighInOf(repo.registrationList.firstWhere((r) => r.id == 'a'))?.result, WeighResult.over);
    expect(repo.weighInList.single.weightKg, 40.3);
    await tester.tap(find.byKey(const ValueKey('weigh-tolerance:0.5')));
    await tester.pumpAndSettle();
    expect(state.tournamentById('tw')!.weighTolerance, 0.5);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('weigh-kg:c')), matching: find.byType(TextField)), '35,4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.weighInList.firstWhere((w) => w.registrationId == 'c').result, WeighResult.ok);
    // a verdict changed by hand keeps the weight
    await tester.tap(find.byKey(const ValueKey('weigh:a:ok')));
    await tester.pumpAndSettle();
    expect((repo.weighInList.firstWhere((w) => w.registrationId == 'a').result, repo.weighInList.firstWhere((w) => w.registrationId == 'a').weightKg),
        (WeighResult.ok, 40.3));

    // the unit confirms: the trưởng đoàn's name is filled in, a signature is required
    await tester.tap(find.byKey(const ValueKey('weigh-confirm:c1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weigh-confirm-dialog')), findsOneWidget);
    expect(tester.widget<TextField>(find.descendant(of: find.byKey(const ValueKey('weigh-signer')), matching: find.byType(TextField))).controller!.text,
        'Phan Văn Mẫu');
    await tester.tap(find.byKey(const ValueKey('weigh-confirm-save')));
    await tester.pumpAndSettle();
    expect(find.text('Trưởng đoàn chưa ký vào ô bên dưới.'), findsOneWidget);
    // signed on the full-screen pad, which shares the strokes with the small one
    await tester.tap(find.byKey(const ValueKey('weigh-signature-full')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('signature-full')), findsOneWidget);
    expect(find.text('Phan Văn Mẫu ký vào khung bên dưới'), findsOneWidget);
    final pad = tester.getCenter(find.byKey(const ValueKey('signature-full-pad')));
    final gesture = await tester.startGesture(pad - const Offset(240, 10));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(40, 6));
    }
    await gesture.up();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('signature-full-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('signature-full')), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('weigh-confirm-save')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weigh-confirm-dialog')), findsNothing);
    final c = repo.weighConfirmationList.single;
    expect((c.clubId, c.signerName), ('c1', 'Phan Văn Mẫu'));
    expect(c.signature.sublist(1, 4), 'PNG'.codeUnits);
    // its rows are locked until the confirmation is taken back
    final field = find.descendant(of: find.byKey(const ValueKey('weigh-kg:a')), matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(find.byKey(const ValueKey('weigh-unconfirm:c1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('weigh-unconfirm:c1')));
    await tester.pumpAndSettle();
    await _confirm(tester, 'Bỏ xác nhận');
    expect(repo.weighConfirmationList, isEmpty);
    expect(tester.widget<TextField>(field).enabled, isTrue);
    expect(tester.takeException(), isNull);
  });
}

