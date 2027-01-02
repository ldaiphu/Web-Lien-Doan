import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester, AppState state, String login) async {
  await state.signIn(login, FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
  await tester.pumpAndSettle();
}

void main() {
  test('the export holds the whole list, then one copy per mat with boxes to tick', () {
    final state = AppState(FakeRepository());
    const people = [
      TournamentReferee(name: 'Tổng Mẫu', role: TournamentReferee.chief),
      TournamentReferee(name: 'Trưởng Mẫu', role: TournamentReferee.matChief, mat: 1),
      TournamentReferee(name: 'Bảng Mẫu', role: TournamentReferee.scoreboard, mat: 1),
      TournamentReferee(name: 'Trọng Tài Mẫu', mat: 2),
    ];
    for (final days in [1, 2, 3]) {
      final t = Tournament(id: 't', name: 'Giải mẫu', startDate: DateTime(2027, 1, 9), days: days, categories: const []);
      final book = tournamentRefereesExport(state, t, people);
      expect([for (final p in book.parts) p.sheetName], ['Toàn giải', 'Sàn 1', 'Sàn 2']);
      expect([for (final p in book.parts) p.rows.length], [4, 2, 1]);
      expect(book.parts[1].signerNames, ['Tổng Mẫu', 'Trưởng Mẫu']);
      for (final p in book.parts) {
        expect(p.rows.every((r) => r.length == p.columns.length), isTrue);
      }
      expect(tournamentRefereesExport(state, t, people.sublist(0, 1)).parts, isEmpty);
    }
  });

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('the office lists referees, the thư ký giải picks them, the report counts them ($width)', (tester) async {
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

      await _signIn(tester, state, 'ketoan');
      await _tap(tester, 'referees-open');
      await _tap(tester, 'referee-add');
      await _tap(tester, 'referee-save');
      expect(find.text('Nhập họ và tên.'), findsOneWidget);
      await tester.enterText(_field('referee-name'), 'Trọng Tài Mẫu Một');
      for (final (kind, grade) in [('Kumite chính', 'B'), ('Kata', 'A')]) {
        await _tap(tester, 'referee-licence:$kind');
        await tester.tap(find.text(grade).last);
        await tester.pumpAndSettle();
      }
      await tester.enterText(_field('referee-phone'), '0123 456 789');
      await _tap(tester, 'referee-save');
      expect(state.referees.single.level, RefereeLevel.provincial);
      expect(find.textContaining('Trọng tài tỉnh · Kata A, Kumite chính B · 0123 456 789'), findsOneWidget);
      await tester.tap(find.text('Đóng').last);
      await tester.pumpAndSettle();

      await state.signOut();
      expect(state.referees, isEmpty);
      await _signIn(tester, state, 'tk.giai');
      await _tap(tester, 'referees-open');
      expect(find.byKey(const ValueKey('referee-add')), findsNothing);
      await tester.tap(find.text('Đóng').last);
      await tester.pumpAndSettle();

      final t = state.tournaments.firstWhere((t) => state.resultsOf(t.id!).isNotEmpty);
      await _tap(tester, 'tournament-referees:${t.id}');
      await _tap(tester, 'tref-pick');
      await _tap(tester, 'tref-pick:${state.referees.single.id}');
      await _tap(tester, 'tref-pick-add');
      await _tap(tester, 'tref-guest');
      await tester.enterText(_field('referee-name'), 'Khách Mời Mẫu');
      await _tap(tester, 'referee-save');
      expect(find.byKey(const ValueKey('tref-no-chief')), findsOneWidget);
      await _tap(tester, 'tref-mat:0:Trọng Tài Mẫu Một');
      await tester.tap(find.text('Sàn 3').last);
      await tester.pumpAndSettle();
      await _tap(tester, 'tref-role:0:Trọng Tài Mẫu Một');
      await tester.tap(find.text('Tổng trọng tài').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tref-no-chief')), findsNothing);
      expect(find.text('Toàn giải'), findsOneWidget, reason: 'the chief leaves the mat');
      await _tap(tester, 'tref-mat:1:Khách Mời Mẫu');
      await tester.tap(find.text('Sàn 2').last);
      await tester.pumpAndSettle();
      await _tap(tester, 'tref-save');
      final saved = repo.tournamentRefereeMap[t.id]!;
      expect([for (final p in saved) (p.name, p.role, p.mat)],
          [('Trọng Tài Mẫu Một', 'Tổng trọng tài', null), ('Khách Mời Mẫu', 'Trọng tài', 2)]);
      // sharing out is a draft until saved: nobody is named head
      await _tap(tester, 'tref-spread');
      expect(find.textContaining('Chưa có trưởng sàn: sàn 1, 2'), findsOneWidget);
      await _tap(tester, 'tref-spread-apply');
      expect(find.text('Sàn 1: 1 trọng tài'), findsOneWidget);
      expect(repo.tournamentRefereeMap[t.id]!.last.mat, 2);
      await _tap(tester, 'tref-save');
      expect(repo.tournamentRefereeMap[t.id]!.last.mat, 1);
      expect(state.referees, hasLength(1), reason: 'a guest stays out of the shared list');
      await tester.tap(find.text('Đóng').last);
      await tester.pumpAndSettle();

      await _tap(tester, 'tournament-report:${t.id}');
      final text = tester.widget<EditableText>(_field('treport-referees')).controller;
      expect(text.text, contains('- Tổng trọng tài: Trọng Tài Mẫu Một;'));
      expect(text.text, contains('02 trọng tài'));
      await tester.enterText(_field('treport-referees'), 'gõ tay');
      await _tap(tester, 'treport-referees-fill');
      expect(text.text, contains('02 trọng tài'));
    });
  }
}
