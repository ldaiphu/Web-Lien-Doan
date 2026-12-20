import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/tournaments/certificate_print.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// "In lên phôi": achievement certificates printed onto the organisers' pre-printed forms, with the
// positions kept per tournament and the printer offset kept per computer.

const _t = 't-print';

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.users[loginToEmail('bch')] = (StaffRole.board, null, null);
  repo.tournamentList
    ..clear()
    ..add(Tournament(
      id: _t,
      name: 'Giải mẫu in phôi',
      startDate: DateTime(2026, 12, 20),
      days: 1,
      registrationDeadline: DateTime(2026, 12, 10),
      categories: const ['Kata cá nhân nữ', 'Kata đồng đội nam'],
      categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
      resultsPublishedAt: DateTime(2026, 12, 20, 17),
    ));
  repo.resultList.addAll(const [
    TournamentResult(id: 'r1', tournamentId: _t, category: 'Kata cá nhân nữ', place: 1, clubId: 'c1', fullName: 'Nguyễn Thị Mẫu', clubName: 'CLB Mẫu'),
    TournamentResult(id: 'r2', tournamentId: _t, category: 'Kata đồng đội nam', place: 2, clubId: 'c1', fullName: 'Đội Mẫu', clubName: 'CLB Mẫu'),
    TournamentResult(id: 'r3', tournamentId: _t, category: 'Kata cá nhân nữ', place: 2, clubId: 'c1', fullName: 'Trần Thị Thử', clubName: 'CLB Mẫu'),
  ]);
  Certificate cert(String code, String source, String result, String name) => Certificate(
        code: code,
        forBelt: false,
        sourceId: source,
        resultId: result,
        clubId: 'c1',
        fullName: name,
        clubName: 'CLB Mẫu',
        eventName: 'Giải mẫu in phôi',
        eventDate: DateTime(2026, 12, 20),
        detail: 'Huy chương',
        issuer: 'Ban tổ chức',
      );
  repo.certificateList.addAll([
    cert('PRT001', 'r1', 'r1', 'Nguyễn Thị Mẫu'),
    // a team medal: one certificate per member
    cert('PRT002', 'reg-a', 'r2', 'Lê Văn Bê'),
    cert('PRT003', 'reg-b', 'r2', 'Lê Văn An'),
  ]);
  return repo;
}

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

void main() {
  testWidgets('one form per medallist and per team member; results not written into profiles print without a QR', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    final entries = certificatePrintEntries(state, state.tournamentById(_t)!);
    expect([for (final e in entries) e.key], ['PRT001', 'result:r3', 'PRT003', 'PRT002']);
    expect(entries.first.row[CertificateSlot.achievement], 'Huy chương Vàng');
    expect(entries.first.row.qrLink, endsWith('/xac-nhan/PRT001'));
    expect(entries[2].row.name, 'Lê Văn An');
    expect(entries[2].row[CertificateSlot.achievement], 'Huy chương Bạc');
    expect(entries[1].row.qrLink, isNull);

    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết quả & trao huy chương').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('results-print-forms')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('certificate-print')), findsOneWidget);
    expect(find.textContaining('Một số giấy chưa có mã QR'), findsOneWidget);
    expect(find.text('In 4 giấy (1 chưa có QR)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('certificate-print:result:r3')));
    await tester.pumpAndSettle();
    expect(find.text('In 3 giấy'), findsOneWidget);

    // positions are saved for the tournament, the printer offset on this computer at once
    await tester.tap(find.byKey(const ValueKey('certificate-layout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('certificate-layout-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('certificate-x-more')));
    await tester.tap(find.byKey(const ValueKey('certificate-x-more')));
    await tester.tap(find.byKey(const ValueKey('certificate-y-less')));
    await tester.tap(find.byKey(const ValueKey('certificate-dx-more')));
    await tester.tap(find.byKey(const ValueKey('certificate-dy-less')));
    await tester.pumpAndSettle();
    expect(state.certificateOffset, (0.5, -0.5));
    await tester.tap(find.byKey(const ValueKey('certificate-layout-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('certificate-layout-dialog')), findsNothing);
    final name = repo.tournamentList.single.certificatePrint.place(CertificateSlot.name);
    expect((name.x, name.y), (104.0, 105.8));

    // an unsaved change asks before it is dropped
    await tester.tap(find.byKey(const ValueKey('certificate-layout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('certificate-slot:qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('certificate-qr-size-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ các thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('certificate-layout-dialog')), findsNothing);
    expect(repo.tournamentList.single.certificatePrint.place(CertificateSlot.qr).size, 22);
  });

  testWidgets('only those who manage the tournament keep its print layout', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    final moved = CertificatePrintLayout.standard.withPlace(
      CertificateSlot.unit,
      CertificatePrintLayout.standard.place(CertificateSlot.unit).copyWith(x: 90),
    );

    await state.signIn('bch', FakeRepository.password);
    await tester.pumpAndSettle();
    await expectLater(state.saveCertificateSetup(state.tournamentById(_t)!, moved, null), throwsA(isA<AppException>()));

    repo.tournamentGrants[loginToEmail('bch')] = {_t: TournamentAccessLevel.view};
    await state.signIn('bch', FakeRepository.password);
    await tester.pumpAndSettle();
    await expectLater(state.saveCertificateSetup(state.tournamentById(_t)!, moved, null), throwsA(isA<AppException>()));

    repo.tournamentGrants[loginToEmail('bch')] = {_t: TournamentAccessLevel.edit};
    await state.signIn('bch', FakeRepository.password);
    await tester.pumpAndSettle();
    await state.saveCertificateSetup(state.tournamentById(_t)!, moved, 'certificate-forms/$_t/form.jpg');
    final t = repo.tournamentList.single;
    expect(t.certificatePrint.place(CertificateSlot.unit).x, 90);
    expect(t.certificateFormPath, 'certificate-forms/$_t/form.jpg');
  });

  testWidgets('"Hủy cập nhật vào hồ sơ" takes the medals out of the profiles and revokes the certificates; the results stay',
      (tester) async {
    final repo = _repo();
    repo.achievementList.addAll([
      // written by the earlier update, and one a club typed in itself
      Achievement(id: 'pub-r1', athleteId: 'a-mau', clubId: 'c1', tournamentId: _t, eventName: 'Giải mẫu in phôi', medal: Medal.gold, verified: true),
      const Achievement(id: 'tu-nhap', athleteId: 'a-mau', clubId: 'c1', tournamentId: _t, eventName: 'Giải mẫu in phôi', medal: Medal.bronze),
    ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết quả & trao huy chương').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('results-unpublish')));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 giấy chứng nhận có mã QR bị thu hồi'), findsOneWidget);
    await tester.tap(find.text('Hủy cập nhật'));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 giấy chứng nhận đã thu hồi'), findsOneWidget);
    expect(state.tournamentById(_t)!.resultsPublishedAt, isNull);
    expect(state.certificates.where((c) => !c.forBelt && !c.revoked && c.eventName == 'Giải mẫu in phôi'), isEmpty);
    expect(state.resultsOf(_t), hasLength(3));
    expect([for (final a in state.achievements) if (a.tournamentId == _t) a.id], ['tu-nhap']);
    expect(find.byKey(const ValueKey('results-unpublish')), findsNothing);
    expect(find.text('Giấy chứng nhận (QR)'), findsNothing);

    // updating again gives the medals back and the button returns
    await state.publishTournamentResults(_t);
    await tester.pumpAndSettle();
    expect(state.tournamentById(_t)!.resultsPublishedAt, isNotNull);
    expect(state.certificates.where((c) => !c.forBelt && !c.revoked && c.eventName == 'Giải mẫu in phôi'), hasLength(3));
    expect(find.byKey(const ValueKey('results-unpublish')), findsOneWidget);
  });

  testWidgets('certificates printed before are not ticked; "In" marks the run, "Bỏ đánh dấu đã in" undoes it', (tester) async {
    final repo = _repo();
    // printed on another computer: the key is the result and the name, not the certificate code
    repo.printMarks[_t] = {'r1|Nguyễn Thị Mẫu': DateTime(2026, 12, 20, 18, 5)};
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết quả & trao huy chương').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('results-print-forms')));
    await tester.pumpAndSettle();

    expect(find.text('In 3 giấy (1 chưa có QR)'), findsOneWidget);
    expect(find.byKey(const ValueKey('certificate-printed:PRT001')), findsOneWidget);
    expect(find.textContaining('đã in 20/12/2026 18:05'), findsOneWidget);
    expect(find.textContaining('Đã in 1/4 giấy'), findsOneWidget);
    final first = tester.widget<CheckboxListTile>(find.byKey(const ValueKey('certificate-print:PRT001')));
    expect(first.value, isFalse);

    // print the three: once "In" is pressed they are marked, and nothing is ticked afterwards
    await tester.tap(find.byKey(const ValueKey('certificate-print-go')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pdf-print')));
    await tester.pumpAndSettle();
    expect(repo.printMarks[_t]!.keys, unorderedEquals(['r1|Nguyễn Thị Mẫu', 'r3|Trần Thị Thử', 'r2|Lê Văn An', 'r2|Lê Văn Bê']));
    // the first print time stays
    expect(repo.printMarks[_t]!['r1|Nguyễn Thị Mẫu'], DateTime(2026, 12, 20, 18, 5));
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('In giấy chứng nhận'), findsOneWidget);
    expect(find.textContaining('Đã in 4/4 giấy'), findsOneWidget);

    // tick one again to reprint it, or take its mark off
    await tester.tap(find.byKey(const ValueKey('certificate-print:PRT003')));
    await tester.pumpAndSettle();
    expect(find.text('In 1 giấy'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('certificate-unmark')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ đánh dấu'));
    await tester.pumpAndSettle();
    expect(repo.printMarks[_t]!.containsKey('r2|Lê Văn An'), isFalse);
    expect(find.byKey(const ValueKey('certificate-printed:PRT003')), findsNothing);
    expect(find.textContaining('Đã in 3/4 giấy'), findsOneWidget);
  });
}
