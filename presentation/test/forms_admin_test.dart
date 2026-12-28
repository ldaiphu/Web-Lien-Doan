import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<(AppState, FakeRepository)> _open(WidgetTester tester, StaffRole role, {double width = 1440}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeRepository();
  repo.users[loginToEmail('vp')] = (role, null, null);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn('vp', FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Biểu mẫu');
  await tester.pumpAndSettle();
  return (state, repo);
}

void main() {
  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('the office rewords a paper, and the papers follow ($width)', (tester) async {
      final (state, repo) = await _open(tester, StaffRole.accountant, width: width);
      for (final f in OfficialForm.values) {
        expect(_key('form:${f.name}'), findsOneWidget);
      }
      await tester.ensureVisible(_key('form-edit:tournamentPlan'));
      await tester.tap(_key('form-edit:tournamentPlan'));
      await tester.pumpAndSettle();
      final field = find.descendant(of: _key('wording:tournament_plan.article1'), matching: find.byType(EditableText));

      // a field the site does not know is refused
      await tester.enterText(field, 'Đồng ý tổ chức {giải}:');
      await tester.pumpAndSettle();
      expect(_key('wording-problem:tournament_plan.article1'), findsOneWidget);
      await tester.tap(_key('wording-save'));
      await tester.pumpAndSettle();
      expect(repo.wording.texts, isEmpty);

      await tester.enterText(field, 'Đồng ý tổ chức ');
      await tester.pump();
      await tester.ensureVisible(_key('wording-field:tournament_plan.article1:tên giải'));
      await tester.tap(_key('wording-field:tournament_plan.article1:tên giải'));
      await tester.pumpAndSettle();
      await tester.tap(_key('wording-save'));
      await tester.pumpAndSettle();
      expect(_key('wording-dialog'), findsNothing);
      expect(state.formWording.of(FormPassage.planArticle1), 'Đồng ý tổ chức {tên giải}');
      expect(_key('form-changed:tournamentPlan'), findsOneWidget);

      // back to the original
      await tester.ensureVisible(_key('form-edit:tournamentPlan'));
      await tester.tap(_key('form-edit:tournamentPlan'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('wording-original:tournament_plan.article1'));
      await tester.tap(_key('wording-original:tournament_plan.article1'));
      await tester.pumpAndSettle();
      await tester.tap(_key('wording-save'));
      await tester.pumpAndSettle();
      expect(repo.wording.texts, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('closing with changes asks first; leaving out a field asks too', (tester) async {
    final (_, repo) = await _open(tester, StaffRole.accountant);
    await tester.tap(_key('form-edit:shared'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: _key('wording:shared.effect'), matching: find.byType(EditableText)), 'Có hiệu lực ngay.');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ các thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(_key('wording-dialog'), findsNothing);
    expect(repo.wording.texts, isEmpty);

    await tester.tap(_key('form-edit:tournamentRequest'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(of: _key('wording:tournament_request.intro'), matching: find.byType(EditableText)), 'Kính trình:');
    await tester.pumpAndSettle();
    await tester.tap(_key('wording-save'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ bớt chỗ web tự điền?'), findsOneWidget);
    await tester.tap(find.text('Vẫn lưu'));
    await tester.pumpAndSettle();
    expect(repo.wording.of(FormPassage.requestIntro), 'Kính trình:');
  });

  testWidgets('the tổng thư ký only reads; the thư ký giải has no tab', (tester) async {
    await _open(tester, StaffRole.generalSecretary);
    expect(_key('form-view:examBoard'), findsOneWidget);
    expect(_key('form-edit:examBoard'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, StaffRole.tournamentSecretary);
    expect(_key('admin-tab:Biểu mẫu'), findsNothing);
  });
}
