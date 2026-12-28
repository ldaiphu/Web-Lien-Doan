import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, Size size, String email) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(email, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

Future<void> _openForm(WidgetTester tester, AppState state) async {
  state.go(AppPage.admin);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('admin-tab:$kAdminTabExams')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('exam-create')));
  await tester.pumpAndSettle();
  expect(find.text('Tạo kỳ thi thăng đai'), findsWidgets);
}

Future<void> _fill(WidgetTester tester, {required bool confirmNow}) async {
  await tester.tap(find.byKey(const ValueKey('exam-organizer')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Quang Trung Karate').last);
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('exam-confirm-now')), findsOneWidget);
  if (!confirmNow) {
    await tester.tap(find.byKey(const ValueKey('exam-confirm-now')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-decision-no')), findsNothing, reason: 'the decision comes when the exam is confirmed');
  } else {
    await tester.enterText(_field('exam-decision-no'), '12/QĐ-LĐKRT');
  }
  await tester.enterText(_field('exam-name'), 'Kỳ thi CLB gửi bản giấy');
  await tester.enterText(_field('exam-date'), '15/03/2099');
  await tester.ensureVisible(find.byKey(const ValueKey('exam-form-save')));
  await tester.tap(find.byKey(const ValueKey('exam-form-save')));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 2600), Size(1440, 2600)]) {
    testWidgets('the office opens a confirmed exam for a club that sent its request on paper (${size.width.toInt()} px)', (tester) async {
      final repo = FakeRepository();
      final state = await _pump(tester, repo, size, FakeRepository.masterEmail);
      await _openForm(tester, state);
      await _fill(tester, confirmNow: true);
      final exam = repo.examList.singleWhere((e) => e.name == 'Kỳ thi CLB gửi bản giấy');
      expect((exam.clubId, exam.status, exam.decisionNo), ('c1', ExamStatus.confirmed, '12/QĐ-LĐKRT'));
      expect(tester.takeException(), isNull);

      // the club's list, typed in from its Excel file
      final bytes = ExportTable(
        title: 'Danh sách',
        columns: [for (final c in kExamEntryImportColumns) ExportColumn(c)],
        rows: [
          [1, 'Nguyễn Văn An', 2010, 'Nam', '', 'Đai đỏ'],
          [2, 'Võ Sinh Mới', 2015, 'Nữ', 'Đai trắng', 'Đai vàng'],
          [3, 'Thiếu Cấp Đai', 2014, 'Nam', '', ''],
        ],
      ).toXlsx();
      debugPickFile = () async => PickedFile(bytes, 'danh sach.xlsx', kXlsxMimeForTest);
      addTearDown(() => debugPickFile = null);
      state.adminClubId = 'c1';
      state.openExam(exam.id!);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-entries-import-open')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const ValueKey('exam-paper-request')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('exam-entries-import-open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('exam-entries-import-pick')));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 dòng: 2 thêm được (1 gắn với hồ sơ), 1 cần sửa trong tệp.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('exam-entries-import-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exam-entries-import')), findsNothing);
      final entries = repo.entryList.where((e) => e.examId == exam.id).toList();
      expect([for (final e in entries) (e.fullName, e.clubId, e.athleteId, e.targetBelt)], [
        ('Nguyễn Văn An', 'c1', 'a1', 'Đai đỏ'),
        ('Võ Sinh Mới', 'c1', null, 'Đai vàng'),
      ]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without the decision the exam waits for the club to fill in its list', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo, const Size(1440, 2600), FakeRepository.masterEmail);
    await _openForm(tester, state);
    await _fill(tester, confirmNow: false);
    final exam = repo.examList.singleWhere((e) => e.name == 'Kỳ thi CLB gửi bản giấy');
    expect((exam.clubId, exam.status, exam.decisionNo), ('c1', ExamStatus.proposed, null));
    expect(find.textContaining('chờ câu lạc bộ lập danh sách dự thi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the decision\'s Word file fills in the exam, and goes to step 2 with its board', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo, const Size(1440, 2600), FakeRepository.masterEmail);
    // a decision as the site writes it, for a club's exam that is not on the web yet
    final source = BeltExam(
      name: 'x',
      examDate: DateTime(2099, 3, 15),
      examTime: '08:30',
      commune: 'Xã Quảng Tín',
      location: 'Nhà văn hóa Mẫu',
      clubId: 'c1',
      decisionNo: '55/QĐ-LĐKRT',
      judges: const [
        ExamJudge(name: 'Giám Khảo Một', position: 'HLV Karate', role: 'Trưởng ban'),
        ExamJudge(salutation: 'Bà', name: 'Giám Khảo Hai', position: 'HLV Karate', role: 'Ủy viên'),
      ],
    );
    final docx = examBoardDecision(state, source).toDocx();
    debugPickFile = () async => PickedFile(docx, 'quyet dinh.docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
    addTearDown(() => debugPickFile = null);
    await _openForm(tester, state);
    await tester.tap(find.byKey(const ValueKey('exam-decision-read')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-decision-read-note')), findsOneWidget);
    expect(find.textContaining('Ban giám khảo (2 người)'), findsOneWidget);
    expect(find.text('Quang Trung Karate'), findsWidgets, reason: 'the club the decision names is picked');
    await tester.ensureVisible(find.byKey(const ValueKey('exam-form-save')));
    await tester.tap(find.byKey(const ValueKey('exam-form-save')));
    await tester.pumpAndSettle();
    final exam = repo.examList.singleWhere((e) => e.decisionNo == '55/QĐ-LĐKRT');
    expect((exam.clubId, exam.status, exam.examDate, exam.examTime, exam.location, exam.commune),
        ('c1', ExamStatus.confirmed, DateTime(2099, 3, 15), '08:30', 'Nhà văn hóa Mẫu', 'Xã Quảng Tín'));
    expect(exam.name, 'Kỳ thi lên đai tại xã Quảng Tín ngày 15/03/2099');
    expect([for (final j in exam.judges) (j.salutation, j.name, j.role)], [('Ông', 'Giám Khảo Một', 'Trưởng ban'), ('Bà', 'Giám Khảo Hai', 'Ủy viên')]);
    final doc = repo.documentList.singleWhere((d) => d.examId == exam.id);
    expect((doc.kind, doc.clubId, doc.toFederation), (DocumentKind.examPlan, 'c1', false));
    expect(tester.takeException(), isNull);
  });
}


const kXlsxMimeForTest = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
