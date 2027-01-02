import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/tournament_admin.dart' show TournamentFormDialog;
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a club asks to hold a tournament, the office approves it with the next decision number, and the tournament is made from it',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository()..webPriceList = WebPrices.standard.copyWith(tournamentOpen: true);
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();

    // ---- the club sends its request from "Giải đấu"
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(state.canRequestTournament, isTrue);
    await _tap(tester, 'treq-new');
    await tester.enterText(_field('treq-name'), 'Giải Karate mở rộng mẫu');
    await tester.enterText(_field('treq-date'), '01/05/2099');
    await tester.enterText(_field('treq-days'), '2');
    await tester.enterText(_field('treq-location'), 'Nhà thi đấu Mẫu');
    await tester.enterText(_field('treq-athletes'), '150');
    await _tap(tester, 'treq-save');
    expect(find.text('Chọn có hoặc không.'), findsOneWidget, reason: 'the website costs money: the club must choose');
    await _tap(tester, 'treq-web:true');
    await _tap(tester, 'treq-save');
    // the fee's QR code follows at once; the club may pay later
    expect(find.byKey(const ValueKey('web-fee-dialog')), findsOneWidget);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(find.textContaining('phí 500.000 đ/giải'), findsWidgets);
    expect(find.byKey(const ValueKey('treq-dialog')), findsNothing);
    final sent = repo.tournamentRequestList.single;
    expect((sent.clubId, sent.name, sent.days, sent.expectedAthletes, sent.pending), ('c1', 'Giải Karate mở rộng mẫu', 2, 150, true));
    expect(find.byKey(ValueKey('treq-row:${sent.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('treq-edit:${sent.id}')), findsOneWidget); // still waiting: the club may change it

    // ---- the office: a line in "Việc cần xử lý", then "Duyệt & cấp số"
    await state.signOut();
    await state.signIn('ketoan', FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('admin-todo:tournament-requests')), findsOneWidget);
    await _tap(tester, 'admin-todo-open:tournament-requests');
    expect(find.byKey(const ValueKey('tournament-requests-admin')), findsOneWidget);
    await _tap(tester, 'treq-approve:${sent.id}');
    await tester.enterText(_field('treq-decision-date'), '09/03/2099');
    await _tap(tester, 'treq-approve-confirm');
    final approved = repo.tournamentRequestList.single;
    expect(approved.approved, isTrue);
    expect(approved.decisionDate, DateTime(2099, 3, 9));
    final number = repo.decisionList.single;
    expect((number.year, number.number, number.kind, number.refId), (2099, 1, DecisionKind.tournamentApproval, sent.id));
    expect(find.byKey(const ValueKey('admin-todo:tournament-requests')), findsNothing);
    expect(approved.decisionLabel, '1/QĐ-LĐKRT');

    // the book: the next number of 2099 is 2; set it from the federation's own book
    await _tap(tester, 'decision-book-open');
    await tester.tap(find.byKey(const ValueKey('decision-year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2099').last);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('decision-row:${number.id}')), findsOneWidget);
    expect(find.text('Số tiếp theo: 2'), findsOneWidget);
    await _tap(tester, 'decision-series-set');
    await tester.enterText(_field('decision-number'), '40');
    await _tap(tester, 'decision-number-save');
    expect(repo.decisionSeries[2099], 40);
    expect(find.text('Số tiếp theo: 40'), findsOneWidget);
    // a number already given is refused as the next one
    await _tap(tester, 'decision-series-set');
    await tester.enterText(_field('decision-number'), '1');
    await _tap(tester, 'decision-number-save');
    expect(repo.decisionSeries[2099], 40);
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();
    // the office does not create tournaments
    expect(find.byKey(ValueKey('treq-create:${sent.id}')), findsNothing);

    // ---- the thư ký giải makes the tournament from the decision
    await state.signOut();
    await state.signIn('tk.giai', FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:Giải đấu')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('treq-approve:${sent.id}')), findsNothing, reason: 'only the office decides');
    await _tap(tester, 'treq-create:${sent.id}');
    expect(find.byType(TournamentFormDialog), findsOneWidget);
    Finder typed(String text) => find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);
    expect(typed('Giải Karate mở rộng mẫu'), findsOneWidget);
    expect(typed('01/05/2099'), findsOneWidget);
    expect(typed('1/QĐ-LĐKRT'), findsOneWidget);

    // ---- the club sees the decision, and can no longer change the request
    await tester.tap(find.byTooltip('Đóng').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    if (find.text('Bỏ thay đổi').evaluate().isNotEmpty) {
      await tester.tap(find.text('Bỏ thay đổi').last);
      await tester.pumpAndSettle();
    }
    await state.signOut();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('treq-decision:${sent.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('treq-edit:${sent.id}')), findsNothing);
    expect(find.textContaining('1/QĐ-LĐKRT'), findsOneWidget);
  });
}
