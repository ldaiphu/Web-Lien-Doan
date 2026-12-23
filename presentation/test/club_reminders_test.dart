import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/tournaments/club_reminders.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// Made-up tournament and people only.
Tournament _t({DateTime? opens, DateTime? deadline, bool fees = false}) => Tournament(
      id: 'tr',
      name: 'Giải nhắc hạn mẫu',
      startDate: DateTime(2099, 6, 10),
      days: 2,
      categories: const ['Kata cá nhân nam'],
      registrationOpensAt: opens,
      registrationDeadline: deadline,
      feeIndividual1: fees ? 200000 : null,
    );

List<String> _kinds(List<ClubReminder> l) => [for (final r in l) '${r.kind.name}${r.urgent ? '!' : ''}${r.done ? '+' : ''}'];

void main() {
  final now = DateTime(2099, 6, 1, 9);

  test('the deadline turns urgent 3 days before; nothing entered yet asks to register', () {
    expect(
      _kinds(clubTournamentReminders(t: _t(deadline: DateTime(2099, 6, 8)), now: now, entries: 0, signedSent: false, feeDue: 0, feeOk: false)),
      ['deadline', 'entries'],
    );
    final near = clubTournamentReminders(t: _t(deadline: DateTime(2099, 6, 3, 17)), now: now, entries: 0, signedSent: false, feeDue: 0, feeOk: false);
    expect(_kinds(near), ['deadline!', 'entries!']);
    expect(near.first.text, startsWith('Còn 2 ngày'));
    final last = clubTournamentReminders(t: _t(deadline: DateTime(2099, 6, 1, 17)), now: now, entries: 0, signedSent: false, feeDue: 0, feeOk: false);
    expect(last.first.text, startsWith('Hôm nay là hạn chót'));
  });

  test('entries made: the signed list and the fee, in green once settled', () {
    final t = _t(deadline: DateTime(2099, 6, 8), fees: true);
    expect(_kinds(clubTournamentReminders(t: t, now: now, entries: 3, signedSent: false, feeDue: 600000, feeOk: false)),
        ['deadline', 'signed!', 'fee!']);
    final fee = clubTournamentReminders(t: t, now: now, entries: 3, signedSent: false, feeDue: 600000, feeOk: false).last;
    expect(fee.text, 'Lệ phí còn phải nộp: 600.000 đ.');
    expect(_kinds(clubTournamentReminders(t: t, now: now, entries: 3, signedSent: true, feeDue: 0, feeOk: true)),
        ['deadline', 'signed+', 'fee+']);
    // a tournament without fees says nothing about them
    expect(_kinds(clubTournamentReminders(t: _t(), now: now, entries: 3, signedSent: true, feeDue: 0, feeOk: false)), ['signed+']);
  });

  test('before opening, after the deadline and after the tournament', () {
    expect(clubTournamentReminders(t: _t(opens: DateTime(2099, 6, 5)), now: now, entries: 0, signedSent: false, feeDue: 0, feeOk: false), isEmpty);
    final closed = clubTournamentReminders(t: _t(deadline: DateTime(2099, 5, 30)), now: now, entries: 0, signedSent: false, feeDue: 0, feeOk: false);
    expect(closed.single.text, startsWith('Đã hết hạn đăng ký'));
    expect(
      clubTournamentReminders(t: _t(deadline: DateTime(2099, 5, 30)), now: DateTime(2099, 6, 12, 8), entries: 2, signedSent: false, feeDue: 0, feeOk: false),
      isEmpty,
    );
  });

  testWidgets('a club sees its to-dos above the registration tabs; "Gửi danh sách" opens the signed list', (tester) async {
    final repo = FakeRepository();
    final deadline = DateTime.now().add(const Duration(days: 2));
    repo.tournamentList
      ..clear()
      ..add(_t(deadline: deadline));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-reminders')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-reminder:entries')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-reminder:signed')), findsNothing);

    repo.registrationList.add(Registration(
      id: 'r1',
      tournamentId: 'tr',
      clubId: 'c1',
      fullName: 'Nguyễn Văn Mẫu',
      birthYear: 2088,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
    ));
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-reminder:entries')), findsNothing);
    final open = find.byKey(const ValueKey('club-reminder-open:signed'));
    expect(open, findsOneWidget);
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Gửi danh sách đã ký'), findsOneWidget);
  });
}
