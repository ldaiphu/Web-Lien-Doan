import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('the organisers write and send their report; the office receives that copy ($width)', (tester) async {
      tester.view.physicalSize = Size(width, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository();
      seedResultsExportDemo(repo);
      repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
      repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn('tk.giai', FakeRepository.password);
      final t = state.tournaments.firstWhere((t) => state.resultsOf(t.id!).isNotEmpty);
      state.go(AppPage.admin);
      state.pickAdminTab('Giải đấu');
      await tester.pumpAndSettle();

      await _tap(tester, 'tournament-report:${t.id}');
      String text(String key) => tester.widget<EditableText>(_field(key)).controller.text;
      expect(text('treport-name'), t.name);
      final o = TournamentOverview.compute(t, state.registrations);
      expect(text('treport-units'), contains('${o.athletes} VĐV'));
      expect(text('treport-results'), contains(state.medalTallyOf(t).rows.first.name));

      // what the site does not know keeps the report from being sent
      await _tap(tester, 'treport-preview');
      expect(find.byKey(const ValueKey('treport-send')), findsNothing);
      await tester.tap(find.text('Đóng').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('treport-missing')), findsOneWidget);
      expect(repo.tournamentReportMap[t.id]?.sent, isNull);

      await tester.enterText(_field('treport-location'), 'Nhà thi đấu Mẫu');
      await tester.enterText(_field('treport-committee'), '- Trưởng ban: Ông Người Mẫu Một;');
      await tester.enterText(_field('treport-referees'), '- Số lượng: 12 trọng tài.');
      await tester.enterText(_field('treport-signer-name'), 'Người Mẫu Một');
      await _tap(tester, 'treport-save');
      expect(state.reportOf(t.id)!.draft.missing, isEmpty);
      await state.saveTournamentReport(t.id!, state.reportOf(t.id)!.draft, send: true);
      await tester.enterText(_field('treport-referees'), '- Số lượng: 99 trọng tài.');
      await _tap(tester, 'treport-save');
      await tester.tap(find.text('Đóng').last);
      await tester.pumpAndSettle();
      expect(find.text('Báo cáo (đã gửi)'), findsOneWidget);

      await state.signOut();
      await state.signIn('ketoan', FakeRepository.password);
      state.go(AppPage.admin);
      state.pickAdminTab('Giải đấu');
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('treport-open:${t.id}')), findsOneWidget);
      expect(state.sentReports.single.sent!.referees, contains('12'), reason: 'a later draft does not change the copy sent');
    });
  }
}
