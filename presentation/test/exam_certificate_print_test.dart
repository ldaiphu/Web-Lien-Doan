import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/exams/exam_certificate_print.dart';
import 'package:presentation/screen/exams/exam_grading.dart' show showExamGradingDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

// The federation's belt certificates and its certificates of merit for Thủ khoa, printed onto its
// pre-printed forms from "Chấm kết quả" once the results are in the profiles.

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

/// e1 with a Thủ khoa (red belt), an Á khoa and a pass (orange), a check level and a failure.
FakeRepository _graded() {
  final repo = FakeRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('bch')] = (StaffRole.board, null, null);
  repo.entryList.addAll(const [
    BeltExamEntry(id: 'g1', examId: 'e1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010,
        currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.top),
    BeltExamEntry(id: 'g2', examId: 'e1', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2012,
        currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.passed),
    BeltExamEntry(id: 'g3', examId: 'e1', clubId: 'c1', fullName: 'Lê Thị Ánh', birthYear: 2012,
        currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.runnerUp),
    BeltExamEntry(id: 'g4', examId: 'e1', clubId: 'c1', fullName: 'Phạm Văn Kiểm', birthYear: 2009,
        currentBelt: 'Đai xanh dương', targetBelt: 'Kiểm tra đai đỏ', result: ExamResult.passed),
    BeltExamEntry(id: 'g5', examId: 'e1', clubId: 'c2', fullName: 'Phan Thị Diệu', birthYear: 2011,
        currentBelt: 'Đai trắng', targetBelt: 'Đai vàng', result: ExamResult.failed),
  ]);
  return repo;
}

void main() {
  testWidgets('who gets which form, in which order, and what is printed on it', (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await state.publishExamResults('e1');
    final exam = state.examById('e1')!;

    final belts = examPrintEntries(state, exam, CertificateFormKind.belt);
    // highest level first, then by name; no check level, no failure
    expect([for (final e in belts) e.entry.fullName], ['Nguyễn Văn An', 'Lê Thị Ánh', 'Trần Thị Bình']);
    expect(belts.every((e) => e.certificate != null), isTrue);
    final honors = examPrintEntries(state, exam, CertificateFormKind.beltHonor);
    expect([for (final e in honors) e.entry.fullName], ['Nguyễn Văn An']);

    final row = examPrintRow(state, exam, belts.first,
        at: kCertificatePlaceDefault, issued: DateTime(2026, 2, 5), decisionNo: ' 125 ', decisionDate: DateTime(2026, 1, 30));
    expect(row.name, 'Nguyễn Văn An');
    expect(row[CertificateSlot.birthYear], '2010');
    expect(row[CertificateSlot.birthplace], 'Lâm Đồng');
    expect(row[CertificateSlot.venue], 'Lâm Đồng');
    expect(row[CertificateSlot.belt], 'Đai đỏ');
    expect(row[CertificateSlot.honor], 'Danh hiệu: Thủ khoa');
    // a day under 10 and January, February with a 0, as official papers write them
    expect((row[CertificateSlot.day], row[CertificateSlot.month], row[CertificateSlot.year]), ('05', '02', '2026'));
    expect(row[CertificateSlot.decisionNo], '125');
    expect(row[CertificateSlot.decisionDate], '30/01/2026');
    expect(row[CertificateSlot.number], isEmpty);
    expect(row.qrLink, endsWith('/xac-nhan/${belts.first.certificate!.code}'));
    final plain = examPrintRow(state, exam, belts.last, at: 'Đà Lạt', issued: DateTime(2026, 11, 12), decisionNo: '', decisionDate: null);
    expect(plain[CertificateSlot.honor], '');
    expect(plain[CertificateSlot.venue], 'Đà Lạt');
    expect((plain[CertificateSlot.day], plain[CertificateSlot.month]), ('12', '11'));

    // both forms print one page per person
    final layout = CertificatePrintLayout.standardFor(CertificateFormKind.belt);
    expect(layout.landscape, isFalse);
    expect(CertificatePrintLayout.standardFor(CertificateFormKind.beltHonor).landscape, isTrue);
  });

  testWidgets('printing gives the certificates printed the first time the next numbers of the year, and keeps them',
      (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await state.publishExamResults('e1');
    await tester.pumpAndSettle();
    final year = DateTime.now().year;

    showExamGradingDialog(tester.element(find.byType(Scaffold).first), state.examById('e1')!);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grade-print-honors')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grade-print-certs')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-print:belt')), findsOneWidget);
    expect((tester.widget<EditableText>(find.descendant(of: find.byKey(const ValueKey('exam-print-at')), matching: find.byType(EditableText)))).controller.text,
        'Lâm Đồng');
    // no series yet: printing would have nothing to number from
    expect(find.textContaining('chưa có số giấy tiếp theo'), findsOneWidget);
    expect(find.text('In 3 giấy (3 cấp số mới)'), findsOneWidget);
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('exam-print-go'))).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('exam-series-set')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('exam-series-next')), '41');
    await tester.tap(find.byKey(const ValueKey('exam-series-save')));
    await tester.pumpAndSettle();
    expect(repo.certificateSeries[year], 41);
    expect(find.textContaining('bắt đầu từ 41'), findsOneWidget);

    // leave the Á khoa out this time
    await tester.tap(find.byKey(const ValueKey('exam-print:g3')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('exam-print-decision-no')), '125');
    await tester.tap(find.byKey(const ValueKey('exam-print-go')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    String? serial(String source) {
      final c = state.certificates.firstWhere((c) => c.forBelt && c.sourceId == source);
      return c.serialNo == null ? null : '${c.serialNo}/${c.serialYear}';
    }

    expect([serial('g1'), serial('g2'), serial('g3')], ['41/$year', '42/$year', null]);
    expect(repo.certificateSeries[year], 43);
    expect(state.examById('e1')!.recognitionNo, '125');
    // close the PDF preview, the topmost route
    expect(find.text('In 2 giấy chứng nhận thăng đai lên phôi'), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const ValueKey('exam-print:belt')))).pop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('exam-print:belt')), findsOneWidget);

    // reprinting keeps the numbers; only the Á khoa gets a new one
    expect(find.text('In 2 giấy'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('exam-print:g3')));
    await tester.pumpAndSettle();
    expect(find.text('In 3 giấy (1 cấp số mới)'), findsOneWidget);
    await state.numberBeltCertificates([for (final c in state.certificates) if (c.forBelt) c.code], year);
    expect([serial('g1'), serial('g2'), serial('g3')], ['41/$year', '42/$year', '43/$year']);

    // the profile and the list of certificates show the number in full, with the series' own year
    expect(state.certificates.firstWhere((c) => c.forBelt && c.sourceId == 'g1').serialLabel, '41/$year/LĐK');
    final list = examCertificatesExport(state, state.examById('e1')!);
    expect([for (final r in list.rows) r[6]], ['43/$year/LĐK', '41/$year/LĐK', '42/$year/LĐK']);

    // a series below a number already given is refused
    await expectLater(state.setCertificateSeries(year, 42), throwsA(isA<AppException>()));
  });

  testWidgets('only those who manage exams number the certificates and keep the form positions', (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn('bch', FakeRepository.password);
    await tester.pumpAndSettle();
    final moved = CertificatePrintLayout.standardFor(CertificateFormKind.belt);
    await expectLater(state.saveCertificateForm(CertificateFormKind.belt, moved, null), throwsA(isA<AppException>()));
    await expectLater(state.setCertificateSeries(2026, 1), throwsA(isA<AppException>()));

    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    final unit = moved.place(CertificateSlot.unit);
    await state.saveCertificateForm(
        CertificateFormKind.belt, moved.withPlace(CertificateSlot.unit, unit.copyWith(x: unit.x + 4)), 'certificate-forms/belt/a.png');
    await state.loadCertificateForms();
    final kept = state.certificateFormOf(CertificateFormKind.belt);
    expect(kept.layout.place(CertificateSlot.unit).x, unit.x + 4);
    expect(kept.formPath, 'certificate-forms/belt/a.png');
    // the other form keeps its standard places
    expect(state.certificateFormOf(CertificateFormKind.beltHonor).layout.kind, CertificateFormKind.beltHonor);
  });

  testWidgets('a completed exam opens again from its admin row and its page, to print; its results no longer change there',
      (tester) async {
    final repo = _graded();
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await state.publishExamResults('e1');
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:Thi thăng đai')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('exam-menu:e1')));
    await tester.tap(find.byKey(const ValueKey('exam-menu:e1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu:Kết quả & in giấy')));
    await tester.pumpAndSettle();
    final print = find.byKey(const ValueKey('grade-print-certs'));
    expect(print, findsOneWidget);
    expect(tester.widget<AppOutlineButton>(print).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('grade-print-honors')), findsOneWidget);
    Navigator.of(tester.element(print)).pop();
    await tester.pumpAndSettle();

    // on the exam page: the same window, and the results read only
    state.openExam('e1');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-grade')), findsOneWidget);
    expect(find.text('Trần Thị Bình'), findsWidgets);
    expect(find.byTooltip('Cập nhật kết quả'), findsNothing);

    // a result changed after the certificate was issued (as the old page menu allowed) still prints it
    final changed = state.examEntries.firstWhere((e) => e.id == 'g2');
    await state.setExamResult(changed, ExamResult.failed);
    final belts = examPrintEntries(state, state.examById('e1')!, CertificateFormKind.belt);
    expect([for (final e in belts) e.entry.fullName], contains('Trần Thị Bình'));
  });
}
