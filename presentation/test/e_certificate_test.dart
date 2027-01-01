import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart' show showAthleteDetail;
import 'package:presentation/screen/athletes/e_certificate.dart';
import 'package:presentation/state/app_state.dart';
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

/// e1 with a Thủ khoa linked to profile a1 and a pass linked to a2, put into the profiles by a master.
Future<(AppState, FakeRepository)> _published(WidgetTester tester) async {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('chutich')] = (StaffRole.president, null, null);
  repo.users[loginToEmail('bch')] = (StaffRole.board, null, null);
  repo.entryList.addAll(const [
    BeltExamEntry(id: 'g1', examId: 'e1', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2010,
        currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.top),
    BeltExamEntry(id: 'g2', examId: 'e1', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012,
        currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.passed),
  ]);
  final state = await _pump(tester, repo);
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  await state.publishExamResults('e1');
  await state.signOut();
  await tester.pumpAndSettle();
  return (state, repo);
}

Future<void> _openProfile(WidgetTester tester, AppState state, String athleteId) async {
  showAthleteDetail(tester.element(find.byType(Scaffold).first), state.athleteById(athleteId)!);
  await tester.pumpAndSettle();
}

/// Opens the electronic copy of [code] and waits for the forms and the serif face.
Future<void> _openCopy(WidgetTester tester, String code) async {
  await tester.tap(find.byKey(ValueKey('ecert:$code')));
  await tester.pump();
  for (var i = 0; i < 50 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
  expect(find.byType(CircularProgressIndicator), findsNothing);
}

void main() {
  testWidgets('kế toán and above download the electronic copy; a Thủ khoa also gets the certificate of merit', (tester) async {
    final (state, _) = await _published(tester);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canDownloadECertificates, isTrue);

    await _openProfile(tester, state, 'a1');
    expect(find.byKey(const ValueKey('issued-cert:MAU0000000G1')), findsOneWidget);
    // the line "Cấp qua kỳ thi trên web" is gone (the user's request)
    expect(find.text('Cấp qua kỳ thi trên web'), findsNothing);

    await _openCopy(tester, 'MAU0000000G1');
    expect(find.byKey(const ValueKey('ecert-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('ecert-kind:belt')), findsOneWidget);
    expect(find.byKey(const ValueKey('ecert-kind:beltHonor')), findsOneWidget);
    // no picture of the blank form yet: nothing to draw on, and the kế toán is sent to upload it
    expect(find.byKey(const ValueKey('ecert-no-form')), findsOneWidget);
    expect(find.byKey(const ValueKey('ecert-form-setup')), findsOneWidget);
    expect(tester.widget<AppOutlineButton>(find.byKey(const ValueKey('ecert-jpg'))).onPressed, isNull);
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('ecert-pdf'))).onPressed, isNull);
  });

  testWidgets('a pass without an honour gets only the certificate; the chủ tịch cannot upload the form', (tester) async {
    final (state, _) = await _published(tester);
    await state.signIn('chutich', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canDownloadECertificates, isTrue);
    await _openProfile(tester, state, 'a2');
    await _openCopy(tester, 'MAU0000000G2');
    expect(find.byKey(const ValueKey('ecert-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('ecert-kind:beltHonor')), findsNothing);
    expect(find.byKey(const ValueKey('ecert-no-form')), findsOneWidget);
    expect(find.byKey(const ValueKey('ecert-form-setup')), findsNothing);
  });

  for (final (who, login) in [('the club', FakeRepository.coachEmail), ('BCH', 'bch')]) {
    testWidgets('$who sees the certificate and its QR page, but not the clean download', (tester) async {
      final (state, _) = await _published(tester);
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      expect(state.canDownloadECertificates, isFalse);
      await _openProfile(tester, state, 'a1');
      expect(find.byKey(const ValueKey('issued-cert:MAU0000000G1')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecert:MAU0000000G1')), findsNothing);
      // they view the copy the office made; nothing to download before it is there
      await tester.tap(find.byKey(const ValueKey('ecert-view:MAU0000000G1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ecert-view-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecert-view-kind:beltHonor')), findsOneWidget, reason: 'a Thủ khoa has the certificate of merit too');
      expect(find.text('Văn phòng Liên đoàn chưa tạo bản xem của giấy này.'), findsOneWidget);
      expect(find.byKey(const ValueKey('ecert-jpg')), findsNothing);
      expect(find.byKey(const ValueKey('ecert-pdf')), findsNothing);
      expect(find.byKey(const ValueKey('ecert-view-download')), findsNothing);
    });

    testWidgets('$who ${login == 'bch' ? 'cannot download' : 'downloads'} the unsigned view copy once it is made', (tester) async {
      final (state, repo) = await _published(tester);
      repo.viewCopies.add('c1/ecert/MAU0000000G1-belt.jpg');
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      await _openProfile(tester, state, 'a1');
      await tester.tap(find.byKey(const ValueKey('ecert-view:MAU0000000G1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ecert-view-image')), findsOneWidget);
      final pending = state.certificates.firstWhere((c) => c.code == 'MAU0000000G1').feePending;
      expect(find.byKey(const ValueKey('ecert-view-download')), login == 'bch' || pending ? findsNothing : findsOneWidget);
      expect(pending, isFalse);
    });
  }

  testWidgets('the view copies go under the club, one per form, and wait for the form picture', (tester) async {
    final (state, _) = await _published(tester);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    final exam = state.examById('e1')!;
    final certs = examECertificates(state, exam);
    expect(certs.map((c) => c.code), unorderedEquals(['MAU0000000G1', 'MAU0000000G2']));
    final top = certs.firstWhere((c) => c.code == 'MAU0000000G1');
    expect(eCertificateKinds(state, top), [CertificateFormKind.belt, CertificateFormKind.beltHonor]);
    expect(eCertificateViewPath(top, CertificateFormKind.beltHonor), 'c1/ecert/MAU0000000G1-honor.jpg');
    // no picture of the blank form uploaded yet: nothing is drawn, and the office is told why
    final error = await tester.runAsync<Object?>(() async {
      try {
        await saveECertificateViews(state, exam);
        return null;
      } on StateError catch (e) {
        return e;
      }
    });
    expect(error, isA<StateError>());
  });

  testWidgets('the copy carries what the paper form gets: decision, number, belt, honour and "Lâm Đồng"', (tester) async {
    final (state, _) = await _published(tester);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    final c = state.certificateFor(forBelt: true, sourceId: 'g1')!;

    // before the decision is recorded: no number, the day of issue is the certificate's
    var row = eCertificateRow(state, c);
    expect(row.text(CertificateSlot.decisionNo), '');
    expect(row.text(CertificateSlot.number), '');
    expect(row.text(CertificateSlot.year), '${c.issuedOn!.year}');

    await state.saveExamRecognition(state.examById('e1')!, '125', DateTime(2026, 12, 5));
    await state.setCertificateSeries(2026, 41);
    await state.numberBeltCertificates([c.code], 2026);
    row = eCertificateRow(state, state.certificateFor(forBelt: true, sourceId: 'g1')!);
    expect(row.text(CertificateSlot.name, nameUpper: true), 'NGUYỄN VĂN AN');
    expect(row.text(CertificateSlot.birthYear), '2010');
    expect(row.text(CertificateSlot.birthplace), 'Lâm Đồng');
    expect(row.text(CertificateSlot.venue), 'Lâm Đồng');
    expect(row.text(CertificateSlot.belt), 'Đai đỏ');
    expect(row.text(CertificateSlot.honor), 'Danh hiệu: Thủ khoa');
    expect(row.text(CertificateSlot.decisionNo), '125');
    expect(row.text(CertificateSlot.decisionDate), '05/12/2026');
    expect(
      [row.text(CertificateSlot.day), row.text(CertificateSlot.month), row.text(CertificateSlot.year)],
      ['05', '12', '2026'],
    );
    // "/2026/LĐK" is printed on the form: only the number goes on it
    expect(row.text(CertificateSlot.number), '41');
    expect(row.qrLink, endsWith('/xac-nhan/${c.code}'));
  });

  testWidgets('the page is drawn on the form picture at the size of an A4 page', (tester) async {
    final form = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 70, 100), Paint()..color = UIColor.page);
      final picture = recorder.endRecording();
      return picture.toImage(70, 100);
    });
    for (final kind in [CertificateFormKind.belt, CertificateFormKind.beltHonor]) {
      final d = ECertificate(
        kind: kind,
        layout: CertificatePrintLayout.standardFor(kind),
        row: kind.sample,
        form: form,
        code: 'MAU0000',
        name: 'Nguyễn Văn Mẫu',
        revoked: kind == CertificateFormKind.beltHonor,
      );
      final page = (await tester.runAsync(() => renderECertificate(d, dpi: 40)))!;
      expect((page.width, page.height), kind.landscape ? (468, 331) : (331, 468));
      page.dispose();
      // the clubs' view copy: smaller, with "BẢN XEM" across it
      final view = (await tester.runAsync(() => eCertificateJpeg(d, dpi: 40, watermark: true, quality: 80)))!;
      expect(view.take(2), [0xFF, 0xD8], reason: 'a JPEG');
      expect(d.fileName, startsWith(kind.landscape ? 'giay_khen_thu_khoa_nguyen_van_mau_' : 'giay_chung_nhan_nguyen_van_mau_'));
    }
    form!.dispose();
  });
}
