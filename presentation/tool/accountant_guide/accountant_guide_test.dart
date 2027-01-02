// Renders the picture guide "Hướng dẫn công việc của Văn phòng Liên đoàn": the kế toán's work on belt exams and
// on the fees of the tournaments the federation runs, with the income and expense book. The screens are taken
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
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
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
        proposedJudges: const [
          ExamJudge(name: 'Hoàng Văn Mẫu', position: 'HLV CLB Karate Mẫu Ba', role: 'Trưởng ban'),
          ExamJudge(salutation: 'Bà', name: 'Ngô Thị Mẫu', position: 'Ủy viên Ban chấp hành', role: 'Phó ban'),
        ],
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
  // added by the club on the exam day, after the federation confirmed the exam
  repo.entryList.add(BeltExamEntry(
    id: 'late1',
    examId: _examDone,
    clubId: 'c1',
    fullName: 'Lý Văn Mẫu',
    birthYear: 2015,
    gender: 'Nam',
    currentBelt: 'Đai trắng',
    targetBelt: 'Đai vàng',
    createdAt: DateTime(2026, 12, 20, 7, 10),
    addedLate: true,
  ));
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
  repo.feeList.add(FeeConfirmation(kind: FeeKind.exam, eventId: _examDone, clubId: 'c1', amount: 250000, confirmedAt: DateTime(2026, 12, 20, 11)));

  // the receiving accounts (no such account) and the tournament's late fee
  repo.accountList.addAll(const [
    PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU'),
    PaymentAccount(tournamentId: 't1', bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU'),
  ]);
  final t = repo.tournamentList.single;
  repo.tournamentList[0] = Tournament.fromJson({...t.toJson(), 'id': t.id, 'fee_late': 50000});
  // two athletes of the second unit entered after it had paid: it owes the rest
  final before = TournamentFees.compute(repo.tournamentList.single, repo.registrationList).byClub['c2']!.total;
  for (final (i, name) in ['Đinh Văn Mẫu', 'Bùi Văn Mẫu'].indexed) {
    repo.registrationList.add(Registration(
      id: 'late$i',
      tournamentId: 't1',
      clubId: 'c2',
      fullName: name,
      birthYear: 2013,
      gender: 'Nam',
      category: repo.tournamentList.single.categories.first,
      isLate: true,
      createdAt: DateTime(2027, 3, 12, 9, i),
    ));
  }
  repo.feeList
    ..add(FeeConfirmation(kind: FeeKind.tournament, eventId: 't1', clubId: 'c2', amount: before, confirmedAt: DateTime(2027, 3, 8, 15)))
    ..add(FeeConfirmation(
        kind: FeeKind.tournament,
        eventId: 't1',
        clubId: 'c3',
        amount: TournamentFees.compute(repo.tournamentList.single, repo.registrationList).byClub['c3']!.total,
        confirmedAt: DateTime(2027, 3, 9, 10)));
  FinanceEntry e(String id, FinanceKind kind, DateTime d, String category, String what, String who, int amount) =>
      FinanceEntry(id: id, kind: kind, date: d, category: category, description: what, party: who, amount: amount);
  repo.financeList.addAll([
    e('s1', FinanceKind.income, DateTime(2026, 10, 1), kOpeningCategory, 'Quỹ có sẵn (mẫu)', '', 12000000),
    e('s2', FinanceKind.income, DateTime(2026, 11, 5), 'Tài trợ', 'Tài trợ võ phục (mẫu)', 'Cửa hàng Mẫu', 5500000),
    e('s3', FinanceKind.expense, DateTime(2026, 12, 10), 'Văn phòng phẩm, in ấn', 'In giấy chứng nhận (mẫu)', 'Nhà in Mẫu', 1850000),
    e('s4', FinanceKind.expense, DateTime(2026, 12, 20), 'Tổ chức thi thăng đai', 'Bồi dưỡng Ban giám khảo (mẫu)', 'Ban giám khảo', 3000000),
  ]);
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

  /// Opens the "⋯" menu of an exam's row and picks the item whose label holds [label].
  Future<void> examMenu(String examId, String label) async {
    await tap(_key('exam-menu:$examId'));
    await tap(find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('menu:') && k.value.contains(label);
    }));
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

  Future<void> closeTop() async {
    Navigator.of(tester.element(find.byType(Dialog).last)).pop();
    await settle();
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
  final repo = _demo();
  await cam.open(repo);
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
    (4, cam.rect(_btnIn(newRow, 'Danh sách'))),
    (5, cam.rect(_key('exam-menu:$_examNew'))),
  ]);

  // ---- confirming it
  await cam.tap(_btnIn(newRow, 'Xác nhận kỳ thi'));
  await cam.type(_field('Số quyết định'), '15/QĐ-LĐKRT');
  shots['confirm'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('exam-confirm-summary'))),
    (2, cam.rect(_field('Số quyết định'))),
    (3, cam.rect(_field('Hạn gửi file kết quả (hết ngày) *'))),
    (4, cam.rect(_key('exam-confirm-reject'), pad: 4)),
    (5, cam.rect(_key('exam-confirm-save'), pad: 4)),
  ]);
  await cam.closeDialogs();

  // ---- the confirmed exam: judging board
  await cam.tap(find.textContaining('Đã xác nhận ('));
  await cam.examMenu(_examDone, 'Ban giám khảo');
  shots['board'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('exam-board-number'), _key('exam-board-date'), _key('exam-board-request-date')], pad: 8)),
    (2, cam.rect(_key('exam-board-pick'))),
    (3, cam.union([_key('exam-board-name:0'), _key('exam-board-role:2')], pad: 8)),
    (4, cam.rect(_key('exam-board-add'))),
    (5, cam.rect(_key('exam-board-preview'))),
  ]);
  await cam.closeDialogs();

  // ---- the board the club proposed with its exam
  await cam.tap(find.textContaining('Chờ xác nhận ('));
  await cam.examMenu(_examNew, 'Ban giám khảo');
  final proposal = find.text('Câu lạc bộ đề xuất');
  shots['proposal'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([proposal, _key('exam-board-take-proposal')], pad: 8)),
    (2, cam.rect(_key('exam-board-take-proposal'))),
    (3, cam.rect(_key('exam-board-preview'))),
  ], badgeAt: const {2: AxisDirection.right});
  await cam.closeDialogs();

  // ---- a club that sent its request on paper: the office creates the exam from the signed decision
  final paperExam = BeltExam(
    name: 'x',
    examDate: DateTime(2027, 1, 17),
    examTime: '08:00',
    commune: 'Xã Quảng Tín',
    location: 'Nhà văn hóa Mẫu',
    clubId: 'c2',
    decisionNo: '21/QĐ-LĐKRT',
    judges: const [
      ExamJudge(name: 'Phạm Văn Mẫu', position: 'Chủ tịch Liên đoàn', role: 'Trưởng ban'),
      ExamJudge(salutation: 'Bà', name: 'Trần Thị Mẫu', position: 'Tổng thư ký', role: 'Ủy viên'),
    ],
  );
  final decisionDocx = examBoardDecision(state, paperExam).toDocx();
  debugPickFile = () async => PickedFile(decisionDocx, 'quyet-dinh-mau.docx',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
  await cam.tap(_key('exam-create'));
  await cam.tap(_key('exam-decision-read'));
  shots['createExam'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('exam-decision-read'), _key('exam-decision-read-note')], pad: 8)),
    (2, cam.rect(_key('exam-organizer'))),
    (3, cam.rect(_key('exam-confirm-now'))),
    (4, cam.union([_key('exam-name'), _key('exam-date')], pad: 8)),
  ]);
  await cam.reveal(_key('exam-decision-no'));
  shots['createExamSave'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('exam-decision-no'))),
    (2, cam.rect(_key('exam-form-save'))),
  ]);
  debugPickFile = null;
  await cam.closeDialogs();

  // ---- the club's list from its Excel file, on the exam page
  final listXlsx = ExportTable(
    title: 'Danh sách',
    columns: [for (final c in kExamEntryImportColumns) ExportColumn(c)],
    rows: [
      [1, 'Hồ Văn Mẫu', 2013, 'Nam', 'Đai trắng', 'Đai vàng'],
      [2, 'Phan Thị Mẫu', 2012, 'Nữ', 'Đai vàng', 'Đai cam'],
      [3, 'Ngô Văn Mẫu', 2011, 'Nam', 'Đai cam', 'Đai xanh lá'],
      [4, 'Thiếu Năm Sinh', '', 'Nam', '', 'Đai vàng'],
    ],
  ).toXlsx();
  debugPickFile = () async => PickedFile(listXlsx, 'danh-sach-mau.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  state.adminClubId = 'c3';
  state.openExam(_examNew);
  await cam.settle();
  await cam.reveal(_key('exam-entries-import-open'));
  await cam.tap(_key('exam-entries-import-open'));
  await cam.tap(_key('exam-entries-import-pick'));
  shots['import'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('exam-entries-import-template'))),
    (2, cam.rect(_key('exam-entries-import-pick'))),
    (3, cam.rect(_key('exam-entries-import-summary'))),
    (4, cam.rect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('exam-entries-import-row:')).last)),
    (5, cam.rect(_key('exam-entries-import-save'))),
  ]);
  debugPickFile = null;
  await cam.closeDialogs();
  state.adminClubId = null;
  state.go(AppPage.admin);
  await cam.settle();
  await cam.tap(_key('admin-tab:$_kTabExams'));
  await cam.tap(find.textContaining('Đã xác nhận ('));

  // ---- fees
  await cam.tap(_key('exam-fees:$_examDone'));
  shots['fees'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('payment-account-edit'), pad: 4)),
    (2, cam.rect(_key('exam-fee-edit'), pad: 4)),
    (3, cam.rect(_inDialog(_btn('Mã QR')), pad: 4)),
    (4, cam.rect(_btn('Xác nhận đã nộp đủ'), pad: 4)),
    (5, cam.rect(_btn('Đã nộp · Hủy'), pad: 4)),
  ], badgeAt: const {3: AxisDirection.down});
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

  // ---- a candidate the club added on the exam day
  final latePill = _key('exam-entry-late:late1');
  await cam.reveal(latePill, alignment: 0.4);
  final latePanel = cam.rect(_panelOf(latePill).first);
  final lateRect = cam.rect(latePill);
  shots['late'] = await cam.shot(crop: Rect.fromLTRB(latePanel.left, lateRect.top - 230, latePanel.right, lateRect.bottom + 230), marks: [
    (1, cam.rect(latePill, pad: 4)),
  ], badgeAt: const {1: AxisDirection.right});

  // ---- grading
  state.go(AppPage.admin);
  await cam.settle();
  await cam.tap(_key('admin-tab:$_kTabExams'));
  await cam.tap(find.textContaining('Đã xác nhận ('));
  await cam.resize(const Size(1200, 1000));
  await cam.tap(_key('exam-next:$_examDone'));
  await cam.reveal(find.text('File kết quả câu lạc bộ gửi (1)'), alignment: 0);
  await cam.tap(_key('grade:x5:top'));
  await cam.tap(_key('grade:x3:runnerUp'));
  await cam.tap(_key('grade:x2:failed'));
  await cam.reveal(find.text('File kết quả câu lạc bộ gửi (1)'), alignment: 0);
  shots['grade'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('grade-read:d3'), pad: 4)),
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
  await cam.examMenu(_examDone, 'Kết quả & in giấy');
  final doneSteps = _boxOf(find.text('Các bước')).first;
  shots['completed'] = await cam.shot(crop: cam.union([doneSteps, find.byType(AppNotice).first], pad: 14), marks: [
    (1, cam.rect(_key('grade-print-certs'))),
    (2, cam.rect(_key('grade-print-honors'))),
    (3, cam.rect(_key('grade-ecert-views'))),
    (4, cam.rect(_key('grade-unpublish'))),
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

  // ---- tournament fees: the tab, the row
  state.go(AppPage.admin);
  await cam.settle();
  // tall enough for the to-dos, the tabs and the tournament's row together
  await cam.resize(const Size(1200, 1500));
  await cam.tap(_key('admin-tab:$_kTabTournaments'));
  final row = _rowOf(_tournamentName, 'Lệ phí');
  shots['feeTab'] = await cam.shot(
    crop: Rect.fromLTRB(cam.rect(_key('admin-todo'), pad: 14).left, cam.rect(_key('admin-todo'), pad: 14).top,
        cam.rect(_key('admin-todo'), pad: 14).right, cam.rect(row).bottom + 30),
    marks: [
      (1, cam.rect(_key('admin-tab:$_kTabTournaments'))),
      (2, cam.rect(find.descendant(of: row, matching: find.textContaining('đơn vị đã xác nhận')), pad: 8)),
      (3, cam.rect(_key('tournament-fees:t1'))),
    ],
    badgeAt: const {2: AxisDirection.down, 3: AxisDirection.left},
  );

  await cam.resize(_desktop);
  // ---- a club's request to hold a tournament, and the book of decision numbers
  final now = DateTime.now();
  repo.decisionSeries[now.year] = 17;
  repo.tournamentRequestList.add(TournamentRequest(
    id: 'treq1',
    clubId: 'c2',
    name: 'Giải Karate CLB Karate Mẫu Hai mở rộng',
    startDate: DateTime(now.year + 1, 4, 18),
    days: 2,
    location: 'Nhà thi đấu Mẫu, số 1 đường Mẫu',
    commune: kLamDongCommunes.first,
    expectedAthletes: 180,
    categories: 'Kata cá nhân nam, nữ các lứa tuổi\nKumite cá nhân nam, nữ theo hạng cân',
    createdAt: now.subtract(const Duration(days: 1)),
  ));
  await state.refresh();
  await cam.settle();
  final requests = _key('tournament-requests-admin');
  await cam.reveal(requests, alignment: 0);
  shots['requests'] = await cam.shot(crop: cam.rect(requests, pad: 12), marks: [
    (1, cam.rect(find.descendant(of: requests, matching: find.text('Giải Karate CLB Karate Mẫu Hai mở rộng')).first, pad: 6)),
    (2, cam.rect(_key('treq-letter:treq1'))),
    (3, cam.rect(_key('treq-approve:treq1'))),
    (4, cam.rect(_key('treq-reject:treq1'))),
    (5, cam.rect(_key('decision-book-open'))),
  ], badgeAt: const {2: AxisDirection.down, 3: AxisDirection.down, 4: AxisDirection.down, 5: AxisDirection.left});
  await cam.tap(_key('treq-approve:treq1'));
  shots['requestApprove'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('treq-decision-date'))),
    (2, cam.rect(_key('treq-approve-confirm'))),
  ]);
  await cam.closeDialogs();
  await cam.tap(_key('decision-book-open'));
  shots['decisionBook'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('decision-series-set'))),
  ], badgeAt: const {1: AxisDirection.up});
  await cam.closeDialogs();
  repo.tournamentRequestList.clear();
  await state.refresh();
  await cam.settle();

  // ---- the receiving account
  await cam.resize(const Size(1440, 900));
  await cam.tap(_key('tournament-fees:t1'));
  await cam.tap(_key('payment-account-edit'));
  shots['account'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('payment-bank'))),
    (2, cam.rect(_key('payment-no'))),
    (3, cam.rect(_key('payment-name'))),
    (4, cam.rect(_key('payment-save'))),
  ]);
  await cam.closeTop();

  // ---- what each unit owes, confirming
  shots['tournamentFees'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_inDialog(find.text(_units['c1']!)), pad: 6)),
    (2, cam.rect(_inDialog(find.textContaining('VĐV · ')).first, pad: 8)),
    (3, cam.rect(_inDialog(_btn('Xác nhận đã nộp đủ')), pad: 4)),
    (4, cam.rect(_inDialog(_btn('Đã nộp bù')), pad: 4)),
    (5, cam.rect(_inDialog(_btn('Đã nộp · Hủy')).last, pad: 4)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.right, 4: AxisDirection.right, 5: AxisDirection.right});
  await cam.resize(const Size(1440, 1100));
  shots['feeSummary'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_inDialog(find.textContaining('Tổng cộng: ')), pad: 8)),
    (2, cam.rect(_inDialog(_btn('Bảng tổng hợp lệ phí')))),
    (3, cam.rect(_inDialog(_btn('Danh sách VĐV kèm lệ phí')))),
  ], badgeAt: const {1: AxisDirection.right});

  // ---- the QR code to send a unit
  await cam.tap(_inDialog(_btn('Mã QR')));
  shots['qr'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('fee-qr:')).last, pad: 4)),
    (2, cam.rect(_inDialog(_key('fee-qr-download')), pad: 4)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left});
  await cam.closeDialogs();

  // ---- "Thu chi"
  await cam.resize(const Size(1300, 1250));
  await cam.tap(_key('admin-tab:Thu chi'));
  await cam.tap(find.byKey(const ValueKey('finance-year')));
  await cam.tap(find.text('Năm 2026').last);
  await cam.tap(_key('finance-quarter:4'));
  await cam.reveal(_key('finance-year'), alignment: 0.1);
  final finance = cam.rect(_panelOf(_key('finance-add-income')).first, pad: 12);
  // down to the exam fee's line: the expenses below look the same
  final financeEnd = cam.rect(find.text(kExamFeeCategory).first).bottom + 22;
  shots['finance'] = await cam.shot(crop: Rect.fromLTRB(finance.left, finance.top, finance.right, financeEnd), marks: [
    (1, cam.union([_key('finance-year'), _key('finance-quarter:4')], pad: 6)),
    (2, cam.rect(_key('finance-add-income'))),
    (3, cam.rect(_key('finance-add-expense'))),
    (4, cam.union([_key('finance-view:detail'), _key('finance-view:summary')], pad: 6)),
    (5, cam.rect(find.text(kExamFeeCategory).first, pad: 8)),
  ], badgeAt: const {3: AxisDirection.right, 4: AxisDirection.left, 5: AxisDirection.left});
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
const _partB = 'Phần B · Lệ phí giải đấu của Liên đoàn';
const _partC = 'Phần C · Thu chi';
const _partD = 'Phần D · Giải do CLB xin tổ chức, số quyết định';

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
          '**"Việc cần xử lý"** liệt kê việc đang chờ Văn phòng Liên đoàn: hồ sơ Trưởng CLB chờ xác thực, kỳ thi chờ xác nhận, kỳ thi cần chấm hoặc CLB chưa gửi kết quả, lệ phí thi và lệ phí giải chưa xác nhận.'
              ' Dòng có **"Nhắn CLB"** cho sẵn tin nhắn để gửi qua Zalo.',
          'Bấm **"Mở"** ở một dòng để mở ngay cửa sổ cần làm. Có hơn 6 dòng thì bấm "Xem tất cả".',
          'Các tab của Văn phòng Liên đoàn: **"Thi thăng đai"**, "Xác thực Trưởng CLB", **"Giải đấu"** (lệ phí giải, Phần B), **"Thu chi"** (Phần C).',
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
          'Mỗi dòng ghi CLB tổ chức, ngày thi, địa điểm, số thí sinh, đã gửi tờ trình chưa. Kỳ thi đã xác nhận có thêm hàng dấu tích cho biết đã xong bước nào.',
          'Chờ CLB gửi **Tờ trình** (CLB gửi sau khi chốt danh sách), rồi mới bấm **"Xác nhận kỳ thi"** (trang sau). **Nút đỏ** trên mỗi dòng luôn là việc cần làm tiếp theo.',
          'Bấm **"Danh sách"** để mở trang kỳ thi: xem **Tờ trình** và danh sách thí sinh CLB gửi.',
          '**Nút ba chấm** chứa các việc còn lại: Ban giám khảo, Sửa, Không duyệt (ghi lý do, CLB nhận thông báo), Xóa.',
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
          'Xem **số võ sinh** trong danh sách và CLB **đã gửi tờ trình** chưa. "Xem danh sách & tờ trình" mở trang kỳ thi.',
          'Nhập **số quyết định** tổ chức kỳ thi, hoặc bấm **"Cấp số từ sổ"**.',
          'Chọn **hạn gửi file kết quả**: CLB gửi file kết quả thi tới hết ngày này (mặc định 7 ngày sau ngày thi).',
          'Chưa đạt: bấm **"Không duyệt"** và ghi lý do gửi CLB.',
          'Bấm **"Xác nhận kỳ thi"**: các em đã có trong danh sách được chốt, CLB nhận thông báo và vẫn bổ sung được võ sinh tới hết ngày thi.',
        ],
        note: 'Đổi hạn sau này: **nút ba chấm** trên dòng kỳ thi, chọn **"Hạn gửi kết quả"**. CLB đã hết hạn gửi thì nút đỏ là "Gia hạn gửi kết quả".',
      ),
      _Spec(
        file: 'ban-giam-khao',
        kicker: _partA,
        title: 'Quyết định thành lập Ban giám khảo',
        icon: Icons.groups_rounded,
        shot: s['board'],
        steps: const [
          'Lập khi CLB đã gửi **Tờ trình** và kỳ thi đã xác nhận. Bấm **"QĐ Ban giám khảo"** trên dòng kỳ thi (nút đỏ, hoặc trong nút ba chấm). Nhập **số quyết định**; **ngày ra quyết định** và **ngày Tờ trình** của CLB đã điền sẵn, sửa nếu cần.',
          '**"Chọn từ BCH"** điền nhanh một người trong Ban chấp hành.',
          'Mỗi dòng: Ông/Bà, họ tên, chức vụ, vai trò (Trưởng ban, Phó ban, Ủy viên).',
          '**"Thêm thành viên"** (tối đa 15 người).',
          'Bấm **"Lưu & tạo quyết định"**: xem trước, rồi **In**, **Tải Word**, **Tải PDF** hoặc **"Gửi bản tự tạo"** cho CLB.',
        ],
        note: 'Trang web **không in con dấu và chữ ký**: in ra, ký, đóng dấu rồi gửi bản đã ký ở bước 2 trang kỳ thi.',
      ),
      _Spec(
        file: 'de-xuat-ban-giam-khao',
        kicker: _partA,
        title: 'Ban giám khảo CLB đề xuất',
        icon: Icons.how_to_reg_outlined,
        shot: s['proposal'],
        steps: const [
          'Khi mở kỳ thi, CLB có thể **đề xuất Ban giám khảo**. Dòng kỳ thi và bước 2 trang kỳ thi ghi **"CLB đề xuất Ban giám khảo: …"**.',
          'Mở **"QĐ Ban giám khảo"**: khung **"Câu lạc bộ đề xuất"** liệt kê những người CLB đề xuất.',
          'Đồng ý thì bấm **"Lấy theo đề xuất"** để điền sẵn các dòng, rồi sửa, thêm, bớt tùy liên đoàn.',
          'Bấm **"Lưu & tạo quyết định"** như thường lệ.',
        ],
        note: 'Đề xuất chỉ để tham khảo, **liên đoàn quyết định** Ban giám khảo. CLB khác không thấy đề xuất này.',
      ),
      _Spec(
        file: 'tao-ky-thi-cho-clb',
        kicker: _partA,
        title: 'CLB gửi tờ trình bản giấy: Văn phòng tạo kỳ thi',
        icon: Icons.post_add_rounded,
        shot: s['createExam'],
        steps: const [
          'Tab "Thi thăng đai", bấm **"Tạo kỳ thi"**. Đã có quyết định tổ chức (PDF xuất từ Word, hoặc file Word): bấm **"Lấy thông tin từ quyết định (PDF)"**. Web tự điền CLB, số quyết định, ngày giờ, địa điểm, xã phường và Ban giám khảo, rồi ghi rõ còn thiếu gì.',
          '**"Đơn vị tổ chức"**: CLB đã gửi tờ trình bản giấy (chọn "Liên đoàn" nếu là kỳ thi chung).',
          '**"Đã có quyết định, xác nhận ngay"**: bật thì kỳ thi được xác nhận khi lưu; tắt thì kỳ thi "Chờ xác nhận" để CLB vào web tự lập danh sách.',
          'Kiểm tra **tên kỳ thi, ngày thi** và các ô web đã điền.',
        ],
        note: 'File **scan hoặc ảnh chụp** không có chữ để đọc: nhập tay các ô, file vẫn được lưu vào bước 2 khi lưu kỳ thi.',
      ),
      _Spec(
        file: 'tao-ky-thi-luu',
        kicker: _partA,
        title: 'Lưu kỳ thi tạo thay CLB',
        icon: Icons.save_outlined,
        shot: s['createExamSave'],
        steps: const [
          'Kiểm tra **số quyết định** và **hạn gửi file kết quả** (khi xác nhận ngay).',
          'Bấm **"Tạo kỳ thi"**: file quyết định vừa đọc được lưu vào **bước 2 "Quyết định tổ chức kỳ thi"**, cùng Ban giám khảo trong quyết định.',
        ],
        note: 'Tờ trình bản giấy của CLB: mở trang kỳ thi, bấm **"Tải tờ trình bản giấy của CLB"** ở bước 1 để lưu bản scan.',
      ),
      _Spec(
        file: 'nhap-danh-sach-excel',
        kicker: _partA,
        title: 'Nhập danh sách thí sinh từ file Excel của CLB',
        icon: Icons.table_view_rounded,
        shot: s['import'],
        steps: const [
          'Trên trang kỳ thi, chọn CLB ở thanh trên, bấm **"Nhập danh sách từ Excel"** ở "Danh sách dự thi". **"Tải tệp mẫu"** để gửi CLB điền.',
          '**"Chọn tệp Excel"**: tệp cần các cột Họ và tên, Năm sinh, Cấp đai thi (Giới tính và Đai hiện tại nếu có).',
          'Web báo số dòng thêm được, số dòng gắn với hồ sơ thành viên của CLB và số dòng cần sửa.',
          'Dòng đỏ (thiếu năm sinh, sai cấp đai, trùng người) không được thêm: sửa trong tệp rồi chọn lại.',
          'Bấm **"Thêm n thí sinh"** để thêm các thí sinh hợp lệ.',
        ],
        note: 'Thí sinh trùng **họ tên và năm sinh** với hồ sơ của CLB được gắn với hồ sơ đó, để sau kỳ thi cập nhật đai vào hồ sơ.',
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
        file: 'vo-sinh-bo-sung',
        kicker: _partA,
        title: 'Võ sinh CLB bổ sung sau khi xác nhận',
        icon: Icons.person_add_alt_1_rounded,
        shot: s['late'],
        steps: const [
          'Sau khi kỳ thi được xác nhận, CLB tổ chức và CLB được mời vẫn **bổ sung** được võ sinh của mình **tới hết ngày thi**. Các em đã có trong danh sách thì CLB không tự sửa được.',
          'Chuông báo **"CLB bổ sung võ sinh vào kỳ thi"**, ghi CLB và tên kỳ thi. Các em thêm liền nhau trong 10 phút chỉ báo một lần.',
          'Em bổ sung có nhãn **"Bổ sung"** trong danh sách dự thi, được chấm và cấp giấy như các em khác.',
          '**Lệ phí** tính thêm cho em đó: xem lại số tiền trong **"Lệ phí"** của kỳ thi trước khi xác nhận.',
        ],
        note: 'Hết ngày thi, hoặc khi CLB đã **gửi bảng chấm**, CLB không bổ sung được nữa. Văn phòng vẫn thêm được bất cứ lúc nào.',
      ),
      _Spec(
        file: 'le-phi-thi-dai',
        kicker: _partA,
        title: 'Xác nhận lệ phí thi thăng đai',
        icon: Icons.payments_outlined,
        shot: s['fees'],
        steps: const [
          'Bấm **"Lệ phí"** trên dòng kỳ thi. **Tài khoản nhận lệ phí**: nhập một lần, dùng cho mọi kỳ thi.',
          '**Mức lệ phí** mỗi thí sinh: mặc định 50.000 đ, đổi được cho từng kỳ thi.',
          '**"Mã QR"**: mở mã chuyển khoản đúng số tiền của CLB để gửi cho họ. CLB cũng tự thấy mã này trên trang kỳ thi.',
          'Tiền đã vào tài khoản: bấm **"Xác nhận đã nộp đủ"** rồi xác nhận lần nữa.',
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
          'Bấm **"Chấm kết quả"**. CLB gửi file **Excel**: bấm **"Đọc kết quả"** để trang tự điền. CLB đã nhập **bảng chấm trên web**: kết quả điền sẵn. Ảnh chụp thì chấm tay.',
          'Tìm theo tên, lọc theo **câu lạc bộ** hoặc theo kết quả.',
          'Bấm kết quả cho từng thí sinh: **Đạt, Không đạt, Thủ khoa, Á khoa**. Bấm lại lần nữa để trả về "Chờ kết quả". Dòng vàng là chưa lưu.',
          '**"Đánh dấu Đạt"** cho mọi thí sinh còn chờ kết quả.',
          'Bấm **"Lưu n kết quả"**.',
        ],
        note: 'Kết quả điền tự động vẫn phải **đối chiếu bảng giấy có chữ ký giám khảo** rồi mới lưu. Cấp **kiểm tra** (Kiểm tra đai đỏ, Kiểm tra đai nâu lần 2) đạt thì ghi "Đạt", **không cấp giấy, không đổi đai**.',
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
          '**"6. Tạo bản xem cho CLB"**: ảnh giấy chứng nhận có chữ chìm "BẢN XEM" để CLB xem trong hồ sơ võ sinh. Web tự tạo ngay khi cập nhật vào hồ sơ; bấm lại sau khi đổi vị trí in hoặc ảnh phôi.',
          '**"Hủy cập nhật vào hồ sơ"**: dùng khi cập nhật nhầm. Đai trở về như trước kỳ thi, giấy chứng nhận bị thu hồi, kỳ thi mở lại để chấm.',
        ],
        note: 'Kỳ thi đã có kết quả mở lại từ **"Kết quả & in giấy"** trên dòng kỳ thi (còn CLB chưa nộp lệ phí thì nằm trong nút ba chấm). CLB chỉ thấy kết quả khi kỳ thi đã cập nhật vào hồ sơ.',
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
        note: 'Chỉ Văn phòng Liên đoàn, tổng thư ký, chủ tịch và admin Liên đoàn tải được bản điện tử. CLB chỉ **xem** bản có chữ chìm, không tải về. Giấy bị thu hồi in chữ **"ĐÃ THU HỒI"**; chưa xác nhận lệ phí in **"CHƯA CÓ HIỆU LỰC"**.',
      ),
      const _Spec(
        file: 'quy-trinh-le-phi-giai',
        kicker: _partB,
        title: 'Kiểm soát lệ phí giải: ai làm việc gì',
        icon: Icons.account_tree_outlined,
        body: _Flow.fees(),
      ),
      _Spec(
        file: 'tab-giai-dau',
        kicker: _partB,
        title: 'Tab "Giải đấu": lệ phí của từng giải',
        icon: Icons.emoji_events_outlined,
        shot: s['feeTab'],
        steps: const [
          'Mở tab **"Giải đấu"**: các giải do Liên đoàn tổ chức. "Việc cần xử lý" phía trên báo giải nào còn đơn vị chưa được xác nhận lệ phí.',
          'Mỗi giải ghi **bao nhiêu đơn vị đã xác nhận** trên tổng số đơn vị đăng ký.',
          'Bấm **"Lệ phí"** để mở bảng lệ phí của giải.',
        ],
        note: 'Văn phòng Liên đoàn có quyền lệ phí **các giải Liên đoàn tổ chức**, không cần xin; giải do **CLB xin tổ chức** thì CLB và thư ký giải tự thu (Phần D). Danh sách đăng ký, thẻ và kết quả của giải là việc của **thư ký giải**; cần xem thì nhờ cấp quyền.',
      ),
      _Spec(
        file: 'tai-khoan-nhan-tien',
        kicker: _partB,
        title: 'Nhập tài khoản nhận lệ phí của giải',
        icon: Icons.account_balance_outlined,
        shot: s['account'],
        steps: const [
          'Trong bảng lệ phí, bấm **"Nhập số tài khoản"** (hoặc "Đổi tài khoản"). Chọn **ngân hàng**.',
          'Nhập **số tài khoản**.',
          'Nhập **tên chủ tài khoản** đúng như ngân hàng ghi.',
          'Bấm **"Lưu tài khoản"**: các đơn vị thấy ngay mã QR đúng số tiền phải nộp.',
        ],
        note: 'Mỗi giải có **tài khoản riêng**, thư ký giải cũng sửa được: thống nhất trước ai nhập. Lưu xong **quét thử một mã QR** để chắc chắn đúng tên người nhận.',
        warning: true,
      ),
      _Spec(
        file: 'bang-le-phi',
        kicker: _partB,
        title: 'Đối chiếu và xác nhận từng đơn vị',
        icon: Icons.price_check_rounded,
        shot: s['tournamentFees'],
        steps: const [
          'Mỗi dòng là một đơn vị: số VĐV, số nội dung, số đội và **tổng lệ phí**, trang tự tính.',
          '**Muộn**: VĐV đăng ký sau hạn, cộng thêm lệ phí muộn.',
          'Đối chiếu **sao kê ngân hàng**; tiền đã đủ thì bấm **"Xác nhận đã nộp đủ"**.',
          'Đơn vị đăng ký thêm sau khi nộp: dòng ghi **"Thiếu …"**. Nhận đủ phần còn thiếu thì bấm **"Đã nộp bù"**.',
          'Xác nhận nhầm: bấm **"Đã nộp · Hủy"**.',
        ],
        note: 'Trang **không tự biết tiền đã vào**: luôn xem sao kê trước khi xác nhận. **Mã QR trên thẻ** của đơn vị chỉ hợp lệ sau khi xác nhận.',
        warning: true,
      ),
      _Spec(
        file: 'ma-qr',
        kicker: _partB,
        title: 'Gửi mã QR cho đơn vị chưa nộp',
        icon: Icons.qr_code_2_rounded,
        shot: s['qr'],
        steps: const [
          'Bấm **"Mã QR"** ở dòng của đơn vị. Mã có sẵn **số tiền** và **nội dung chuyển khoản** ghi tên đơn vị.',
          '**Tải ảnh** rồi gửi qua Zalo cho đơn vị.',
        ],
        note: 'Đơn vị cũng tự thấy mã này khi đăng nhập, ở trang **"Giải đấu"**. Nhắc họ **giữ nguyên nội dung chuyển khoản** để dễ đối chiếu sao kê.',
      ),
      _Spec(
        file: 'tong-hop-le-phi',
        kicker: _partB,
        title: 'Kiểm tra tổng và xuất bảng tổng hợp',
        icon: Icons.summarize_outlined,
        shot: s['feeSummary'],
        steps: const [
          'Dòng **"Tổng cộng"**: tổng phải thu và số đơn vị đã xác nhận.',
          '**"Bảng tổng hợp lệ phí"**: từng đơn vị, số lượng, số tiền, đã nộp hay chưa.',
          '**"Danh sách VĐV kèm lệ phí"**: từng VĐV và số tiền, dùng khi đơn vị hỏi vì sao ra số đó.',
        ],
        note: 'Cả hai xem trước rồi tải **Excel, Word hoặc PDF**. Xuất sau khi đã khóa đăng ký để số liệu không đổi nữa.',
      ),
      _Spec(
        file: 'thu-chi',
        kicker: _partC,
        title: 'Sổ thu chi hàng quý',
        icon: Icons.account_balance_wallet_outlined,
        shot: s['finance'],
        steps: const [
          'Tab **"Thu chi"**: chọn **năm** và **quý**.',
          '**"Thêm khoản thu"**: tài trợ và các khoản thu khác.',
          '**"Thêm khoản chi"**: tiền chi cho việc gì, cho ai.',
          'Xem **liệt kê từng khoản** hoặc **tổng hợp** theo loại, rồi tải Excel, Word, PDF.',
          '**Lệ phí thi thăng đai** tự vào sổ khi bạn xác nhận CLB đã nộp: không nhập lại.',
        ],
        note: '**Lệ phí giải đấu không tính trong sổ này**: dùng "Bảng tổng hợp lệ phí" của từng giải.',
      ),
      _Spec(
        file: 'to-trinh-giai',
        kicker: _partD,
        title: 'CLB gửi tờ trình xin tổ chức giải',
        icon: Icons.assignment_outlined,
        shot: s['requests'],
        steps: const [
          'Khung **"Tờ trình xin tổ chức giải"** ở đầu tab **"Giải đấu"**; "Việc cần xử lý" cũng báo khi có tờ trình mới.',
          'Mỗi dòng: tên giải, CLB, ngày, địa điểm, số VĐV dự kiến.',
          '**"Xem tờ trình"** để đọc bản CLB gửi (in, tải Word, PDF).',
          'Đồng ý: **"Duyệt & cấp số"** (trang sau). Chưa đồng ý: **"Không duyệt"** và ghi lý do.',
          '**"Sổ số quyết định"**: sổ chung đánh số mọi quyết định /QĐ-LĐKRT.',
        ],
        note: 'Giải được duyệt thì **thư ký giải** tạo giải từ quyết định. Lệ phí của giải do CLB tổ chức **không qua Văn phòng**.',
      ),
      _Spec(
        file: 'duyet-cap-so',
        kicker: _partD,
        title: 'Duyệt và cấp số quyết định cho phép',
        icon: Icons.verified_outlined,
        shot: s['requestApprove'],
        steps: const [
          'Chọn **ngày ra quyết định**.',
          'Bấm **"Duyệt & cấp số"**: trang lấy **số tiếp theo** trong sổ, CLB nhận thông báo kèm số.',
          'Bấm **"Quyết định"** trên dòng đã duyệt để xem trước, in, tải, hoặc **"Gửi bản tự tạo cho CLB"**.',
        ],
        note: 'Trang web không in con dấu và chữ ký: in ra, ký, đóng dấu bản chính thức.',
      ),
      _Spec(
        file: 'so-so-quyet-dinh',
        kicker: _partD,
        title: 'Sổ số quyết định',
        icon: Icons.format_list_numbered_rounded,
        shot: s['decisionBook'],
        steps: const [
          'Mọi quyết định có số **/QĐ-LĐKRT** (tổ chức giải, Ban tổ chức, Ban giám khảo, công nhận kết quả…) lấy số từ **một sổ chung mỗi năm**.',
          '**Đầu năm**: bấm **"Đặt số tiếp theo"** theo sổ giấy của Liên đoàn (không đặt thì sổ đánh từ số 1).',
          'Ở các ô số quyết định khác, nút **"Cấp số từ sổ"** lấy số kế tiếp; quyết định đã có số thì giữ nguyên.',
          '**"Sửa số"** khi cần chỉnh; trang không cho hai quyết định trùng số.',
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
  File('${dir.path}/Hướng dẫn công việc Văn phòng Liên đoàn.pdf').writeAsBytesSync(bytes);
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
    'Tài khoản, mã QR và xác nhận lệ phí thi',
    'Chấm kết quả, quyết định công nhận, cập nhật hồ sơ',
    'In giấy chứng nhận, giấy khen thủ khoa, bản điện tử',
    'Ban giám khảo CLB đề xuất, võ sinh CLB bổ sung sau khi xác nhận',
    'CLB gửi tờ trình bản giấy: tạo kỳ thi, đọc quyết định, nhập Excel',
  ];
  static const _b = [
    'Ai làm việc gì, từ đặt mức lệ phí đến tổng hợp',
    'Nhập tài khoản nhận tiền của giải',
    'Đối chiếu, xác nhận, thu phần còn thiếu',
    'Gửi mã QR cho đơn vị, xuất bảng tổng hợp',
    'Phần C: sổ thu chi hàng quý',
    'Phần D: tờ trình xin tổ chức giải, sổ số quyết định',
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
            _part('Phần B, C, D · Lệ phí giải, thu chi, quyết định', Icons.payments_outlined, _b),
          ]),
        ),
        const SizedBox(height: 12),
        const _Note('Các việc khác của giải (đăng ký, thẻ, kết quả, in giấy) nằm trong **Hướng dẫn công việc của Thư ký giải**.'),
      ]);
}

/// The life of a belt exam, who does each step.
class _Flow extends StatelessWidget {
  final List<(String, String, bool)> _steps;
  final String _intro;
  final String _note;

  const _Flow()
      : _steps = _exam,
        _intro = 'Ô đỏ là việc của **Văn phòng Liên đoàn**, ô xám là việc của **câu lạc bộ**. Các trang sau đi lần lượt từng bước.',
        _note = 'Kỳ thi của **liên đoàn** đi cùng các bước, chỉ khác là quyết định gửi cho **mọi câu lạc bộ**.';

  /// The fees of a tournament the federation runs.
  const _Flow.fees()
      : _steps = _fees,
        _intro = 'Ô đỏ là việc của **Văn phòng Liên đoàn**, ô xám là việc của **thư ký giải** và **các đơn vị** tham gia.',
        _note = 'Thư ký giải và admin Liên đoàn **cũng xác nhận được** lệ phí: thống nhất một người theo dõi sao kê để không xác nhận nhầm.';

  static const _fees = [
    ('Thư ký giải', 'Đặt mức lệ phí khi tạo giải: cá nhân, đồng đội, đăng ký muộn', false),
    ('Văn phòng Liên đoàn', 'Nhập tài khoản nhận lệ phí của giải', true),
    ('Đơn vị', 'Đăng ký VĐV; trang tự tính tiền và hiện mã QR', false),
    ('Đơn vị', 'Quét mã, chuyển khoản đúng số tiền và nội dung', false),
    ('Văn phòng Liên đoàn', 'Đối chiếu sao kê, xác nhận đơn vị đã nộp đủ', true),
    ('Văn phòng Liên đoàn', 'Nhắc đơn vị chưa nộp, thu phần đăng ký thêm', true),
    ('Thư ký giải', 'In thẻ: mã QR trên thẻ hợp lệ khi đã xác nhận', false),
    ('Văn phòng Liên đoàn', 'Khóa đăng ký xong: xuất bảng tổng hợp lệ phí', true),
  ];

  static const _exam = [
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
        _rich(_intro, size: 20),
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
                      Expanded(
                        child: Text(who.toUpperCase(),
                            style: _t(16, weight: FontWeight.w800, color: ours ? UIColor.redDark : UIColor.textMuted).copyWith(letterSpacing: 1.2)),
                      ),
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
        _Note(_note),
      ]);
}

class _Reminders extends StatelessWidget {
  const _Reminders();

  static const _items = [
    'Sau mỗi lần trang web được cập nhật, nếu thấy giao diện cũ: bấm **Ctrl + Shift + R** để tải lại.',
    'Để yên **30 phút** trang tự đăng xuất; việc đang nhập dở chưa lưu sẽ mất.',
    'Kết quả chấm chỉ được ghi khi bấm **"Lưu kết quả"**; đóng cửa sổ khi còn kết quả chưa lưu, trang sẽ hỏi lại.',
    'Chỉ **xác nhận lệ phí** khi tiền **đã có trong sao kê**: mã QR trên giấy chứng nhận đai và trên thẻ thi đấu hợp lệ từ lúc đó.',
    'Trang web **không in con dấu, chữ ký**: luôn in ra, ký, đóng dấu rồi gửi bản đã ký.',
    'In lên phôi: khổ **A4**, tỷ lệ **100 %**, lề **"Không"**; in trang thử trước khi in hàng loạt.',
    '**"Hủy cập nhật vào hồ sơ"** chỉ dùng khi cập nhật nhầm: đai trở về như trước, giấy bị thu hồi.',
    'Đổi mức lệ phí giải: **thư ký giải hoặc admin**. Đặt lại mật khẩu hoặc gặp lỗi: liên hệ **admin Liên đoàn**.',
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
