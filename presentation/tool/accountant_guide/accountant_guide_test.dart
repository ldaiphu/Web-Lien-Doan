// Renders the picture guide "Hướng dẫn công việc của Văn phòng Liên đoàn": the kế toán's work on belt exams and,
// once a master or the thư ký giải grants it a tournament, on that tournament. The screens are taken
// from the real app, driven step by step on made-up demo data (no real club, person or account), then
// laid out one step per page with numbered marks. One 1920 × 1080 PNG per page and a PDF of all pages
// (A4 landscape).
//
//   cd presentation
//   flutter test tool/accountant_guide/accountant_guide_test.dart --dart-define=ACCOUNTANT_GUIDE_OUT=<absolute folder>
//
// Without ACCOUNTANT_GUIDE_OUT the test is skipped. PDF previews open in a browser frame, which a
// test cannot draw, so the pages describe them in words instead of showing them.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:pdf/pdf.dart' as pdf;
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';
import '../../test/preview_results_export.dart' show seedResultsExportDemo;

const _out = String.fromEnvironment('ACCOUNTANT_GUIDE_OUT');

/// `--dart-define=ACCOUNTANT_GUIDE_RAW=true` also keeps every whole screen in `<out>/raw/`.
const _raw = bool.fromEnvironment('ACCOUNTANT_GUIDE_RAW');

/// The app is driven at 1200 logical px wide (wider where a page needs it) and captured at 2×; pages are laid out at 1600 × 900
/// and saved at 1.2× (1920 × 1080).
const _desktop = Size(1200, 860);
const _shotRatio = 2.0;
const _page = Size(1600, 900);
const _ratio = 1.2;

const _accountant = 'ketoan';

// Visibly made-up units, exams and people.
const _units = {'c1': 'CLB Karate Mẫu Một', 'c2': 'CLB Karate Mẫu Hai', 'c3': 'CLB Karate Mẫu Ba'};
const _examDone = 'eC';
const _examNew = 'eP';
const _examDoneName = 'Kỳ thi thăng đai CLB Karate Mẫu Một tháng 12/2026';
const _examNewName = 'Kỳ thi thăng đai CLB Karate Mẫu Ba tháng 01/2027';
const _tournamentName = 'Giải mẫu Karate các CLB mở rộng năm 2027';

void main() {
  testWidgets('Hướng dẫn công việc của Văn phòng Liên đoàn', (tester) async {
    await _loadFonts();
    debugDisableShadows = false;
    final dir = Directory(_out)..createSync(recursive: true);
    try {
      final shots = await _capture(tester);
      final pages = _pages(shots);
      await _render(tester, pages, dir);
    } finally {
      debugDisableShadows = true;
      tester.view.reset();
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 10)));
}

// ------------------------------------------------------------------ demo data

FakeRepository _demo() {
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  repo.users
    ..remove(FakeRepository.viewerEmail)
    ..[loginToEmail(_accountant)] = (StaffRole.accountant, null, null);
  repo.tournamentGrants[loginToEmail(_accountant)] = {'t1': TournamentAccessLevel.edit};

  // made-up names for every unit, in the clubs, the directory and the results
  repo.clubList
    ..clear()
    ..addAll([for (final MapEntry(:key, :value) in _units.entries) Club(id: key, name: value)]);
  repo.contactList
    ..clear()
    ..addAll([
      const ClubContact(id: 'c1', name: 'CLB Karate Mẫu Một', area: 'Đà Lạt'),
      const ClubContact(id: 'c2', name: 'CLB Karate Mẫu Hai', area: 'Bảo Lộc'),
      const ClubContact(id: 'c3', name: 'CLB Karate Mẫu Ba', area: 'Đức Trọng'),
    ]);
  final results = [...repo.resultList];
  repo.resultList
    ..clear()
    ..addAll([
      for (final r in results)
        TournamentResult(
          id: r.id,
          tournamentId: r.tournamentId,
          category: r.category,
          place: r.place,
          registrationId: r.registrationId,
          clubId: r.clubId,
          fullName: r.fullName.startsWith('Đồng đội') ? 'Đồng đội ${_units[r.clubId]}' : r.fullName,
          clubName: _units[r.clubId],
          enteredAt: r.enteredAt,
        ),
    ]);
  // the first category's two forms were printed earlier
  repo.printMarks['t1'] = {
    'res1|Tạ Văn Mười Một': DateTime(2027, 3, 21, 9, 30),
    'res2|Nguyễn Văn Một': DateTime(2027, 3, 21, 9, 30),
  };

  repo.boardList
    ..clear()
    ..addAll(const [
      BoardMember(id: 'b1', fullName: 'Phạm Văn Mẫu', title: 'Chủ tịch Liên đoàn'),
      BoardMember(id: 'b2', fullName: 'Trần Thị Mẫu', title: 'Tổng thư ký'),
      BoardMember(id: 'b3', fullName: 'Lê Văn Mẫu', title: 'Ủy viên Ban chấp hành'),
    ]);
  repo.certificateSeries[2026] = 41;

  // a confirmed club exam with the club's request, the federation's plan and the result file
  repo.examList
    ..clear()
    ..addAll([
      BeltExam(
        id: _examNew,
        name: _examNewName,
        examDate: DateTime(2027, 1, 24),
        examTime: '08:00',
        commune: 'Xã Đức Trọng',
        location: 'Nhà tập CLB Karate Mẫu Ba',
        clubId: 'c3',
        status: ExamStatus.proposed,
        createdAt: DateTime(2026, 12, 18, 9),
      ),
      BeltExam(
        id: _examDone,
        name: _examDoneName,
        examDate: DateTime(2026, 12, 20),
        examTime: '07:30',
        commune: 'Phường Xuân Hương - Đà Lạt',
        location: 'Nhà tập CLB Karate Mẫu Một',
        clubId: 'c1',
        guestClubIds: const ['c2'],
        status: ExamStatus.confirmed,
        decisionNo: '105/QĐ-LĐKRT',
        recognitionNo: '128',
        recognitionDate: DateTime(2026, 12, 23),
        resultsDue: DateTime(2026, 12, 27, 23, 59),
        createdAt: DateTime(2026, 12, 1, 9),
        judges: const [
          ExamJudge(name: 'Phạm Văn Mẫu', position: 'Chủ tịch Liên đoàn', role: 'Trưởng ban'),
          ExamJudge(salutation: 'Bà', name: 'Trần Thị Mẫu', position: 'Tổng thư ký', role: 'Phó ban'),
          ExamJudge(name: 'Lê Văn Mẫu', position: 'Ủy viên Ban chấp hành', role: 'Ủy viên'),
        ],
      ),
    ]);
  ClubDocument doc(String id, String club, DocumentKind kind, String exam, String title, String file, {bool up = true}) =>
      ClubDocument(
        id: id,
        clubId: club,
        toFederation: up,
        kind: kind,
        examId: exam,
        title: title,
        filePath: 'documents/$file',
        fileName: file,
        createdAt: DateTime(2026, 12, 2, 9),
      );
  repo.documentList.addAll([
    doc('d1', 'c1', DocumentKind.examApplication, _examDone,
        'Tờ trình tổ chức thi lên đai (bản tự tạo, 8 võ sinh) – $_examDoneName', 'to-trinh.pdf'),
    doc('d2', 'c1', DocumentKind.examPlan, _examDone, 'Quyết định tổ chức kỳ thi – $_examDoneName', 'quyet-dinh-to-chuc.pdf', up: false),
    doc('d3', 'c1', DocumentKind.examResult, _examDone, 'Kết quả thi đai – $_examDoneName', 'ket-qua-thi-dai.xlsx'),
    doc('d4', 'c3', DocumentKind.examApplication, _examNew,
        'Tờ trình tổ chức thi lên đai (bản tự tạo, 3 võ sinh) – $_examNewName', 'to-trinh-mau-ba.pdf'),
  ]);

  // candidates: (club, name, year, gender, current belt, target belt)
  const done = [
    ('c1', 'Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
    ('c1', 'Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam'),
    ('c1', 'Mai Thu Hà', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
    ('c1', 'Lý Minh Quân', 2011, 'Nam', 'Đai cam', 'Đai xanh lá'),
    ('c1', 'Tô Ngọc Ánh', 2012, 'Nữ', 'Đai trắng', 'Đai vàng'),
    ('c2', 'Kiều Văn Sơn', 2010, 'Nam', 'Đai xanh lá', 'Đai xanh dương'),
    ('c2', 'Quách Gia Bảo', 2015, 'Nam', 'Đai trắng', 'Đai vàng'),
    ('c2', 'Lâm Thị Thảo', 2009, 'Nữ', 'Đai xanh dương', 'Kiểm tra đai đỏ'),
  ];
  repo.athleteList.clear();
  for (final (i, (club, name, year, gender, current, target)) in done.indexed) {
    repo.athleteList.add(Athlete(id: 'm$i', clubId: club, fullName: name, birthYear: year, gender: gender, beltRank: current));
    repo.entryList.add(BeltExamEntry(
      id: 'x$i',
      examId: _examDone,
      clubId: club,
      athleteId: 'm$i',
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: current,
      targetBelt: target,
      createdAt: DateTime(2026, 12, 2, 8, i),
    ));
  }
  const fresh = [('Hồ Văn Mẫu', 2013, 'Nam'), ('Đinh Thị Mẫu', 2014, 'Nữ'), ('Vũ Văn Mẫu', 2012, 'Nam')];
  for (final (i, (name, year, gender)) in fresh.indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'y$i',
      examId: _examNew,
      clubId: 'c3',
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
      createdAt: DateTime(2026, 12, 18, 8, i),
    ));
  }
  repo.feeList.add(FeeConfirmation(kind: FeeKind.exam, eventId: _examDone, clubId: 'c1', confirmedAt: DateTime(2026, 12, 20, 11)));
  return repo;
}

// ------------------------------------------------------------------ capture

/// One screen: the picture at [_shotRatio], the part to show and numbered marks (logical px).
class _Shot {
  final ui.Image image;
  final Rect crop;
  final List<(int, Rect)> marks;

  /// Numbers drawn beside their box instead of on its top edge, where they would cover text.
  final Map<int, AxisDirection> badgeAt;

  const _Shot(this.image, this.crop, this.marks, [this.badgeAt = const {}]);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The button (filled, outlined or text) around [label].
Finder _btn(String label) => find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Finder _btnIn(Finder scope, String label) =>
    find.descendant(of: scope, matching: _btn(label));

Finder _field(String label) => find.widgetWithText(AppField, label);

/// The bordered box around [f] (list rows, panels drawn as bordered containers).
Finder _boxOf(Finder f) => find.ancestor(
      of: f,
      matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).border != null),
    );

/// The nearest bordered box around a text [text] that holds a button [button]: the list row, not a
/// summary elsewhere on the page that repeats the name.
Finder _rowOf(String text, String button) {
  for (final e in _boxOf(find.text(text)).evaluate()) {
    final box = find.byElementPredicate((x) => x == e);
    if (_btnIn(box, button).evaluate().isNotEmpty) return box;
  }
  throw StateError('no row "$text" with a button "$button"');
}

Finder _inDialog(Finder f) => find.descendant(of: find.byType(Dialog).last, matching: f);

Finder _panelOf(Finder f) => find.ancestor(of: f, matching: find.byType(AppPanel));

/// The visible card of the dialog on top.
Finder _dialog() => find.descendant(of: find.byType(Dialog).last, matching: find.byType(Material)).first;

class _Cam {
  _Cam(this.tester);

  final WidgetTester tester;
  final _shotKey = GlobalKey();
  late AppState state;
  Size _size = _desktop;

  Future<void> resize(Size size) async {
    _size = size;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    await settle();
  }

  Future<void> open(FakeRepository repo) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _desktop;
    state = AppState(repo);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: LienDoanApp(state: state)));
    await state.init();
    await settle();
  }

  Future<void> settle() async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        for (final e in find.byType(Image).evaluate().toList()) {
          final provider = (e.widget as Image).image;
          await precacheImage(provider, e, onError: (_, _) {}).timeout(const Duration(seconds: 3), onTimeout: () {});
        }
      });
    }
    await tester.pump(const Duration(milliseconds: 60));
  }

  Rect rect(Finder f, {double pad = 6}) {
    expect(f, findsWidgets, reason: 'not on screen: $f');
    return tester.getRect(f.first).inflate(pad);
  }

  Rect union(List<Finder> fs, {double pad = 6}) => fs.map((f) => rect(f, pad: 0)).reduce((a, b) => a.expandToInclude(b)).inflate(pad);

  Future<void> reveal(Finder f, {double alignment = 0.5}) async {
    final context = tester.element(f.first);
    if (Scrollable.maybeOf(context) != null) await Scrollable.ensureVisible(context, alignment: alignment);
    await settle();
  }

  Future<void> tap(Finder f) async {
    await settle();
    expect(f, findsWidgets, reason: 'nothing to tap: $f');
    final r = tester.getRect(f.first);
    // hidden by the screen edge, or by the area it scrolls in (a dialog's body)
    var view = Offset.zero & _size;
    // the nearest Scrollable comes first
    final scrollable = find.ancestor(of: f.first, matching: find.byType(Scrollable));
    if (scrollable.evaluate().isNotEmpty) {
      final box = tester.renderObject<RenderBox>(scrollable.first);
      view = view.intersect(box.localToGlobal(Offset.zero) & box.size);
    }
    if (r.top < view.top || r.bottom > view.bottom) await reveal(f);
    await tester.tap(f.first, warnIfMissed: false);
    await settle();
  }

  Future<void> type(Finder field, String text) async {
    final input = find.descendant(of: field, matching: find.byType(EditableText));
    await tester.enterText(input.first, text);
    await settle();
  }

  /// Captures the screen; [crop] defaults to all of it.
  Future<_Shot> shot({Rect? crop, List<(int, Rect)> marks = const [], Map<int, AxisDirection> badgeAt = const {}}) async {
    await settle();
    final screen = Offset.zero & _size;
    final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: _shotRatio)))!;
    if (_raw) await _dump(image);
    return _Shot(image, (crop ?? screen).intersect(screen), [for (final (n, r) in marks) (n, r.intersect(screen))], badgeAt);
  }

  var _dumped = 0;

  /// Saves the whole screen to `<out>/raw/`, to check a run.
  Future<void> _dump(ui.Image image) async {
    final data = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
    final dir = Directory('$_out/raw')..createSync(recursive: true);
    File('${dir.path}/${(++_dumped).toString().padLeft(2, '0')}.png').writeAsBytesSync(data.buffer.asUint8List());
  }

  Future<void> closeDialogs() async {
    for (var i = 0; i < 4 && find.byType(Dialog).evaluate().isNotEmpty; i++) {
      Navigator.of(tester.element(find.byType(Dialog).last)).pop();
      await settle();
    }
  }
}

/// Drives the app through the kế toán's work and keeps every screen the pages need, by name.
Future<Map<String, _Shot>> _capture(WidgetTester tester) async {
  final shots = <String, _Shot>{};
  final cam = _Cam(tester);
  await cam.open(_demo());
  final state = cam.state;

  // ---- signing in: "Quản trị viên" asks for the federation account
  state.go(AppPage.admin);
  await cam.settle();
  final login = _field('Tên tài khoản hoặc email');
  final password = _field('Mật khẩu');
  await cam.type(login, _accountant);
  await cam.type(password, FakeRepository.password);
  final signIn = find.descendant(of: find.byType(AccessGate), matching: _btn('Đăng nhập'));
  shots['login'] = await cam.shot(
    crop: cam.union([find.text('Đăng nhập liên đoàn'), signIn, find.text('Quên mật khẩu?')], pad: 40),
    marks: [
      (1, cam.rect(login, pad: 3)),
      (2, cam.rect(password, pad: 3)),
      (3, cam.rect(signIn, pad: 3)),
      (4, cam.rect(find.text('Quên mật khẩu?'), pad: 4)),
    ],
  );
  await cam.tap(signIn);
  state.go(AppPage.admin);
  await cam.settle();
  expect(state.isStaff, isTrue, reason: 'the kế toán did not sign in');

  // ---- the admin page: what waits, the tabs
  final nav = find.descendant(of: find.byType(Sidebar), matching: find.text('Quản trị viên'));
  final tabs = cam.rect(_key('admin-tab:$_kTabExams'), pad: 0);
  shots['admin'] = await cam.shot(crop: Rect.fromLTRB(0, 0, _desktop.width, tabs.bottom + 60), marks: [
    (1, cam.rect(find.ancestor(of: nav, matching: find.byType(InkWell)).first)),
    (2, cam.rect(_key('admin-todo'))),
    (3, cam.rect(find.ancestor(of: find.descendant(of: _key('admin-todo'), matching: find.textContaining('Mở')).first, matching: find.byType(InkWell)).first, pad: 3)),
    (4, cam.rect(_key('admin-tab:$_kTabExams'))),
  ], badgeAt: const {3: AxisDirection.left});

  // ---- belt exams tab: the proposed exam
  await cam.tap(_key('admin-tab:$_kTabExams'));
  final examsPanel = _panelOf(find.text('Xác nhận kỳ thi thăng đai')).first;
  await cam.reveal(find.text('Xác nhận kỳ thi thăng đai'), alignment: 0);
  final newRow = _rowOf(_examNewName, 'Danh sách');
  shots['exams'] = await cam.shot(crop: cam.rect(examsPanel, pad: 12), marks: [
    (1, cam.rect(find.byType(SegmentedButton<ExamStatus?>))),
    (2, cam.rect(find.descendant(of: newRow, matching: find.text(_examNewName)), pad: 8)),
    (3, cam.rect(_btnIn(newRow, 'Xác nhận kỳ thi'))),
    (4, cam.rect(_btnIn(newRow, 'Không duyệt'))),
    (5, cam.rect(_btnIn(newRow, 'Danh sách'))),
  ]);

  // ---- confirming it
  await cam.tap(_btnIn(newRow, 'Xác nhận kỳ thi'));
  await cam.type(_field('Số quyết định'), '15/QĐ-LĐKRT');
  shots['confirm'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_field('Số quyết định'))),
    (2, cam.rect(_field('Hạn gửi file kết quả (hết ngày) *'))),
    (3, cam.rect(_field('Ghi chú gửi câu lạc bộ'))),
    (4, cam.rect(find.descendant(of: _dialog(), matching: _btn('Xác nhận kỳ thi')))),
  ]);
  await cam.closeDialogs();

  // ---- the confirmed exam: judging board
  await cam.tap(find.textContaining('Đã xác nhận ('));
  await cam.tap(_key('exam-board:$_examDone'));
  shots['board'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('exam-board-number'), _key('exam-board-date'), _key('exam-board-request-date')], pad: 8)),
    (2, cam.rect(_key('exam-board-pick'))),
    (3, cam.union([_key('exam-board-name:0'), _key('exam-board-role:2')], pad: 8)),
    (4, cam.rect(_key('exam-board-add'))),
    (5, cam.rect(_key('exam-board-preview'))),
  ]);
  await cam.closeDialogs();

  // ---- fees
  final doneRow = _rowOf(_examDoneName, 'Lệ phí thăng đai');
  await cam.tap(_btnIn(doneRow, 'Lệ phí thăng đai'));
  shots['fees'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(find.descendant(of: _dialog(), matching: find.byType(AppTable)))),
    (2, cam.rect(_btn('Xác nhận đã nộp đủ'))),
    (3, cam.rect(_btn('Đã nộp · Hủy'))),
  ]);
  await cam.closeDialogs();

  // ---- the exam page: the four papers
  state.openExam(_examDone);
  await cam.resize(const Size(1440, 1500));
  final step1 = _panelOf(find.text('1. Đơn đăng ký thi thăng đai')).first;
  final step2 = _panelOf(_key('exam-plan')).first;
  final step3 = _panelOf(find.text('3. Kết quả thi đai')).first;
  final step4 = _panelOf(_key('exam-decision')).first;
  await cam.reveal(find.text('1. Đơn đăng ký thi thăng đai'), alignment: 0);
  shots['examPage'] = await cam.shot(crop: cam.union([step1, step2, step3, step4], pad: 14), marks: [
    (1, cam.rect(step1, pad: 2)),
    (2, cam.union([_key('exam-board-open'), _btn('Gửi quyết định tổ chức')], pad: 8)),
    (3, cam.rect(step3, pad: 2)),
    (4, cam.rect(_key('exam-send-decision'))),
  ]);

  // ---- grading
  state.go(AppPage.admin);
  await cam.settle();
  await cam.tap(_key('admin-tab:$_kTabExams'));
  await cam.tap(find.textContaining('Đã xác nhận ('));
  await cam.resize(const Size(1200, 1000));
  await cam.tap(_key('exam-grade:$_examDone'));
  await cam.reveal(find.text('File kết quả câu lạc bộ gửi (1)'), alignment: 0);
  await cam.tap(_key('grade:x5:top'));
  await cam.tap(_key('grade:x3:runnerUp'));
  await cam.tap(_key('grade:x2:failed'));
  await cam.reveal(find.text('File kết quả câu lạc bộ gửi (1)'), alignment: 0);
  shots['grade'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(find.descendant(of: _dialog(), matching: find.text('File kết quả câu lạc bộ gửi (1)')), pad: 10)),
    (2, cam.rect(_key('grade-club'))),
    (3, cam.rect(_key('grade-row:x5'), pad: 3)),
    (4, cam.rect(_key('grade-all-passed'))),
    (5, cam.rect(_key('grade-save'))),
  ]);
  await cam.tap(_key('grade-all-passed'));
  await cam.tap(_key('grade-save'));
  await cam.settle();
  await cam.reveal(find.text('Các bước'), alignment: 0);
  final stepsBox = _boxOf(find.text('Các bước')).first;
  final stepsRect = cam.rect(stepsBox, pad: 14);
  // the top padding would show the dialog's header over the box; the bottom leaves room for the numbers
  shots['gradeSteps'] = await cam.shot(crop: Rect.fromLTRB(stepsRect.left, stepsRect.top + 20, stepsRect.right, stepsRect.bottom + 8), marks: [
    (1, cam.rect(_key('grade-export-decision'))),
    (2, cam.rect(_key('grade-send-decision'))),
    (3, cam.rect(_key('grade-publish'))),
  ], badgeAt: const {1: AxisDirection.down, 2: AxisDirection.down, 3: AxisDirection.down});

  // ---- sending the recognition decision
  await cam.tap(_key('grade-send-decision'));
  shots['send'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('decision-copy:signed'), _key('decision-copy:generated')], pad: 8)),
    (2, cam.union([_key('decision-no'), _key('decision-date')], pad: 10)),
    (3, cam.rect(_key('decision-send'))),
  ]);
  await cam.closeDialogs();
  await cam.closeDialogs();

  // ---- writing the results into the profiles (as "4. Cập nhật thành tích vào hồ sơ" does)
  await state.publishExamResults(_examDone);
  await cam.settle();
  await cam.tap(find.textContaining('Đã có kết quả ('));
  await cam.tap(_key('exam-grade:$_examDone'));
  final doneSteps = _boxOf(find.text('Các bước')).first;
  shots['completed'] = await cam.shot(crop: cam.union([doneSteps, find.byType(AppNotice).first], pad: 14), marks: [
    (1, cam.rect(_key('grade-print-certs'))),
    (2, cam.rect(_key('grade-print-honors'))),
    (3, cam.rect(_key('grade-unpublish'))),
  ]);

  // ---- printing the belt certificates
  await cam.resize(const Size(1200, 820));
  await cam.tap(_key('grade-print-certs'));
  await cam.reveal(find.ancestor(of: _key('exam-print-decision-no'), matching: find.byType(AppField)).first, alignment: 0);
  shots['print'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('exam-print-decision-no'), _key('exam-print-decision-date')], pad: 10)),
    (2, cam.union([_key('exam-print-issued'), _key('exam-print-at')], pad: 10)),
    (3, cam.rect(_key('exam-series'), pad: 4)),
    (4, cam.rect(_key('exam-print-all'))),
    (5, cam.rect(_key('exam-print-layout'))),
    (6, cam.rect(_key('exam-print-test'))),
    (7, cam.rect(_key('exam-print-go'))),
  ]);
  await cam.resize(const Size(1200, 1100));
  await cam.tap(_key('exam-print-layout'));
  // the form picture and the printer offset sit at the bottom of the controls
  await cam.reveal(find.descendant(of: _dialog(), matching: find.textContaining('Dọc (')), alignment: 1);
  shots['layout'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('certificate-form-pick'))),
    // only the part of the page the dialog shows, below its header
    (2, cam.rect(_key('certificate-canvas'), pad: 2).intersect(cam.rect(find.descendant(of: _dialog(), matching: find.byType(Scrollable)).first))),
    (3, cam.union([
      find.descendant(of: _dialog(), matching: find.textContaining('Độ lệch máy in')),
      find.descendant(of: _dialog(), matching: find.textContaining('Dọc (')),
    ], pad: 6)),
    (4, cam.rect(_key('certificate-layout-save'))),
  ], badgeAt: const {1: AxisDirection.left, 3: AxisDirection.left});
  await cam.closeDialogs();
  await cam.closeDialogs();
  await cam.closeDialogs();

  // ---- the electronic copy, from a member's profile
  await cam.resize(_desktop);
  final code = state.certificates.firstWhere((c) => c.forBelt && c.athleteId == 'm5').code;
  showAthleteDetail(tester.element(find.byType(Scaffold).first), state.athleteById('m5')!);
  await cam.settle();
  await cam.tap(_key('ecert:$code'));
  for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
    await cam.settle();
  }
  shots['ecert'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('ecert-kind:belt'), pad: 10)),
    (2, cam.rect(_key('ecert-no-form'), pad: 4)),
    (3, cam.rect(_key('ecert-form-setup'))),
    (4, cam.union([_key('ecert-jpg'), _key('ecert-pdf')], pad: 8)),
  ]);
  await cam.closeDialogs();
  await cam.closeDialogs();

  // ---- tournaments: the access a master gives
  await state.signOut();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
  await cam.settle();
  await cam.tap(_key('admin-tab:$_kTabTournaments'));
  final masterRow = _rowOf(_tournamentName, 'Quyền truy cập');
  await cam.tap(_btnIn(masterRow, 'Quyền truy cập'));
  final grantText = find.descendant(of: _dialog(), matching: find.textContaining(_accountant)).first;
  final dialogRect = cam.rect(_dialog(), pad: 0);
  final textRect = cam.rect(grantText, pad: 0);
  shots['access'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, Rect.fromLTRB(dialogRect.left + 14, textRect.top - 14, dialogRect.right - 14, textRect.bottom + 30)),
  ]);
  await cam.closeDialogs();

  // ---- tournaments as the kế toán with "Xem và sửa"
  await state.signOut();
  await state.signIn(_accountant, FakeRepository.password);
  state.go(AppPage.admin);
  await cam.settle();
  await cam.tap(_key('admin-tab:$_kTabTournaments'));
  final row = _rowOf(_tournamentName, 'Xuất thẻ');
  shots['tournaments'] = await cam.shot(crop: cam.rect(_panelOf(row).first, pad: 12), marks: [
    (1, cam.rect(find.descendant(of: row, matching: find.textContaining('Quyền của bạn')), pad: 6)),
    (2, cam.rect(_key('tournament-exports:t1'))),
    (3, cam.rect(_btnIn(row, 'Xuất thẻ'))),
    (4, cam.rect(_btnIn(row, 'Kết quả & trao huy chương'))),
    (5, cam.rect(_btnIn(row, 'Chỉnh sửa'))),
  ], badgeAt: const {1: AxisDirection.right, 2: AxisDirection.down, 3: AxisDirection.down, 4: AxisDirection.down, 5: AxisDirection.down});

  // ---- "Danh sách tổng đăng ký"
  await cam.resize(const Size(1500, 1500));
  final overview = _key('tournament-overview');
  final regTitle = find.textContaining('Danh sách tổng đăng ký');
  await cam.reveal(regTitle, alignment: 0);
  final regPanel = _panelOf(overview).first;
  final dropdowns = find.descendant(of: regPanel, matching: find.byType(AppDropdown<String?>));
  // from the title down to the first export row: page 20 shows the exports whole
  final firstExport = find.descendant(of: overview, matching: _key('tournament-export:athletes'));
  final top = cam.union([regTitle, overview], pad: 22);
  shots['overview'] = await cam.shot(crop: Rect.fromLTRB(top.left, top.top, top.right, cam.rect(firstExport).bottom + 18), marks: [
    (1, cam.rect(regTitle, pad: 8)),
    (2, cam.union([dropdowns.at(0), dropdowns.at(1)], pad: 6)),
    (3, cam.union([find.text('Đơn vị tham gia'), find.text('Danh sách có chữ ký')], pad: 30)),
    (4, cam.union([find.descendant(of: overview, matching: find.text('Xuất danh sách')), firstExport], pad: 8)),
  ], badgeAt: const {1: AxisDirection.right});

  // ---- the exports
  await cam.resize(const Size(1200, 900));
  await cam.reveal(_key('tournament-exports:t1'));
  await cam.tap(_key('tournament-exports:t1'));
  shots['exports'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_inDialog(_key('tournament-export:athletes')), pad: -3)),
    (2, cam.rect(_inDialog(_key('tournament-export:units')), pad: -3)),
    (3, cam.rect(_inDialog(_key('tournament-export:results')), pad: -3)),
    (4, cam.rect(_inDialog(_key('tournament-export:officials')), pad: -3)),
    (5, cam.rect(_inDialog(_key('tournament-export:set')), pad: -3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.left, 5: AxisDirection.left});
  await cam.closeDialogs();

  // ---- results and certificates
  await cam.resize(const Size(1200, 1060));
  await cam.tap(_btnIn(_rowOf(_tournamentName, 'Xuất thẻ'), 'Kết quả & trao huy chương'));
  final category = _field('Nội dung');
  final podium = _btn('Mở màn hình 2 (bục trao huy chương)');
  final cr = cam.rect(category, pad: 0);
  final pr = cam.rect(podium, pad: 0);
  shots['results'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(category)),
    (2, Rect.fromLTRB(cr.left - 6, cr.bottom + 8, cr.right + 6, pr.top - 10)),
    (3, cam.rect(podium)),
    (4, cam.rect(_key('results-publish'))),
    (5, cam.rect(_key('results-print-forms'))),
    (6, cam.rect(_key('results-export'))),
  ]);
  await cam.resize(const Size(1200, 860));
  await cam.tap(_key('results-print-forms'));
  for (var i = 0; i < 10 && find.byKey(const ValueKey('certificate-print-marks-loading')).evaluate().isNotEmpty; i++) {
    await cam.settle();
  }
  await cam.reveal(find.descendant(of: _dialog(), matching: _field('Nội dung')), alignment: 0);
  shots['forms'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(find.descendant(of: _dialog(), matching: _field('Nội dung')))),
    (2, cam.rect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('certificate-printed:')), pad: 4)),
    (3, cam.rect(_key('certificate-print-all'), pad: 4)),
    (4, cam.rect(_key('certificate-layout'))),
    (5, cam.rect(_key('certificate-test-page'))),
    (6, cam.rect(_key('certificate-print-go'))),
  ], badgeAt: const {3: AxisDirection.left});
  await cam.closeDialogs();
  await cam.closeDialogs();

  // ---- medal standings on "Giải đấu"
  state.go(AppPage.tournaments);
  await cam.resize(const Size(1200, 900));
  final tally = _key('medal-tally');
  await cam.reveal(tally, alignment: 0);
  final tr = cam.rect(tally, pad: 0);
  shots['tally'] = await cam.shot(crop: Rect.fromLTRB(tr.left - 14, tr.top - 14, tr.right + 14, tr.bottom - 12), marks: [
    (1, cam.rect(find.byType(MedalTallyTable), pad: 4)),
    (2, cam.rect(find.byType(ExportButtons))),
    (3, cam.rect(_key('medal-tally-project'))),
  ]);
  return shots;
}

const _kTabExams = 'Thi thăng đai';
const _kTabTournaments = 'Giải đấu';

// ------------------------------------------------------------------ pages

class _Spec {
  final String file;
  final String kicker;
  final String title;
  final IconData icon;
  final List<String> steps;
  final String? note;
  final bool warning;
  final _Shot? shot;
  final Widget? body;

  const _Spec({
    required this.file,
    required this.kicker,
    required this.title,
    required this.icon,
    this.steps = const [],
    this.note,
    this.warning = false,
    this.shot,
    this.body,
  });
}

const _partA = 'Phần A · Thi thăng đai';
const _partB = 'Phần B · Giải đấu (khi được cấp quyền)';

List<_Spec> _pages(Map<String, _Shot> s) => [
      _Spec(
        file: 'bia',
        kicker: 'Liên đoàn Karate tỉnh Lâm Đồng · karatelamdong.com',
        title: 'Hướng dẫn công việc của Văn phòng Liên đoàn',
        icon: Icons.menu_book_rounded,
        body: const _Contents(),
      ),
      _Spec(
        file: 'dang-nhap',
        kicker: 'Bắt đầu',
        title: 'Đăng nhập tài khoản Văn phòng Liên đoàn',
        icon: Icons.login_rounded,
        shot: s['login'],
        steps: const [
          'Mở **karatelamdong.com/quan-tri** (hoặc bấm **"Đăng nhập · Đăng ký"** ở cuối thanh bên trái). Nhập **tên tài khoản** Văn phòng Liên đoàn.',
          'Nhập **mật khẩu**.',
          'Bấm **"Đăng nhập"**.',
          'Quên mật khẩu: **admin Liên đoàn đặt lại** cho bạn (liên đoàn không lưu mật khẩu). Bấm "Quên mật khẩu?" để xem số liên hệ.',
        ],
        note: 'Để yên **30 phút**, trang tự đăng xuất để bảo vệ dữ liệu. Phút cuối có thanh đếm ngược: bấm "Tiếp tục làm việc" để ở lại.',
      ),
      _Spec(
        file: 'viec-can-xu-ly',
        kicker: 'Bắt đầu',
        title: 'Trang Quản trị viên và "Việc cần xử lý"',
        icon: Icons.checklist_rounded,
        shot: s['admin'],
        steps: const [
          'Vào mục **"Quản trị viên"** ở thanh bên trái.',
          '**"Việc cần xử lý"** liệt kê việc đang chờ Văn phòng Liên đoàn: hồ sơ Trưởng CLB chờ xác thực, kỳ thi chờ xác nhận, kỳ thi có file kết quả cần chấm, CLB chưa xác nhận lệ phí thi.',
          'Bấm **"Mở"** ở một dòng để chuyển thẳng tới tab cần làm.',
          'Các tab của Văn phòng Liên đoàn: **"Thi thăng đai"**, "Xác thực Trưởng CLB", "Ban chấp hành"… Tab "Giải đấu" chỉ hiện khi bạn được cấp quyền một giải (Phần B).',
        ],
        note: 'Hết việc, khung hiện dòng xanh **"Không có việc nào đang chờ"**.',
      ),
      const _Spec(
        file: 'quy-trinh-thi-dai',
        kicker: _partA,
        title: 'Quy trình một kỳ thi thăng đai',
        icon: Icons.account_tree_outlined,
        body: _Flow(),
      ),
      _Spec(
        file: 'xac-nhan-ky-thi',
        kicker: _partA,
        title: 'Tab "Thi thăng đai": kỳ thi CLB đề nghị',
        icon: Icons.workspace_premium_outlined,
        shot: s['exams'],
        steps: const [
          'Chọn nhóm kỳ thi: **"Chờ xác nhận"** (CLB mới đề nghị), "Đã xác nhận", "Đã có kết quả", "Không duyệt", "Tất cả".',
          'Mỗi dòng ghi CLB tổ chức, ngày thi, địa điểm, số thí sinh, số đơn và file kết quả đã gửi.',
          'Chờ CLB gửi **Tờ trình** (CLB gửi sau khi chốt danh sách), rồi mới bấm **"Xác nhận kỳ thi"** (trang sau).',
          'Chưa đạt: bấm **"Không duyệt"** và ghi lý do; CLB nhận thông báo kèm lý do.',
          'Bấm **"Danh sách"** để mở trang kỳ thi: xem **Tờ trình** và danh sách thí sinh CLB gửi.',
        ],
        note: 'Chỉ **xác nhận kỳ thi** và **cấp quyết định tổ chức thi** khi CLB **đã gửi Tờ trình**: tờ trình gửi sau khi chốt danh sách nên số thí sinh mới chính xác.',
      ),
      _Spec(
        file: 'xac-nhan-hop-thoai',
        kicker: _partA,
        title: 'Xác nhận kỳ thi và hạn gửi kết quả',
        icon: Icons.verified_outlined,
        shot: s['confirm'],
        steps: const [
          'Nhập **số quyết định** tổ chức kỳ thi (nếu đã có).',
          'Chọn **hạn gửi file kết quả**: CLB gửi file kết quả thi tới hết ngày này (mặc định 7 ngày sau ngày thi).',
          'Ghi chú gửi CLB (không bắt buộc).',
          'Bấm **"Xác nhận kỳ thi"**: danh sách dự thi được chốt và CLB nhận thông báo.',
        ],
        note: 'Đổi hạn sau này: nút **"Hạn gửi kết quả"** trên dòng kỳ thi đã xác nhận.',
      ),
      _Spec(
        file: 'ban-giam-khao',
        kicker: _partA,
        title: 'Quyết định thành lập Ban giám khảo',
        icon: Icons.groups_rounded,
        shot: s['board'],
        steps: const [
          'Lập khi CLB đã gửi **Tờ trình** và kỳ thi đã xác nhận. Bấm **"QĐ Ban giám khảo"** trên dòng kỳ thi. Nhập **số quyết định**; **ngày ra quyết định** và **ngày Tờ trình** của CLB đã điền sẵn, sửa nếu cần.',
          '**"Chọn từ BCH"** điền nhanh một người trong Ban chấp hành.',
          'Mỗi dòng: Ông/Bà, họ tên, chức vụ, vai trò (Trưởng ban, Phó ban, Ủy viên, Thư ký).',
          '**"Thêm thành viên"** (tối đa 15 người).',
          'Bấm **"Lưu & tạo quyết định"**: xem trước, rồi **In**, **Tải Word**, **Tải PDF** hoặc **"Gửi bản tự tạo"** cho CLB.',
        ],
        note: 'Trang web **không in con dấu và chữ ký**: in ra, ký, đóng dấu rồi gửi bản đã ký ở bước 2 trang kỳ thi.',
      ),
      _Spec(
        file: 'trang-ky-thi',
        kicker: _partA,
        title: 'Trang kỳ thi: bốn bước giấy tờ',
        icon: Icons.description_outlined,
        shot: s['examPage'],
        steps: const [
          '**1. Đơn đăng ký**: Tờ trình và đơn có chữ ký CLB gửi. Bấm vào file để xem hoặc tải.',
          '**2. Quyết định tổ chức**: **"Ban giám khảo & quyết định"** (khi chưa lập: "Tạo quyết định Ban giám khảo"), và **"Gửi quyết định tổ chức"** để gửi bản đã ký cho CLB.',
          '**3. Kết quả thi đai**: file CLB gửi từ nơi thi, và nút **"Chấm kết quả"**.',
          '**4. Quyết định công nhận**: **"Gửi quyết định công nhận"** sau khi chấm.',
        ],
        note: 'Quyết định gửi cho CLB đang chọn ở **thanh CLB phía trên** trang; chọn "Tất cả" để gửi mọi CLB.',
      ),
      _Spec(
        file: 'le-phi-thi-dai',
        kicker: _partA,
        title: 'Xác nhận lệ phí thi thăng đai',
        icon: Icons.payments_outlined,
        shot: s['fees'],
        steps: const [
          'Bấm **"Lệ phí thăng đai"** trên dòng kỳ thi: bảng liệt kê từng CLB, số thí sinh và số đạt.',
          'CLB đã nộp đủ: bấm **"Xác nhận đã nộp đủ"** rồi xác nhận lần nữa.',
          'Xác nhận nhầm: bấm **"Đã nộp · Hủy"**.',
        ],
        note: '**Mã QR** trên giấy chứng nhận đai của một CLB **chỉ hợp lệ sau khi Văn phòng Liên đoàn xác nhận lệ phí** của CLB đó.',
        warning: true,
      ),
      _Spec(
        file: 'cham-ket-qua',
        kicker: _partA,
        title: 'Chấm kết quả từng thí sinh',
        icon: Icons.fact_check_outlined,
        shot: s['grade'],
        steps: const [
          'Bấm **"Chấm kết quả"** (dòng kỳ thi đã xác nhận). Mở **file kết quả CLB gửi** để đối chiếu.',
          'Tìm theo tên, lọc theo **câu lạc bộ** hoặc theo kết quả.',
          'Bấm kết quả cho từng thí sinh: **Đạt, Không đạt, Thủ khoa, Á khoa**. Bấm lại lần nữa để trả về "Chờ kết quả". Dòng vàng là chưa lưu.',
          '**"Đánh dấu Đạt"** cho mọi thí sinh còn chờ kết quả.',
          'Bấm **"Lưu n kết quả"**.',
        ],
        note: 'Cấp **kiểm tra** (Kiểm tra đai đỏ, Kiểm tra đai nâu lần 2) đạt thì ghi "Đạt", **không cấp giấy, không đổi đai**.',
      ),
      _Spec(
        file: 'quyet-dinh-cong-nhan',
        kicker: _partA,
        title: 'Quyết định công nhận và cập nhật hồ sơ',
        icon: Icons.upgrade_rounded,
        shot: s['gradeSteps'],
        steps: const [
          '**"2. Xuất quyết định"**: xem trước quyết định công nhận theo mẫu liên đoàn kèm phụ lục danh sách, **Tải Word / PDF**, in ra, ký và đóng dấu.',
          '**"3. Gửi quyết định"** cho CLB tổ chức (trang sau).',
          '**"4. Cập nhật thành tích vào hồ sơ"**: ghi đai mới vào hồ sơ võ sinh đạt, cấp giấy chứng nhận có mã QR và kết thúc kỳ thi.',
        ],
        note: 'Các bước này chỉ bấm được khi kết quả **đã lưu**.',
      ),
      _Spec(
        file: 'gui-quyet-dinh',
        kicker: _partA,
        title: 'Gửi quyết định công nhận cho CLB',
        icon: Icons.upload_file_rounded,
        shot: s['send'],
        steps: const [
          'Chọn bản gửi: **bản đã ký và đóng dấu** (ảnh chụp hoặc bản quét) hoặc **file tự tạo chưa ký**.',
          'Nhập **số quyết định** và **ngày ký** ghi trên bản đã ký: giấy chứng nhận in lại các thông tin này.',
          'Bấm **"Chọn file và gửi"** (hoặc "Gửi file tự tạo").',
        ],
        note: 'CLB xem quyết định ở mục 4 trang Thi thăng đai. Kỳ thi của liên đoàn: quyết định gửi cho mọi CLB.',
      ),
      _Spec(
        file: 'ket-qua-va-in-giay',
        kicker: _partA,
        title: 'Sau khi cập nhật: "Kết quả & in giấy"',
        icon: Icons.print_outlined,
        shot: s['completed'],
        steps: const [
          '**"5. In giấy chứng nhận"** thăng đai lên phôi của liên đoàn.',
          '**"In giấy khen thủ khoa"** (khi kỳ thi có Thủ khoa). Á khoa chỉ có dòng "Danh hiệu: Á khoa" trên giấy chứng nhận.',
          '**"Hủy cập nhật vào hồ sơ"**: dùng khi cập nhật nhầm. Đai trở về như trước kỳ thi, giấy chứng nhận bị thu hồi, kỳ thi mở lại để chấm.',
        ],
        note: 'Kỳ thi đã có kết quả mở lại từ nút **"Kết quả & in giấy"** trên dòng kỳ thi.',
      ),
      _Spec(
        file: 'in-giay-chung-nhan',
        kicker: _partA,
        title: 'In giấy chứng nhận thăng đai lên phôi',
        icon: Icons.local_printshop_outlined,
        shot: s['print'],
        steps: const [
          '**Số và ngày quyết định công nhận** (lấy sẵn từ bản đã ký đã gửi).',
          '**Ngày cấp** và **"Tại (at)"** (mặc định Lâm Đồng).',
          '**Số giấy tiếp theo** của năm: đặt một lần theo sổ của liên đoàn ("Đổi số"). Giấy in lần đầu nhận số mới; in lại giữ số cũ.',
          'Lọc theo cấp đai, **chọn những người cần in**.',
          '**"Căn chỉnh vị trí in"** (trang sau).',
          '**"In trang thử"** trên giấy trắng để kiểm tra vị trí.',
          'Bấm **"In n giấy"**.',
        ],
        note: 'Khi in: khổ **A4**, tỷ lệ **100 %**, lề **"Không"**.',
      ),
      _Spec(
        file: 'can-chinh-vi-tri-in',
        kicker: _partA,
        title: 'Căn chỉnh vị trí in và ảnh phôi',
        icon: Icons.tune_rounded,
        shot: s['layout'],
        steps: const [
          '**"Tải ảnh phôi"**: ảnh phôi trắng (**không chữ ký, không con dấu**) để canh chữ; ảnh này cũng làm nền bản điện tử.',
          'Kéo từng dòng trên trang, hoặc dùng nút và phím mũi tên (0,5 mm; giữ Shift: 2 mm). Chỉnh cỡ chữ, độ rộng, căn trái/giữa.',
          '**Độ lệch máy in** của máy này: lưu ngay, riêng từng máy tính.',
          'Bấm **"Lưu cho liên đoàn"**: vị trí dùng chung cho mọi máy.',
        ],
      ),
      _Spec(
        file: 'ban-dien-tu',
        kicker: _partA,
        title: 'Giấy chứng nhận bản điện tử',
        icon: Icons.download_rounded,
        shot: s['ecert'],
        steps: const [
          'Mở hồ sơ võ sinh ở **"Hồ sơ thành viên"**; ở giấy chứng nhận cấp qua kỳ thi, bấm **nút tải** cạnh nút mã QR. Thủ khoa chọn thêm được giấy khen.',
          'Chưa có ảnh phôi thì chưa tạo được bản điện tử.',
          'Văn phòng Liên đoàn bấm **"Tải ảnh phôi"** một lần cho mỗi loại giấy, rồi "Lưu cho liên đoàn".',
          'Có phôi: tải **ảnh JPG** hoặc **PDF A4**.',
        ],
        note: 'Chỉ Văn phòng Liên đoàn, tổng thư ký, chủ tịch và admin Liên đoàn tải được bản điện tử. Giấy bị thu hồi in chữ **"ĐÃ THU HỒI"**; chưa xác nhận lệ phí in **"CHƯA CÓ HIỆU LỰC"**.',
      ),
      _Spec(
        file: 'quyen-giai-dau',
        kicker: _partB,
        title: 'Xin cấp quyền một giải đấu',
        icon: Icons.admin_panel_settings_outlined,
        shot: s['access'],
        steps: const [
          'Văn phòng Liên đoàn **không tự có quyền giải đấu**. Nhờ **admin Liên đoàn** hoặc **thư ký giải** của giải đó: tab "Giải đấu", nút **"Quyền truy cập"** trên dòng giải, rồi chọn mức cho tài khoản Văn phòng Liên đoàn.',
          '**"Chỉ xem"**: xem đăng ký, kết quả, xuất danh sách.',
          '**"Xem và sửa"**: thêm sửa nội dung đăng ký, nhập kết quả, in giấy chứng nhận, cập nhật vào hồ sơ.',
        ],
        note: '**Lệ phí giải đấu** do admin Liên đoàn và thư ký giải xác nhận; Văn phòng Liên đoàn không thấy phần lệ phí của giải.',
        warning: true,
      ),
      _Spec(
        file: 'tab-giai-dau',
        kicker: _partB,
        title: 'Tab "Giải đấu" khi đã được cấp quyền',
        icon: Icons.emoji_events_outlined,
        shot: s['tournaments'],
        steps: const [
          'Dòng giải ghi **"Quyền của bạn"**: Chỉ xem hoặc Xem và sửa.',
          '**"Xuất danh sách"**: VĐV, đơn vị, cán bộ, kết quả, file cho phần mềm SET.',
          '**"Xuất thẻ"** VĐV và cán bộ khổ A6.',
          '**"Kết quả & trao huy chương"** (quyền Xem và sửa).',
          '**"Chỉnh sửa"** thông tin giải, nội dung thi đấu, ảnh và phôi thẻ (quyền Xem và sửa).',
        ],
      ),
      _Spec(
        file: 'tong-dang-ky',
        kicker: _partB,
        title: 'Danh sách tổng đăng ký',
        icon: Icons.groups_outlined,
        shot: s['overview'],
        steps: const [
          'Phần **"Danh sách tổng đăng ký"** nằm dưới danh sách giải.',
          'Chọn **giải đấu** và **câu lạc bộ** cần xem.',
          '**Tổng quan giải**: số đơn vị, VĐV nam nữ, lượt thi đấu, cán bộ, đăng ký muộn, danh sách có chữ ký. Bên dưới: đơn vị chưa có cán bộ và số lượt theo từng nội dung.',
          '**"Xuất danh sách"** ngay trong phần tổng quan.',
        ],
      ),
      _Spec(
        file: 'xuat-danh-sach',
        kicker: _partB,
        title: 'Xuất danh sách của giải',
        icon: Icons.file_download_outlined,
        shot: s['exports'],
        steps: const [
          '**Vận động viên**: theo đơn vị, Kata trước Kumite, đồng đội gộp chung.',
          '**Tên các đơn vị** tham gia giải.',
          '**Kết quả thi đấu** (Vàng, Bạc, Đồng, Đồng) theo thứ tự đã nhập kết quả.',
          '**Cán bộ đơn vị**: mỗi cán bộ một dòng, gộp theo đơn vị.',
          '**File CSV cho phần mềm SET**: nội dung, VĐV, cán bộ (nhập theo đúng thứ tự này).',
        ],
        note: 'Mỗi danh sách xem trước rồi tải **Excel, Word hoặc PDF**.',
      ),
      _Spec(
        file: 'ket-qua-giai',
        kicker: _partB,
        title: 'Kết quả & trao huy chương',
        icon: Icons.military_tech_outlined,
        shot: s['results'],
        steps: const [
          'Chọn **nội dung** thi đấu (số trong ngoặc: đã nhập bao nhiêu trên 4 hạng).',
          'Chọn VĐV (hoặc đội) cho **Vàng, Bạc, Đồng, Đồng**.',
          '**Màn hình 2**: chiếu bục trao huy chương lên máy chiếu (kéo cửa sổ sang màn hình thứ hai, bấm F11).',
          '**"Cập nhật thành tích vào hồ sơ"**: ghi huy chương vào hồ sơ và cấp giấy chứng nhận có mã QR.',
          '**"In lên phôi"** (trang sau).',
          '**"Xuất kết quả"**: bảng kết quả thi đấu.',
        ],
        note: 'Cập nhật nhầm: **"Hủy cập nhật vào hồ sơ"** gỡ huy chương khỏi hồ sơ và thu hồi giấy; mã QR đã in vẫn dùng lại khi cập nhật lại.',
      ),
      _Spec(
        file: 'in-len-phoi-giai',
        kicker: _partB,
        title: 'In giấy chứng nhận của giải lên phôi',
        icon: Icons.local_printshop_outlined,
        shot: s['forms'],
        steps: const [
          'Lọc theo **nội dung** (thứ tự như bảng kết quả).',
          'Giấy **đã in** không được chọn sẵn và ghi giờ in; "Bỏ đánh dấu đã in" để in lại.',
          'Chọn những giấy cần in.',
          '**"Căn chỉnh vị trí in"** theo phôi của giải.',
          '**"In trang thử"**.',
          'Bấm **"In n giấy"**: các giấy được đánh dấu đã in trên mọi máy.',
        ],
        note: 'Khi in: khổ **A4 ngang**, tỷ lệ **100 %**, lề **"Không"**.',
      ),
      _Spec(
        file: 'tong-sap-huy-chuong',
        kicker: _partB,
        title: 'Tổng sắp huy chương',
        icon: Icons.leaderboard_outlined,
        shot: s['tally'],
        steps: const [
          'Trang **"Giải đấu"** có bảng **tổng sắp huy chương** theo đơn vị: xếp theo số Vàng, rồi Bạc, rồi Đồng.',
          'Tải bảng **Excel, Word hoặc PDF**.',
          '**"Chiếu lên màn hình 2"** để chiếu bảng tổng sắp (quyền Xem và sửa).',
        ],
      ),
      const _Spec(
        file: 'luu-y',
        kicker: 'Lưu ý chung',
        title: 'Những điều cần nhớ',
        icon: Icons.lightbulb_outline_rounded,
        body: _Reminders(),
      ),
    ];

// ------------------------------------------------------------------ rendering

Future<void> _render(WidgetTester tester, List<_Spec> pages, Directory dir) async {
  tester.view.devicePixelRatio = _ratio;
  tester.view.physicalSize = _page * _ratio;
  final pngs = <Uint8List>[];
  for (var i = 0; i < pages.length; i++) {
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: key, child: _Slide(page: i + 1, total: pages.length, spec: pages[i])),
    ));
    await tester.pump();
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = (await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
    pngs.add(bytes);
    File('${dir.path}/${(i + 1).toString().padLeft(2, '0')} - ${pages[i].file}.png').writeAsBytesSync(bytes);
  }
  final doc = pw.Document(title: 'Hướng dẫn công việc của Văn phòng Liên đoàn');
  for (final png in pngs) {
    doc.addPage(pw.Page(
      pageFormat: pdf.PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(18),
      build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
    ));
  }
  final bytes = (await tester.runAsync(doc.save))!;
  File('${dir.path}/Huong dan cong viec Van phong Lien doan.pdf').writeAsBytesSync(bytes);
}

Future<void> _loadFonts() async {
  final manifest = (json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>).cast<Map<String, dynamic>>();
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

TextStyle _t(double size, {FontWeight weight = FontWeight.w400, Color color = UIColor.ink, double height = 1.4}) =>
    AppTextStyle.body.copyWith(fontSize: size, fontWeight: weight, color: color, height: height);

/// Text where **…** is bold.
Widget _rich(String text, {double size = 19, Color color = UIColor.textBody, Color strong = UIColor.ink}) {
  final parts = text.split('**');
  return Text.rich(TextSpan(children: [
    for (var i = 0; i < parts.length; i++)
      TextSpan(text: parts[i], style: i.isOdd ? _t(size, weight: FontWeight.w700, color: strong) : _t(size, color: color)),
  ]));
}

class _Slide extends StatelessWidget {
  final int page;
  final int total;
  final _Spec spec;

  const _Slide({required this.page, required this.total, required this.spec});

  @override
  Widget build(BuildContext context) => Material(
        color: UIColor.page,
        child: SizedBox.fromSize(
          size: _page,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: UIColor.sidebar,
              padding: const EdgeInsets.fromLTRB(44, 22, 44, 22),
              child: Row(children: [
                Container(
                  width: 70,
                  height: 70,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: UIColor.red, shape: BoxShape.circle),
                  child: Icon(spec.icon, color: UIColor.white, size: 36),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(spec.kicker.toUpperCase(),
                        style: _t(16, weight: FontWeight.w700, color: UIColor.brandRing, height: 1.2).copyWith(letterSpacing: 1.5)),
                    const SizedBox(height: 6),
                    Text(spec.title, style: _t(34, weight: FontWeight.w800, color: UIColor.white, height: 1.15)),
                  ]),
                ),
                const FederationLogo(size: 64),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(44, 26, 44, 8),
                child: spec.body ??
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        flex: 9,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _Steps(spec.steps),
                          if (spec.note != null) ...[const SizedBox(height: 6), _Note(spec.note!, warning: spec.warning)],
                        ]),
                      ),
                      const SizedBox(width: 32),
                      Expanded(flex: 14, child: _ShotView(spec.shot!)),
                    ]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(44, 8, 44, 12),
              child: Row(children: [
                Expanded(
                  child: Text('Hướng dẫn công việc của Văn phòng Liên đoàn · karatelamdong.com · ảnh chụp trên dữ liệu mẫu',
                      style: _t(14, color: UIColor.textMuted)),
                ),
                Text('Trang $page/$total', style: _t(14, weight: FontWeight.w700, color: UIColor.textMuted)),
              ]),
            ),
          ]),
        ),
      );
}

/// Numbered instructions; the numbers match the marks on the picture.
class _Steps extends StatelessWidget {
  final List<String> items;

  const _Steps(this.items);

  @override
  Widget build(BuildContext context) {
    final size = items.length > 6 ? 16.5 : (items.length > 4 ? 17.5 : 19.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: EdgeInsets.only(bottom: items.length > 6 ? 9 : 13),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Badge(i + 1, size: 32),
            const SizedBox(width: 14),
            Expanded(child: _rich(items[i], size: size)),
          ]),
        ),
    ]);
  }
}

class _Badge extends StatelessWidget {
  final int n;
  final double size;

  const _Badge(this.n, {this.size = 32});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        margin: const EdgeInsets.only(top: 1),
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: UIColor.red, shape: BoxShape.circle),
        child: Text('$n', style: _t(size * 0.5, weight: FontWeight.w800, color: UIColor.white, height: 1)),
      );
}

class _Note extends StatelessWidget {
  final String text;
  final bool warning;

  const _Note(this.text, {this.warning = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: warning ? UIColor.redSoft : UIColor.successSoft,
          border: Border.all(color: warning ? UIColor.redLine : UIColor.pillText.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(warning ? Icons.warning_amber_rounded : Icons.lightbulb_outline_rounded,
              color: warning ? UIColor.redText : UIColor.success, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: _rich(text,
                size: 16, color: warning ? UIColor.redText : UIColor.success, strong: warning ? UIColor.redDark : UIColor.success),
          ),
        ]),
      );
}

/// The screen part, as large as fits, in a frame that hugs it, with the numbered marks.
class _ShotView extends StatelessWidget {
  final _Shot shot;

  const _ShotView(this.shot);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final crop = shot.crop;
        final k = math.min(c.maxWidth / crop.width, c.maxHeight / crop.height);
        final size = Size(crop.width * k, crop.height * k);
        return Align(
          alignment: Alignment.topCenter,
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: UIColor.white,
              border: Border.all(color: UIColor.line, width: 1.5),
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 6))],
            ),
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(size: size, painter: _ShotPainter(shot)),
          ),
        );
      });
}

class _ShotPainter extends CustomPainter {
  final _Shot shot;

  _ShotPainter(this.shot);

  @override
  void paint(Canvas canvas, Size size) {
    final crop = shot.crop;
    final k = size.width / crop.width;
    final src = Rect.fromLTRB(crop.left * _shotRatio, crop.top * _shotRatio, crop.right * _shotRatio, crop.bottom * _shotRatio);
    canvas.drawImageRect(shot.image, src, Offset.zero & size, Paint()..filterQuality = FilterQuality.high);
    Rect place(Rect r) => Rect.fromLTRB((r.left - crop.left) * k, (r.top - crop.top) * k, (r.right - crop.left) * k, (r.bottom - crop.top) * k);
    for (final (_, r) in shot.marks) {
      final box = RRect.fromRectAndRadius(place(r), const Radius.circular(8));
      canvas.drawRRect(box, Paint()..color = UIColor.red.withValues(alpha: 0.07));
      canvas.drawRRect(
        box,
        Paint()
          ..color = UIColor.red
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    const radius = 15.0;
    final placed = <Offset>[];
    for (final (n, r) in shot.marks) {
      final box = place(r);
      // the number sits on the box's top-left corner (top centre for a small button), kept inside
      // the picture and clear of the numbers already placed
      final side = shot.badgeAt[n];
      var centre = switch (side) {
        AxisDirection.down => Offset(box.center.dx, box.bottom + 4),
        AxisDirection.left => Offset(box.left - radius - 6, box.center.dy),
        AxisDirection.right => Offset(box.right + radius + 6, box.center.dy),
        _ => Offset(box.width < 260 ? box.center.dx : box.left - 4, box.top - 4),
      };
      centre = Offset(
        centre.dx.clamp(radius + 2, size.width - radius - 2),
        centre.dy.clamp(radius + 2, size.height - radius - 2),
      );
      for (var i = 0; i < 8 && placed.any((p) => (p - centre).distance < 2 * radius + 6); i++) {
        centre = centre.translate(2 * radius + 8, 0);
      }
      placed.add(centre);
      canvas.drawCircle(centre.translate(0, 2), radius + 1, Paint()..color = UIColor.shadow);
      canvas.drawCircle(centre, radius + 2, Paint()..color = UIColor.white);
      canvas.drawCircle(centre, radius, Paint()..color = UIColor.red);
      final text = TextPainter(
        text: TextSpan(text: '$n', style: _t(16, weight: FontWeight.w800, color: UIColor.white, height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, centre - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_ShotPainter old) => old.shot != shot;
}

// ------------------------------------------------------------------ text-only pages

class _Contents extends StatelessWidget {
  const _Contents();

  static const _a = [
    'Duyệt kỳ thi CLB đề nghị, xác nhận và hạn gửi kết quả',
    'Quyết định thành lập Ban giám khảo',
    'Bốn bước giấy tờ trên trang kỳ thi',
    'Xác nhận lệ phí thi thăng đai',
    'Chấm kết quả, quyết định công nhận, cập nhật hồ sơ',
    'In giấy chứng nhận, giấy khen thủ khoa, bản điện tử',
  ];
  static const _b = [
    'Xin cấp quyền "Chỉ xem" hoặc "Xem và sửa"',
    'Danh sách tổng đăng ký và xuất danh sách',
    'Nhập kết quả, trao huy chương, cập nhật hồ sơ',
    'In giấy chứng nhận lên phôi, tổng sắp huy chương',
  ];

  Widget _part(String title, IconData icon, List<String> items) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 18),
          decoration: BoxDecoration(
            color: UIColor.white,
            border: Border.all(color: UIColor.line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: UIColor.red, size: 34),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: _t(28, weight: FontWeight.w800))),
            ]),
            const SizedBox(height: 24),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 4, right: 12),
                    child: Icon(Icons.check_circle_rounded, color: UIColor.success, size: 26),
                  ),
                  Expanded(child: Text(item, style: _t(23, color: UIColor.textBody))),
                ]),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rich(
          'Bộ ảnh hướng dẫn từng bước những việc **Văn phòng Liên đoàn** làm trên trang web. Số đỏ trên ảnh ứng với số thứ tự '
          'của bước bên trái.',
          size: 20,
        ),
        const SizedBox(height: 20),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _part('Phần A · Thi thăng đai', Icons.workspace_premium_outlined, _a),
            const SizedBox(width: 24),
            _part('Phần B · Giải đấu', Icons.emoji_events_outlined, _b),
          ]),
        ),
        const SizedBox(height: 12),
        const _Note('Phần giải đấu chỉ dùng được khi **admin Liên đoàn hoặc thư ký giải cấp quyền** giải đó cho tài khoản Văn phòng Liên đoàn.'),
      ]);
}

/// The life of a belt exam, who does each step.
class _Flow extends StatelessWidget {
  const _Flow();

  static const _steps = [
    ('CLB', 'Mở kỳ thi, chốt danh sách, rồi gửi Tờ trình và đơn có chữ ký', false),
    ('Văn phòng Liên đoàn', 'Có Tờ trình: xác nhận kỳ thi, chọn hạn gửi file kết quả', true),
    ('Văn phòng Liên đoàn', 'Quyết định Ban giám khảo, gửi quyết định tổ chức', true),
    ('CLB', 'Tổ chức thi, gửi file kết quả từ nơi thi', false),
    ('Văn phòng Liên đoàn', 'Chấm kết quả từng thí sinh, lưu', true),
    ('Văn phòng Liên đoàn', 'Xuất quyết định công nhận, ký, gửi CLB', true),
    ('Văn phòng Liên đoàn', 'Xác nhận lệ phí từng CLB (mã QR hợp lệ)', true),
    ('Văn phòng Liên đoàn', 'Cập nhật hồ sơ, in giấy chứng nhận, giấy khen', true),
  ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rich('Ô đỏ là việc của **Văn phòng Liên đoàn**, ô xám là việc của **câu lạc bộ**. Các trang sau đi lần lượt từng bước.', size: 20),
        const SizedBox(height: 24),
        for (final row in [_steps.sublist(0, 4), _steps.sublist(4)]) ...[
          Row(children: [
            for (final (i, (who, what, ours)) in row.indexed) ...[
              if (i > 0) const Icon(Icons.arrow_forward_rounded, color: UIColor.textMuted, size: 34),
              Expanded(
                child: Container(
                  height: 196,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  decoration: BoxDecoration(
                    color: ours ? UIColor.redSoft : UIColor.white,
                    border: Border.all(color: ours ? UIColor.redLine : UIColor.line, width: 1.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      _Badge(_steps.indexOf((who, what, ours)) + 1, size: 34),
                      const SizedBox(width: 10),
                      Text(who.toUpperCase(),
                          style: _t(16, weight: FontWeight.w800, color: ours ? UIColor.redDark : UIColor.textMuted).copyWith(letterSpacing: 1.2)),
                    ]),
                    const SizedBox(height: 12),
                    Text(what, style: _t(19, weight: FontWeight.w600)),
                  ]),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 26),
        ],
        const _Note('Kỳ thi của **liên đoàn** đi cùng các bước, chỉ khác là quyết định gửi cho **mọi câu lạc bộ**.'),
      ]);
}

class _Reminders extends StatelessWidget {
  const _Reminders();

  static const _items = [
    'Sau mỗi lần trang web được cập nhật, nếu thấy giao diện cũ: bấm **Ctrl + Shift + R** để tải lại.',
    'Để yên **30 phút** trang tự đăng xuất; việc đang nhập dở chưa lưu sẽ mất.',
    'Kết quả chấm chỉ được ghi khi bấm **"Lưu kết quả"**; đóng cửa sổ khi còn kết quả chưa lưu, trang sẽ hỏi lại.',
    '**Mã QR** trên giấy chứng nhận đai chỉ hợp lệ sau khi **xác nhận lệ phí** của CLB.',
    'Trang web **không in con dấu, chữ ký**: luôn in ra, ký, đóng dấu rồi gửi bản đã ký.',
    'In lên phôi: khổ **A4**, tỷ lệ **100 %**, lề **"Không"**; in trang thử trước khi in hàng loạt.',
    '**"Hủy cập nhật vào hồ sơ"** chỉ dùng khi cập nhật nhầm: đai và huy chương trở về như trước, giấy bị thu hồi.',
    'Cần quyền giải đấu, đặt lại mật khẩu hoặc gặp lỗi: liên hệ **admin Liên đoàn**.',
  ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final item in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.only(right: 16, top: 3),
                child: Icon(Icons.check_circle_rounded, color: UIColor.success, size: 32),
              ),
              Expanded(child: _rich(item, size: 24)),
            ]),
          ),
      ]);
}
