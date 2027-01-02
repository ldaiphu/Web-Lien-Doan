// Renders the picture guide "Hướng dẫn công việc của Thư ký giải": the organiser's work on a tournament,
// from creating it to the medal standings. The screens are taken from the real app, driven step by step
// on made-up demo data (no real club, person or account), then laid out one step per page with numbered
// marks. One 1920 × 1080 PNG per page and a PDF of all pages (A4 landscape).
//
//   cd presentation
//   flutter test tool/secretary_guide/secretary_guide_test.dart --dart-define=SECRETARY_GUIDE_OUT=<absolute folder>
//
// Without SECRETARY_GUIDE_OUT the test is skipped. PDF previews and the podium screen open in a browser
// window, which a test cannot draw, so the pages describe them in words instead of showing them.
import 'dart:async';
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
import 'package:presentation/screen/admin/bracket_board.dart';
import 'package:presentation/screen/admin/brackets_dialog.dart';
import 'package:presentation/screen/admin/set_draws_dialog.dart';
import 'package:presentation/screen/admin/set_draws_import.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart';
import 'package:presentation/screen/tournaments/draw_screen.dart';
import 'package:presentation/screen/admin/set_changes_dialog.dart';
import 'package:presentation/screen/admin/set_results_import.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/screen/tournaments/weigh_station.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';
import '../../test/preview_results_export.dart' show seedResultsExportDemo;

const _out = String.fromEnvironment('SECRETARY_GUIDE_OUT');

/// `--dart-define=SECRETARY_GUIDE_RAW=true` also keeps every whole screen in `<out>/raw/`.
const _raw = bool.fromEnvironment('SECRETARY_GUIDE_RAW');

/// The app is driven at 1200 logical px wide (other sizes where a page needs it) and captured at 2×;
/// pages are laid out at 1600 × 900 and saved at 1.2× (1920 × 1080).
const _desktop = Size(1200, 860);
const _shotRatio = 2.0;
const _page = Size(1600, 900);
const _ratio = 1.2;

const _title = 'Hướng dẫn công việc của Thư ký giải';
const _secretary = 'tk.giai';
const _matPassword = 'tham-mot-mau';

// Visibly made-up units, people and tournament.
const _units = {'c1': 'CLB Karate Mẫu Một', 'c2': 'CLB Karate Mẫu Hai', 'c3': 'CLB Karate Mẫu Ba'};
const _tournamentName = 'Giải mẫu Karate các CLB mở rộng năm 2027';
const _guestUnit = 'Võ đường Karate Mẫu Bốn';
const _kataBoys = 'Kata cá nhân nam từ 11-15 tuổi';
const _kumite45 = 'Kumite cá nhân nam từ 11-15 tuổi 45kg';

void main() {
  testWidgets(_title, (tester) async {
    await _loadFonts();
    debugDisableShadows = false;
    final dir = Directory(_out)..createSync(recursive: true);
    try {
      final shots = await _capture(tester);
      final pages = _pages(shots);
      await _render(tester, pages, dir);
    } finally {
      debugDisableShadows = true;
      // ignore: invalid_use_of_visible_for_testing_member
      SetResultsImportDialog.debugPick = null;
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
    ..[loginToEmail(_secretary)] = (StaffRole.tournamentSecretary, null, null)
    ..[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.tournamentGrants[loginToEmail('ketoan')] = {'t1': TournamentAccessLevel.view};

  // made-up names for every unit, in the clubs, the directory and the results
  repo.clubList
    ..clear()
    ..addAll([
      for (final MapEntry(:key, :value) in _units.entries) Club(id: key, name: value),
      const Club(id: 'g1', name: 'Võ đường Karate Mẫu Năm', guest: true, guestTournamentId: 't1'),
    ]);
  repo.contactList
    ..clear()
    ..addAll(const [
      ClubContact(id: 'c1', name: 'CLB Karate Mẫu Một', area: 'Đà Lạt'),
      ClubContact(id: 'c2', name: 'CLB Karate Mẫu Hai', area: 'Bảo Lộc'),
      ClubContact(id: 'c3', name: 'CLB Karate Mẫu Ba', area: 'Đức Trọng'),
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

  // the tournament as the organisers set it up
  final t = repo.tournamentList.single;
  repo.tournamentList[0] = Tournament(
    id: t.id,
    name: t.name,
    startDate: t.startDate,
    days: t.days,
    location: t.location,
    decisionNo: '12/QĐ-LĐKLĐ',
    registrationOpensAt: DateTime(2026, 12, 1),
    registrationDeadline: t.registrationDeadline,
    description: 'Mỗi đơn vị gửi danh sách có chữ ký và đóng lệ phí trước ngày họp chuyên môn.',
    categories: t.categories,
    categoryAges: t.categoryAges,
    categoryKinds: t.categoryKinds,
    feeIndividual1: t.feeIndividual1,
    feeIndividual2: t.feeIndividual2,
    feeTeam4: t.feeTeam4,
    feeLate: 50000,
    signerName: 'Phạm Văn Mẫu',
    signerTitle: 'Trưởng ban tổ chức',
    certificateIssuer: 'Liên đoàn Karate tỉnh Lâm Đồng',
  );

  // where the units pay (no such account)
  repo.accountList.add(const PaymentAccount(tournamentId: 't1', bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU'));

  // the unit that signed up without being a federation club
  repo.tournamentAccountList.addAll(const [
    Coach(userId: 'u-ta1', email: 'vo.duong.mau@karatelamdong.test', fullName: 'Hoàng Văn Mẫu', clubId: 'g1', active: true, tournamentId: 't1'),
  ]);

  // one unit's fee is in
  repo.feeList.add(FeeConfirmation(kind: FeeKind.tournament, eventId: 't1', clubId: 'c1', confirmedAt: DateTime(2027, 3, 1, 10)));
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

  /// Closes only the dialog on top.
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

/// "Bốc thăm & sơ đồ": SET's draw taken over (a made-up so-do-SET.csv in a shuffled order), the second
/// screen, then the same tournament switched to drawing on the site, a bout result and the scoreboard.
/// Leaves t1 drawn on the site, with brackets, and no dialog open.
Future<void> _captureBrackets(WidgetTester tester, _Cam cam, Map<String, _Shot> shots, FakeRepository repo) async {
  final state = cam.state;
  final t = state.tournamentById('t1')!;
  Finder startsWith(String k) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(k));
  List<(int, Rect)> numbered(List<Finder> fs, {double pad = 3}) =>
      [for (final (i, f) in fs.where((f) => f.evaluate().isNotEmpty).indexed) (i + 1, cam.rect(f, pad: pad))];
  BuildContext root() => tester.element(find.byType(Scaffold).first);

  final csv = StringBuffer('"event";"category";"team";"pool";"pos";"person";"birth";"club";"team_name"\r\n');
  for (final c in t.categories.where((c) => !t.isTeam(c))) {
    final regs = repo.registrationList.where((r) => r.tournamentId == 't1' && r.category == c).toList();
    if (regs.length < 2) continue;
    // SET's order, not the list's
    for (final (pos, r) in [...regs.skip(1), regs.first].indexed) {
      final words = r.fullName.trim().split(RegExp(r'\s+'));
      final person = words.length < 2 ? r.fullName : '${words.first}_${words.skip(1).join(' ')}';
      final unit = SetEntryExport.clubName(state.unitName('t1', r.clubId));
      final fields = [_tournamentName, SetEntryExport.categoryName(c), '', '1', '$pos', person, '${r.birthYear}-01-01', '$unit(X)', ''];
      csv.write('${fields.map((f) => '"$f"').join(';')}\r\n');
    }
  }
  // ignore: invalid_use_of_visible_for_testing_member
  SetDrawsImportDialog.debugPick = () async => PickedFile(Uint8List.fromList(utf8.encode(csv.toString())), 'so-do-SET.csv', 'text/csv');
  try {
    // ignore: unawaited_futures
    showBracketsDialog(root(), t);
    await cam.settle();
    await cam.tap(_key('brackets-set-import'));
    await cam.tap(_key('set-draws-pick'));
    shots['set-import'] = await cam.shot(
        crop: cam.rect(_dialog(), pad: 16),
        marks: numbered([_key('set-draws-tool'), _key('set-draws-pick'), _key('set-draws-summary'), _key('set-draws-save')]),
        badgeAt: const {3: AxisDirection.left});
    await cam.tap(_key('set-draws-save'));
  } finally {
    // ignore: invalid_use_of_visible_for_testing_member
    SetDrawsImportDialog.debugPick = null;
  }
  shots['brackets-set'] = await cam.shot(
      crop: cam.rect(_dialog(), pad: 16),
      marks: numbered([
        _key('brackets-set-import'),
        _key('brackets-show-all'),
        _key('brackets-screen'),
        _key('brackets-print-all'),
        _key('brackets-print-units'),
        _key('brackets-publish'),
        startsWith('bracket-row:'),
      ]),
      badgeAt: const {7: AxisDirection.left});
  await cam.closeDialogs();

  // the second screen opens in its own window: shown here on its own, after the names came in
  final drawn = [for (final c in t.categories) if (state.bracketOf('t1', c) != null) c]
    ..sort((a, b) => state.bracketOf('t1', b)!.entrants.length.compareTo(state.bracketOf('t1', a)!.entrants.length));
  final category = drawn.first;
  final b = state.bracketOf('t1', category)!;
  final nav = Navigator.of(root());
  await cam.resize(const Size(1280, 720));
  // ignore: unawaited_futures
  nav.push(MaterialPageRoute<void>(
      builder: (_) => DrawScreen(stepMs: 20, holdSeconds: 600, initial: DrawShow.of(b, event: t.name, category: category, mat: 1))));
  for (var i = 0; i < 4; i++) {
    await cam.settle();
  }
  shots['draw-screen'] = await cam.shot();
  nav.pop();
  await cam.resize(const Size(1200, 1500));

  // the same tournament drawn on the site
  await state.saveTournament(t.copyWith(drawsInSet: false));
  final web = state.tournamentById('t1')!;
  // ignore: unawaited_futures
  showBracketsDialog(root(), web);
  await cam.settle();
  shots['brackets-web'] = await cam.shot(
      crop: cam.rect(_dialog(), pad: 16),
      marks: numbered([
        _key('brackets-draw-all'),
        startsWith('bracket-draw:'),
        startsWith('bracket-print:'),
        startsWith('bracket-bouts:'),
      ]),
      badgeAt: const {2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.left});
  final kumite = startsWith('bracket-bouts:Kumite');
  final boutsOf = (tester.widget(kumite.first).key! as ValueKey<String>).value.substring('bracket-bouts:'.length);
  await cam.tap(kumite);
  final board = startsWith('bracket-scoreboard:');
  final boutKey = (tester.widget(board.first).key! as ValueKey<String>).value.substring('bracket-scoreboard:'.length);
  shots['bouts'] = await cam.shot(
      crop: cam.rect(_dialog(), pad: 16),
      marks: [(1, cam.rect(startsWith('bracket-win:').first, pad: 3)), (1, cam.rect(startsWith('bracket-win:').last, pad: 3)), (2, cam.rect(board, pad: 3))],
      badgeAt: const {1: AxisDirection.right, 2: AxisDirection.up});
  await cam.closeDialogs();

  // the control bracket of the largest category, its first bout decided
  await cam.resize(const Size(1040, 520));
  final semi = state.bracketOf('t1', category)!;
  final first = semi.play.readyBouts.first;
  await state.setBracketBout(semi, first.key, BoutResult(winner: first.a, loser: first.b, score: '4 – 1'));
  // ignore: unawaited_futures
  showBracketBoard(root(), web, category);
  await cam.settle();
  final second = state.bracketOf('t1', category)!.play.readyBouts.first;
  shots['board'] = await cam.shot(marks: [
    (1, cam.rect(_key('bracket-board:${second.key}'), pad: 3)),
    (2, cam.rect(_key('bracket-board-next'), pad: 3)),
    (3, cam.rect(_key('bracket-board-reload'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.right, 2: AxisDirection.down, 3: AxisDirection.down});
  await cam.closeDialogs();

  // the scoreboard opens in its own window too: the clock, then the same bout won, with the next one waiting
  await cam.resize(const Size(1200, 1500));
  final bouts = state.bracketOf('t1', boutsOf)!;
  // ignore: unawaited_futures
  nav.push(MaterialPageRoute<void>(
      builder: (_) => ScaffoldMessenger(child: ScoreboardControl(tournamentId: 't1', bracketId: bouts.id, boutKey: boutKey))));
  await cam.settle();
  shots['scoreboard'] = await cam.shot(crop: Rect.fromLTRB(0, 0, 1200, cam.rect(startsWith('sb-score:aka:'), pad: 0).top - 110), marks: [
    (1, cam.rect(_key('sb-open-screen'), pad: 4)),
    (2, cam.rect(_key('sb-open-screen-2'), pad: 4)),
    (3, cam.rect(_key('sb-time'), pad: 4)),
    (4, cam.rect(_key('sb-clock'), pad: 4)),
  ], badgeAt: const {3: AxisDirection.left, 4: AxisDirection.left});
  for (var i = 0; i < 3; i++) {
    await cam.tap(_key('sb-score:aka:3'));
  }
  final scores = cam.union([startsWith('sb-score:aka:').first, startsWith('sb-score:ao:').last, _key('sb-next-bout'), _key('sb-new')], pad: 0);
  shots['scoreboard-score'] = await cam.shot(crop: Rect.fromLTRB(scores.left - 40, scores.top - 148, 1200, scores.bottom + 24), marks: [
    (1, cam.union([startsWith('sb-score:aka:').first, startsWith('sb-score:aka:').last], pad: 4)),
    (2, cam.union([startsWith('sb-pen:aka:').first, startsWith('sb-pen:aka:').last], pad: 4)),
    (3, cam.rect(_key('sb-undo'), pad: 4)),
    (4, cam.rect(_key('sb-next-bout'), pad: 4)),
  ], badgeAt: const {1: AxisDirection.left, 4: AxisDirection.left});
  nav.pop();
  await cam.settle();

  // what the first mat's account sees in place of the site
  await cam.resize(const Size(1000, 640));
  await state.signOut();
  await state.signIn(repo.matAccountList.first.login, _matPassword);
  await cam.settle();
  shots['mat-desk'] = await cam.shot(
      crop: const Rect.fromLTWH(0, 0, 1000, 560),
      marks: numbered([
        _key('mat-desk-title'),
        startsWith('mat-desk-next:'),
        startsWith('mat-desk-board:'),
        _key('mat-desk-sign-out'),
      ]),
      badgeAt: const {1: AxisDirection.right});
  await state.signOut();
  await state.signIn(_secretary, FakeRepository.password);
  await cam.settle();
}

/// Drives the app through the thư ký giải's work and keeps every screen the pages need, by name.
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
  await cam.type(login, _secretary);
  await cam.type(password, FakeRepository.password);
  final signIn = find.descendant(of: find.byType(AccessGate), matching: _btn('Đăng nhập'));
  shots['login'] = await cam.shot(
    crop: cam.union([find.text('Đăng nhập liên đoàn'), signIn, find.text('Quên mật khẩu?')], pad: 40),
    marks: [
      (1, cam.rect(login, pad: 3)),
      (2, cam.rect(password, pad: 3)),
      (3, cam.rect(signIn, pad: 3)),
    ],
  );
  await cam.tap(signIn);
  state.go(AppPage.admin);
  await cam.settle();
  expect(state.isStaff, isTrue, reason: 'the thư ký giải did not sign in');

  // ---- the admin page: what waits, the tournaments tab and its list
  await cam.resize(const Size(1200, 1100));
  await cam.tap(_key('admin-tab:$_kTabTournaments'));
  final nav = find.descendant(of: find.byType(Sidebar), matching: find.text('Quản trị viên'));
  var row = _rowOf(_tournamentName, 'Chỉnh sửa');
  shots['admin'] = await cam.shot(crop: Rect.fromLTRB(0, 0, 1200, cam.rect(row).bottom + 30), marks: [
    (1, cam.rect(find.ancestor(of: nav, matching: find.byType(InkWell)).first)),
    (2, cam.rect(_key('admin-todo'))),
    (3, cam.rect(_key('admin-tab:$_kTabTournaments'))),
    (4, cam.rect(_key('tournament-create'))),
    (5, cam.rect(row, pad: 3)),
  ]);

  // ---- the row's buttons
  // wide enough for the buttons to take two lines, numbered above the first and below the second
  await cam.resize(const Size(1700, 900));
  row = _rowOf(_tournamentName, 'Chỉnh sửa');
  await cam.reveal(row);
  final rowRect = cam.rect(row, pad: 12);
  final buttons = [
    _btnIn(row, 'Lệ phí'),
    _btnIn(row, 'Quyền truy cập'),
    _key('tournament-exports:t1'),
    _btnIn(row, 'Xuất thẻ'),
    _key('tournament-decisions:t1'),
    _key('tournament-referees:t1'),
    _key('tournament-report:t1'),
    _key('tournament-brackets:t1'),
    _key('tournament-schedule:t1'),
    _btnIn(row, 'Kết quả & trao huy chương'),
    _btnIn(row, 'Khóa ngay'),
    _btnIn(row, 'Chỉnh sửa'),
    _btnIn(row, 'Xóa'),
  ];
  shots['row'] = await cam.shot(
    crop: Rect.fromLTRB(rowRect.left, rowRect.top, rowRect.right, rowRect.bottom + 16),
    marks: [for (final (i, b) in buttons.indexed) (i + 1, cam.rect(b, pad: 2))],
    badgeAt: {for (var i = 1; i <= buttons.length; i++) i: i <= 9 ? AxisDirection.up : AxisDirection.down},
  );
  await cam.resize(_desktop);

  // ---- a new tournament from its regulation and the federation's letter (made-up Word files)
  PickedFile docx(String name, List<String> lines) => PickedFile(
        buildZip({
          'word/document.xml': utf8.encode('<w:document><w:body>'
              '${lines.map((l) => '<w:p><w:r><w:t>${const HtmlEscape(HtmlEscapeMode.element).convert(l)}</w:t></w:r></w:p>').join()}'
              '</w:body></w:document>'),
        }),
        name,
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
  await cam.resize(const Size(1200, 1000));
  await cam.tap(_key('tournament-create'));
  debugPickFile = () async => docx('dieu-le-mau.docx', [
        'ĐIỀU LỆ',
        'Giải Karate các CLB Mẫu mở rộng năm 2027',
        'II. THỜI GIAN VÀ ĐỊA ĐIỂM',
        '2. Khai mạc và Thi đấu: Lúc 7h30 ngày 18/04/2027 tại Nhà thi đấu Mẫu.',
        'III. LỆ PHÍ',
        '- Lệ phí thi đấu cá nhân: 250.000 VNĐ',
        '- Lệ phí thi đấu nội dung cá nhân thứ 2: 150.000 VNĐ',
        '- Lệ phí thi đấu đồng đội: 700.000 VNĐ',
        'Các đoàn gửi bản đăng ký chính thức trước ngày 10/04/2027.',
        'IV. NỘI DUNG THI ĐẤU',
        '1. Nhóm 1: đến 10 tuổi',
        '- Kata cá nhân nam, nữ.',
        '- Kumite cá nhân nam, nữ: 25kg, 30kg, trên 30kg.',
        '2. Nhóm 2: 11-15 tuổi',
        '- Kata cá nhân nam, nữ.',
        '- Kata đồng đội nam, nữ.',
        'V. LUẬT THI ĐẤU',
      ]);
  await cam.tap(_key('tournament-read-regulation'));
  debugPickFile = () async => docx('cong-van-mau.docx',
      ['LIÊN ĐOÀN KARATE', 'Số: 9 /LĐKRT-VP', 'Lâm Đồng, ngày 05 tháng 03 năm 2027', 'V/v tổ chức giải Karate các CLB Mẫu mở rộng năm 2027']);
  await cam.tap(_key('tournament-read-decision'));
  debugPickFile = null;
  shots['form-papers'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('tournament-read-regulation'))),
    (2, cam.rect(_key('tournament-read-decision'))),
    (3, cam.rect(_key('tournament-papers-note'))),
    (4, cam.union([_key('tournament-name'), _field('Số quyết định tổ chức')])),
  ]);
  await cam.closeDialogs();
  await cam.resize(_desktop);

  // ---- the tournament form, step by step (the same form makes a new tournament)
  await cam.resize(const Size(1200, 1000));
  await cam.tap(_btnIn(row, 'Chỉnh sửa'));
  const stepNames = ['info', 'categories', 'fees', 'media', 'review'];
  Rect stepRow() => cam.union([for (final n in stepNames) _key('tournament-step:$n')], pad: 6);
  final save = _btn('Lưu thay đổi');
  await cam.tap(_key('tournament-step:info'));
  shots['form-info'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, stepRow()),
    (2, cam.union([_field('Tên giải đấu *'), _field('Số quyết định tổ chức')])),
    (3, cam.union([_field('Ngày bắt đầu thi đấu *'), _field('Số ngày thi đấu *')])),
    (4, cam.union([_field('Bắt đầu đăng ký (từ đầu ngày)'), _field('Hạn đăng ký (hết ngày)')])),
    (5, cam.union([_field('Địa điểm'), _field('Ghi chú cho câu lạc bộ')])),
    (6, cam.rect(find.ancestor(of: find.textContaining('file điều lệ'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)))),
    (7, cam.union([_btn('Tiếp tục'), save])),
  ], badgeAt: const {6: AxisDirection.down});
  await cam.tap(_key('tournament-step:categories'));
  shots['form-categories'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, stepRow()),
    (2, cam.union([_key('new-category-name'), _key('new-category-add')])),
    (3, cam.rect(find.ancestor(of: find.textContaining(RegExp(r'^Cá nhân \(\d+\)$')), matching: find.byType(Scrollbar)).first, pad: 2)),
    (4, cam.union([find.ancestor(of: _key('allow-age-up'), matching: find.byType(Row)).first, find.ancestor(of: _key('draws-in-set'), matching: find.byType(Row)).first])),
    (5, cam.rect(_key('category-quick-open'), pad: 3)),
    (6, cam.rect(_key('category-import-open'), pad: 3)),
  ], badgeAt: const {5: AxisDirection.left, 6: AxisDirection.right});
  await cam.tap(_key('category-quick-open'));
  await cam.type(_key('quick-age:0'), 'đến 10');
  for (final kind in ['kata:single:Nam', 'kata:single:Nữ', 'kumite:single:Nam', 'kumite:single:Nữ']) {
    final chip = _key('quick-kind:0:$kind');
    if (!tester.widget<FilterChip>(chip).selected) await cam.tap(chip);
  }
  await cam.type(_key('quick-weights:0:Nam'), '30, 35, 40');
  await cam.type(_key('quick-weights:0:Nữ'), '25, 30');
  await cam.reveal(_key('quick-age:0'), alignment: 0.1);
  shots['quick'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('quick-age:0'), pad: 3)),
    (2, cam.union([_key('quick-kind:0:kata:single:Nam'), _key('quick-kind:0:kumite:team:Nữ')])),
    (3, cam.union([_key('quick-weights:0:Nam'), _key('quick-weights:0:Nữ')], pad: 3)),
    (4, cam.rect(_key('quick-add-age'), pad: 3)),
    (5, cam.rect(_key('quick-summary'), pad: 4)),
    (6, cam.rect(_key('quick-save'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.right, 5: AxisDirection.left});
  await cam.closeTop();
  await cam.tap(_key('tournament-step:fees'));
  shots['form-fees'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, stepRow()),
    (2, cam.union([_field('Cá nhân – nội dung thứ 1'), _field('Đồng đội tối đa 7 người (mỗi đội)')])),
    (3, cam.rect(_field('Lệ phí đăng ký muộn (mỗi VĐV, trừ VĐV admin Liên đoàn thêm)'))),
    (4, cam.union([
      _field('Người ký giấy chứng nhận của giải (chỉ hiện ở trang xác nhận mã QR)'),
      _field('Cơ quan cấp giấy chứng nhận (phần xác nhận trên giấy chứng nhận của giải)'),
    ])),
  ]);
  await cam.tap(_key('tournament-step:media'));
  await cam.resize(const Size(1200, 1250));
  Finder slot(String label, Type type) => find.ancestor(of: find.text(label), matching: find.byType(type)).first;
  shots['form-media'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, stepRow()),
    (2, cam.union([slot('Ảnh nền thẻ giải (ngang)', Wrap), slot('Logo giải (thẻ và màn hình trao huy chương)', Wrap)])),
    (3, cam.union([slot('Phôi thẻ vận động viên', Row), slot('Phôi thẻ cán bộ đơn vị', Row)])),
    (4, cam.rect(_btn('Chỉnh vùng thông tin trên thẻ'))),
    (5, cam.rect(_key('card-logo'))),
  ], badgeAt: const {4: AxisDirection.right, 5: AxisDirection.right});
  await cam.resize(const Size(1200, 1000));
  await cam.tap(_key('tournament-step:review'));
  shots['form-review'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, stepRow()),
    (2, cam.union([find.text('Đã đủ để lưu'), find.text('Lệ phí chỉ gồm chữ số, tối đa 1 tỷ đồng')])),
    (3, cam.rect(_boxOf(find.text('Tên giải')).first, pad: 2)),
    (4, cam.rect(save)),
  ], badgeAt: const {2: AxisDirection.right});
  await cam.closeDialogs();

  // ---- fees
  await cam.resize(const Size(1440, 900));
  row = _rowOf(_tournamentName, 'Chỉnh sửa');
  await cam.tap(_btnIn(row, 'Lệ phí'));
  shots['fees'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_inDialog(_btn('Xác nhận đã nộp đủ')))),
    (2, cam.rect(_inDialog(_btn('Đã nộp · Hủy')))),
    (3, cam.union([_inDialog(_btn('Danh sách VĐV kèm lệ phí')), _inDialog(_btn('Bảng tổng hợp lệ phí'))])),
    (4, cam.rect(_key('payment-account-edit'), pad: 3)),
    (5, cam.rect(_inDialog(_btn('Mã QR')), pad: 3)),
  ], badgeAt: const {1: AxisDirection.right, 2: AxisDirection.right, 5: AxisDirection.right});
  await cam.closeDialogs();
  await cam.resize(const Size(1200, 900));

  // ---- access for other staff
  await cam.tap(_btnIn(_rowOf(_tournamentName, 'Chỉnh sửa'), 'Quyền truy cập'));
  final grantText = find.descendant(of: _dialog(), matching: find.textContaining('ketoan')).first;
  final dialogRect = cam.rect(_dialog(), pad: 0);
  final textRect = cam.rect(grantText, pad: 0);
  shots['access'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, Rect.fromLTRB(dialogRect.left + 14, textRect.top - 14, dialogRect.right - 14, textRect.bottom + 30)),
    (2, cam.rect(find.descendant(of: _dialog(), matching: find.byType(AppDropdown<TournamentAccessLevel?>)).last)),
  ], badgeAt: const {2: AxisDirection.down});
  await cam.closeDialogs();

  // ---- "Quyết định của giải": the plan and the organising committee, numbered from the book
  await cam.resize(const Size(1200, 1500));
  await cam.tap(_key('tournament-decisions:t1'));
  await cam.tap(_key('decision-issue:${DecisionKind.tournamentPlan}'));
  for (final (i, name) in [(0, 'Phạm Văn Mẫu'), (1, 'Trần Thị Mẫu'), (2, 'Lê Văn Mẫu')]) {
    await cam.type(_key('tdec-member-name:$i'), name);
  }
  for (final (i, position) in [(0, 'Chủ tịch Liên đoàn'), (1, 'Tổng thư ký'), (2, 'Ủy viên Ban chấp hành')]) {
    await cam.type(_key('tdec-member-position:$i'), position);
  }
  await cam.tap(_key('tdec-member-salutation:1'));
  await cam.tap(find.text('Bà').last);
  shots['decisions'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('tdec-plan-number'), _key('decision-issue:${DecisionKind.tournamentPlan}')], pad: 6)),
    (2, cam.rect(_key('tdec-plan-preview'))),
    (3, cam.union([_key('tdec-member-name:0'), _key('tdec-member-role:2')], pad: 6)),
    (4, cam.rect(_key('tdec-member-pick'))),
    (5, cam.rect(_key('tdec-committee-preview'))),
    (6, cam.rect(_key('tdec-save'))),
  ], badgeAt: const {2: AxisDirection.right, 4: AxisDirection.left, 5: AxisDirection.right, 6: AxisDirection.left});
  await cam.closeDialogs();

  // ---- a club's approved request: the tournament is made from its decision
  final now = DateTime.now();
  repo.tournamentRequestList.add(TournamentRequest(
    id: 'treq1',
    clubId: repo.clubList.first.id,
    name: 'Giải Karate CLB mở rộng (mẫu)',
    startDate: DateTime(now.year + 1, 4, 18),
    days: 2,
    location: 'Nhà thi đấu Mẫu, số 1 đường Mẫu',
    commune: kLamDongCommunes.first,
    expectedAthletes: 180,
    status: TournamentRequestStatus.approved,
    decisionNo: 18,
    decisionDate: now.subtract(const Duration(days: 1)),
    createdAt: now.subtract(const Duration(days: 3)),
  ));
  await state.refresh();
  await cam.settle();
  final requests = _key('tournament-requests-admin');
  await cam.reveal(requests, alignment: 0);
  shots['request-create'] = await cam.shot(crop: cam.rect(requests, pad: 12), marks: [
    (1, cam.rect(find.descendant(of: requests, matching: find.text('Giải Karate CLB mở rộng (mẫu)')).first, pad: 6)),
    (2, cam.rect(_key('treq-decision:treq1'))),
    (3, cam.rect(_key('treq-create:treq1'))),
  ], badgeAt: const {2: AxisDirection.down, 3: AxisDirection.down});
  repo.tournamentRequestList.clear();
  await state.refresh();
  await cam.settle();

  // ---- "Danh sách tổng đăng ký"
  await cam.resize(const Size(1500, 1500));
  final overview = _key('tournament-overview');
  final regTitle = find.textContaining('Danh sách tổng đăng ký');
  await cam.reveal(regTitle, alignment: 0);
  final regPanel = _panelOf(overview).first;
  final dropdowns = find.descendant(of: regPanel, matching: find.byType(AppDropdown<String?>));
  final top = cam.union([regTitle, overview], pad: 22);
  shots['overview'] = await cam.shot(crop: Rect.fromLTRB(top.left, top.top, top.right, cam.rect(_key('tournament-checks'), pad: 0).top - 6), marks: [
    (1, cam.rect(regTitle, pad: 8)),
    (2, cam.union([dropdowns.at(0), dropdowns.at(1)], pad: 6)),
    (3, cam.rect(find.ancestor(of: find.text('Đơn vị tham gia'), matching: find.byType(Wrap)).first)),
  ], badgeAt: const {1: AxisDirection.right});

  // ---- checks before the lists are final, the weigh-in, categories short of entries
  final checks = _key('tournament-checks');
  await cam.tap(find.descendant(of: _key('tournament-check:single'), matching: find.byType(InkWell)));
  await cam.reveal(checks, alignment: 0.2);
  final cks = cam.union([checks, _key('tournament-weigh-in'), _key('tournament-thin')], pad: 18);
  shots['checks'] = await cam.shot(crop: cks, marks: [
    (1, cam.rect(_key('tournament-check:single'), pad: 2)),
    (2, cam.rect(_key('tournament-check:unsigned'), pad: 2)),
    (3, cam.rect(_key('tournament-weigh-in'), pad: 3)),
    (4, cam.rect(_key('tournament-thin'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.right});
  await cam.resize(const Size(1200, 1300));
  await cam.tap(_key('tournament-weigh-in'));
  Future<void> kg(String id, String text) async {
    await cam.type(_key('weigh-kg:$id'), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await cam.settle();
  }
  await kg('r20', '39,6');
  await kg('r4', '41,2');
  final weighed = state.registrations.firstWhere((r) => r.id == 'r4');
  final move = _key('weigh-move:r4');
  await cam.reveal(move);
  shots['weigh'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('weigh-tolerance'), _key('weigh-tolerance-female')], pad: 4)),
    (2, cam.rect(_key('weigh-kg:r4'), pad: 3)),
    (3, cam.union([_key('weigh:r4:ok'), _key('weigh:r4:under')], pad: 4)),
    (4, cam.rect(move, pad: 3)),
    (5, cam.rect(_key('weigh-cancel:r4'), pad: 3)),
    (6, cam.rect(_key('weigh-confirm:${weighed.clubId}'), pad: 3)),
  ], badgeAt: const {
    1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.right,
    4: AxisDirection.down, 5: AxisDirection.down, 6: AxisDirection.right,
  });

  // the unit's trưởng đoàn signs on the screen
  await cam.tap(_key('weigh-confirm:${weighed.clubId}'));
  await cam.type(_key('weigh-signer'), 'Phan Văn Mẫu');
  final pad = _key('weigh-signature');
  await cam.reveal(pad);
  final from = tester.getRect(pad);
  final pen = await tester.startGesture(Offset(from.left + from.width * 0.3, from.center.dy));
  for (var i = 0; i < 40; i++) {
    await pen.moveBy(Offset(from.width * 0.01, (i ~/ 4).isEven ? -7 : 7));
  }
  await pen.up();
  shots['weigh-confirm'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('weigh-signer'), pad: 4)),
    (2, cam.rect(pad, pad: 3)),
    (3, cam.rect(_key('weigh-signature-full'), pad: 3)),
    (4, cam.rect(_key('weigh-confirm-save'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.up});
  await cam.closeTop();
  await cam.closeDialogs();
  await cam.resize(const Size(1200, 900));
  await cam.tap(_key('tournament-thin'));
  Finder starts(String k) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(k));
  shots['thin'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('thin-rule'), pad: 4)),
    (2, cam.rect(starts('thin-merge:'), pad: 3)),
    (3, cam.rect(starts('thin-cancel:'), pad: 3)),
  ], badgeAt: const {2: AxisDirection.down, 3: AxisDirection.down});
  await cam.closeDialogs();

  // ---- the weigh-in by link: the window with the QR code, then the two screens of the scales' tablet
  await cam.resize(const Size(1200, 940));
  await cam.tap(_key('tournament-weigh-link'));
  await cam.tap(_key('weigh-link-open'));
  shots['weigh-link'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('weigh-link-days:1'), _key('weigh-link-days:3')], pad: 4)),
    (2, cam.rect(starts('weigh-link-qr:'), pad: 12)),
    (3, cam.rect(_key('weigh-link-copy'), pad: 3)),
    (4, cam.rect(_key('weigh-link-close'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.right});
  await cam.closeDialogs();
  await cam.resize(const Size(880, 640));
  final scales = Navigator.of(tester.element(find.byType(Scaffold).first));
  // ignore: unawaited_futures
  scales.push(MaterialPageRoute<void>(builder: (_) => WeighStationPage(token: repo.weighLinkList.last.token)));
  await cam.settle();
  await cam.tap(_key('weigh-station-show:all'));
  shots['weigh-station'] = await cam.shot(marks: [
    (1, cam.rect(_key('weigh-station-scan'), pad: 3)),
    (2, cam.union([_key('weigh-station-search'), _key('weigh-station-show:all')], pad: 3)),
    // a row with no weight yet: the number would cover the result of the others
    (3, cam.rect(find.ancestor(of: find.byIcon(Icons.chevron_right_rounded), matching: starts('weigh-station-entry:')), pad: 2)),
    (4, cam.rect(starts('weigh-station-sign:'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.down, 2: AxisDirection.down, 3: AxisDirection.right, 4: AxisDirection.right});
  await cam.resize(const Size(880, 740));
  await cam.tap(_key('weigh-station-show:pending'));
  await cam.tap(starts('weigh-station-entry:'));
  for (final k in const ['4', '3', ',', '2']) {
    await cam.tap(_key('weigh-key:$k'));
  }
  shots['weigh-scale'] = await cam.shot(marks: [
    (1, cam.union([_key('weigh-key:1'), _key('weigh-key:<')], pad: 2)),
    (2, cam.rect(_key('weigh-station-verdict'), pad: 10)),
    (3, cam.rect(_key('weigh-station-save'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.right, 3: AxisDirection.left});
  scales.pop();
  await cam.settle();

  // ---- the units' tournament accounts
  await cam.resize(const Size(1200, 900));
  await cam.reveal(_key('tournament-accounts'), alignment: 0.3);
  shots['accounts'] = await cam.shot(crop: cam.rect(_key('tournament-accounts'), pad: 18), marks: [
    (1, cam.rect(_key('tournament-account:u-ta1'), pad: 3)),
    (2, cam.rect(_btn('Đặt lại mật khẩu'))),
    (3, cam.rect(_key('tournament-account-lock:u-ta1'))),
    (4, cam.rect(_key('tournament-account-remove:u-ta1'))),
  ], badgeAt: const {2: AxisDirection.down, 3: AxisDirection.down, 4: AxisDirection.down});

  // ---- the exports
  await cam.reveal(_key('tournament-exports:t1'));
  await cam.tap(_key('tournament-exports:t1'));
  const exportRows = ['athletes', 'units', 'athletes-units', 'results', 'officials', 'weigh-in-units', 'fees', 'report', 'set'];
  Rect exportRow(String k) {
    final r = cam.rect(_inDialog(_key('tournament-export:$k')), pad: 0);
    return Rect.fromLTRB(r.left - 8, r.top + 5, r.right, r.bottom + 3);
  }
  shots['exports'] = await cam.shot(
    crop: cam.rect(_dialog(), pad: 16),
    marks: [for (final (i, k) in exportRows.indexed) (i + 1, exportRow(k))],
    badgeAt: {for (var i = 1; i <= exportRows.length; i++) i: AxisDirection.left},
  );

  // ---- what changed since the athletes file went to SET: an export "three days ago" (made up)
  // that lacks one entry, still has a withdrawn person and has one athlete in the class before
  final setT = state.tournamentById('t1')!;
  final nowLines = SetEntryExport.of(setT, state.registrations, unitName: (u) => state.unitName('t1', u)).rows;
  final beforeLines = [for (final l in nowLines.skip(1)) [...l]];
  final movedLine = beforeLines.indexWhere((l) => l[7].contains('Kumite cá nhân'));
  if (movedLine >= 0) beforeLines[movedLine][7] = beforeLines[movedLine][7].replaceFirst(RegExp(r'\d+kg'), '30kg');
  beforeLines.add([...nowLines.first]
    ..[3] = 'Thử'
    ..[4] = 'Hoàng Văn');
  repo.setExportList['t1'] = SetExportSnapshot(lines: beforeLines, exportedAt: DateTime(2027, 3, 12, 20, 15));
  await cam.closeDialogs();
  unawaited(showSetChangesDialog(tester.element(find.byType(Scaffold).first), setT));
  await cam.settle();
  shots['set-changes'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('set-changes-since'), pad: 4)),
    (2, cam.union([_key('set-changes-summary'), _key('set-change:0')], pad: 4)),
    (3, cam.rect(_key('set-changes-export'), pad: 4)),
    (4, cam.rect(_key('set-changes-csv'), pad: 3)),
    (5, cam.rect(_key('set-changes-mark'), pad: 3)),
  ], badgeAt: const {4: AxisDirection.up, 5: AxisDirection.up});
  await cam.closeDialogs();

  // ---- A6 cards
  await cam.tap(_btnIn(_rowOf(_tournamentName, 'Chỉnh sửa'), 'Xuất thẻ'));
  shots['cards'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_inDialog(_field('Đơn vị')))),
    (2, cam.rect(_inDialog(find.byWidgetPredicate((w) => w is SegmentedButton)).first)),
    (3, cam.union([_inDialog(_btn('Tải ảnh (ZIP)')), _inDialog(_btn('Tải PDF (A6)'))])),
  ]);
  await cam.closeDialogs();

  // ---- the schedule by mat
  await cam.resize(const Size(1200, 1500));
  await cam.reveal(_key('tournament-schedule:t1'));
  await cam.tap(_key('tournament-schedule:t1'));
  await cam.tap(_key('schedule-mats'));
  await cam.tap(find.text('2 thảm').last);
  await cam.tap(_key('schedule-auto'));
  if (find.text('Xếp lại').evaluate().isNotEmpty) await cam.tap(find.text('Xếp lại').last);
  shots['schedule'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.union([_key('schedule-mats'), _key('schedule-award-end')])),
    (2, cam.rect(_key('schedule-auto'))),
    (3, cam.rect(_key('schedule-mat-panel:1'), pad: 3)),
    (4, cam.rect(_key('schedule-awards'), pad: 3)),
    (5, cam.rect(_key('schedule-publish'))),
    (6, cam.union([_key('schedule-set-draws'), _key('schedule-mat-accounts')])),
  ], badgeAt: const {1: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.left, 5: AxisDirection.down, 6: AxisDirection.down});
  await cam.tap(_key('schedule-publish'));
  await cam.closeDialogs();

  // ---- one account per mat: the first one exists, the second is still to be made
  await cam.resize(const Size(1200, 900));
  final matLogin = await repo.createMatAccount('t1', 1, _matPassword);
  await cam.tap(_key('tournament-schedule:t1'));
  await cam.tap(_key('schedule-mat-accounts'));
  shots['mat-accounts'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('mat-account-create:2'), pad: 3)),
    (2, cam.rect(find.text(matLogin), pad: 5)),
    (3, cam.rect(_key('mat-account-reset:1'), pad: 3)),
    (4, cam.rect(_key('mat-account-remove:1'), pad: 3)),
  ], badgeAt: const {1: AxisDirection.right, 4: AxisDirection.right});
  await cam.closeDialogs();

  // ---- SET's draw sheets cut per mat: the PDF is read in a browser only, so made-up pages stand in
  final t1 = state.tournamentById('t1')!;
  final timeline = scheduleTimeline(t1, state.scheduleEntriesOf(t1), state.scheduleOf('t1')!, clashes: state.scheduleClashesOf(t1));
  final drawPages = [
    for (final c in [for (final mat in timeline) ...mat])
      DrawPageText(width: 1010, height: 710, items: [(text: c.category, x: 40, y: 670, size: 18)]),
    const DrawPageText(width: 1010, height: 710, items: [(text: 'Kumite ca nhan nam 99kg', x: 40, y: 670, size: 18)]),
  ];
  debugPickFile = () async => PickedFile(Uint8List.fromList(const [37, 80, 68, 70]), 'so-do-SET.pdf', 'application/pdf');
  // ignore: unawaited_futures
  showSetDrawsDialog(tester.element(find.byType(Scaffold).first), t1, timeline,
      readPages: (_) async => drawPages, pickPages: (_, _) async => Uint8List(0));
  await cam.settle();
  await cam.tap(_key('set-draws-pick'));
  Finder startsWith(String k) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(k));
  shots['set-draws'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('set-draws-pick'))),
    (2, cam.rect(_key('set-draws-summary'), pad: 4)),
    (3, cam.rect(startsWith('set-draws-assign:').first, pad: 4)),
    (4, cam.rect(_key('set-draws-mat:1'))),
    (5, cam.rect(_key('set-draws-zip'))),
  ], badgeAt: const {1: AxisDirection.left, 2: AxisDirection.left, 3: AxisDirection.left});
  debugPickFile = null;
  await cam.closeDialogs();
  await _captureBrackets(tester, cam, shots, repo);

  // ---- "Giải đấu": a unit that sent its list straight to the organisers
  state.go(AppPage.tournaments);
  await cam.resize(const Size(1200, 1000));
  await cam.tap(find.descendant(of: find.byType(TournamentCard), matching: _btn('Đăng ký')).first);
  final bar = find.byType(ClubBar);
  await cam.reveal(bar, alignment: 0.05);
  Rect below(Finder top, Finder bottom) {
    final t = cam.rect(top, pad: 14);
    return Rect.fromLTRB(t.left, t.top, t.right, cam.rect(bottom, pad: 14).bottom);
  }
  final barPick = find.descendant(of: bar, matching: find.byType(AppDropdown<String?>));
  shots['bar'] = await cam.shot(crop: below(bar, find.byWidgetPredicate((w) => w is SegmentedButton)), marks: [
    (1, cam.rect(barPick)),
    (2, cam.rect(_key('tournament-unit-add'))),
    (3, cam.rect(find.byWidgetPredicate((w) => w is SegmentedButton))),
  ]);
  await cam.tap(_key('tournament-unit-add'));
  await cam.type(_key('tournament-unit-name'), 'Karate Mẫu');
  shots['unit-match'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('tournament-unit-name'))),
    (2, cam.rect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('tournament-unit-match:')))),
    (3, cam.rect(_key('tournament-unit-save'))),
  ]);
  await cam.type(_key('tournament-unit-name'), _guestUnit);
  await cam.tap(_key('tournament-unit-save'));
  await cam.settle();
  await cam.reveal(bar, alignment: 0.05);
  shots['unit-form'] = await cam.shot(crop: below(bar, _field('Giới tính *')), marks: [
    (1, cam.rect(barPick)),
    (2, cam.rect(_btn('Đổi tên đơn vị'))),
    (3, cam.rect(_field('Đơn vị (câu lạc bộ) *'))),
    (4, cam.union([_field('Chọn hồ sơ có sẵn (không bắt buộc)'), _field('Giới tính *')])),
  ], badgeAt: const {2: AxisDirection.right});

  // ---- results and certificates
  state.go(AppPage.admin);
  await cam.resize(const Size(1200, 1060));
  await cam.tap(_key('admin-tab:$_kTabTournaments'));
  await cam.tap(_btnIn(_rowOf(_tournamentName, 'Chỉnh sửa'), 'Kết quả & trao huy chương'));
  final category = _field('Nội dung');
  final podium = _btn('Mở màn hình 2 (bục trao huy chương)');
  final cr = cam.rect(category, pad: 0);
  final pr = cam.rect(podium, pad: 0);
  shots['results'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(category)),
    (2, Rect.fromLTRB(cr.left - 6, cr.bottom + 8, cr.right + 6, pr.top - 10)),
    (3, cam.rect(_key('results-import-set'))),
    (4, cam.rect(podium)),
    (5, cam.rect(_key('results-publish'))),
    (6, cam.rect(_key('results-print-forms'))),
    (7, cam.rect(_key('results-export'))),
  ]);

  // ---- medals from SET
  // ignore: invalid_use_of_visible_for_testing_member
  SetResultsImportDialog.debugPick = () async => PickedFile(utf8.encode(_setCsv), 'ket-qua-SET.csv', 'text/csv');
  await cam.tap(_key('results-import-set'));
  await cam.tap(_key('set-results-pick'));
  shots['set'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('set-results-tool'))),
    (2, cam.rect(_key('set-results-pick'))),
    (3, cam.rect(_key('set-results-summary'), pad: 8)),
    (4, cam.rect(_key('set-results-save'))),
  ]);
  await cam.closeTop();

  // ---- printing on the forms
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
  await cam.resize(const Size(1200, 1100));
  await cam.tap(_key('certificate-layout'));
  Finder rowOf(String key) => find.ancestor(of: _key(key), matching: find.byType(Row)).first;
  shots['layout'] = await cam.shot(crop: cam.rect(_dialog(), pad: 16), marks: [
    (1, cam.rect(_key('certificate-canvas'), pad: 2)),
    (2, cam.rect(find.ancestor(of: _inDialog(find.text('Thành tích')), matching: find.byType(Wrap)).first)),
    (3, cam.union([rowOf('certificate-x-less'), _inDialog(find.byWidgetPredicate((w) => w is SegmentedButton))])),
    (4, cam.rect(_key('certificate-form-pick'))),
    (5, cam.rect(_key('certificate-layout-save'))),
  ], badgeAt: const {2: AxisDirection.left, 3: AxisDirection.left, 4: AxisDirection.left});
  await cam.closeDialogs();

  // ---- medal standings on "Giải đấu"
  state.go(AppPage.tournaments);
  await cam.resize(const Size(1200, 900));
  final tally = _key('medal-tally');
  await cam.reveal(tally, alignment: 0);
  final tr = cam.rect(tally, pad: 0);
  shots['tally'] = await cam.shot(crop: Rect.fromLTRB(tr.left - 14, tr.top - 14, tr.right + 14, tr.bottom - 12), marks: [
    (1, cam.rect(find.byType(MedalTallyTable), pad: 4)),
    (2, cam.rect(find.descendant(of: tally, matching: find.byType(ExportButtons)))),
    (3, cam.rect(_key('medal-tally-project'))),
    (4, cam.rect(_key('medal-tally-toggle'))),
  ]);
  return shots;
}

const _kTabTournaments = 'Giải đấu';

/// SET's results file as its tool writes it: two new medals and one the site already has.
final _setCsv = [
  '"event";"category";"team";"place";"place_real";"person";"birth";"club";"team_name"',
  for (final r in const [
    [_tournamentName, _kumite45, '', '1', '1', 'Hoàng_Văn Bảy', '2012-01-01', 'CLB Karate Mẫu Hai(CLB Karate Mẫu Hai)', ''],
    [_tournamentName, _kumite45, '', '2', '2', 'Phạm_Văn Bốn', '2012-01-01', 'CLB Karate Mẫu Một(CLB Karate Mẫu Một)', ''],
    [_tournamentName, _kataBoys, '', '1', '1', 'Lý_Văn_Mười Hai', '2012-01-01', 'CLB Karate Mẫu Ba(CLB Karate Mẫu Ba)', ''],
  ])
    r.map((f) => '"$f"').join(';'),
].join('\r\n');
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


const _start = 'Bắt đầu';
const _partA = 'Phần A · Chuẩn bị giải';
const _partB = 'Phần B · Trong thời gian đăng ký';
const _partC = 'Phần C · Trước ngày thi';
const _partD = 'Phần D · Ngày thi và sau giải';

List<_Spec> _pages(Map<String, _Shot> s) => [
      const _Spec(
        file: 'bia',
        kicker: 'Liên đoàn Karate tỉnh Lâm Đồng · karatelamdong.com',
        title: _title,
        icon: Icons.menu_book_rounded,
        body: _Contents(),
      ),
      _Spec(
        file: 'dang-nhap',
        kicker: _start,
        title: 'Đăng nhập tài khoản thư ký giải',
        icon: Icons.login_rounded,
        shot: s['login'],
        steps: const [
          'Mở **karatelamdong.com/quan-tri** (hoặc bấm **"Đăng nhập · Đăng ký"** ở cuối thanh bên trái). Nhập **tên tài khoản** admin Liên đoàn cấp cho bạn.',
          'Nhập **mật khẩu**.',
          'Bấm **"Đăng nhập"**.',
        ],
        note: 'Quên mật khẩu: **admin Liên đoàn đặt lại** cho bạn (liên đoàn không lưu mật khẩu). Để yên **30 phút**, trang tự đăng xuất; phút cuối có thanh đếm ngược, bấm "Tiếp tục làm việc" để ở lại.',
      ),
      _Spec(
        file: 'quan-tri-vien',
        kicker: _start,
        title: 'Trang Quản trị viên, tab "Giải đấu"',
        icon: Icons.dashboard_outlined,
        shot: s['admin'],
        steps: const [
          'Vào mục **"Quản trị viên"** ở thanh bên trái.',
          '**"Việc cần xử lý"** nhắc những việc đang chờ, ví dụ đơn vị chưa được xác nhận lệ phí. Bấm **"Mở"** để chuyển tới chỗ cần làm.',
          'Tab **"Giải đấu"** là nơi làm mọi việc của thư ký giải.',
          '**"Tạo giải đấu"** mở biểu mẫu tạo giải mới theo từng bước.',
          'Mỗi giải là một khung: ngày thi, số nội dung, số lượt VĐV, còn bao nhiêu ngày đăng ký, lệ phí đã xác nhận, số huy chương; bên dưới là các nút (trang sau).',
        ],
        note: 'Thư ký giải được gắn với **một giải** chỉ làm việc trên giải đó và không tạo hoặc xóa giải được: việc này do admin Liên đoàn làm.',
      ),
      const _Spec(
        file: 'quy-trinh-giai',
        kicker: _start,
        title: 'Các việc của thư ký giải, từ đầu đến cuối',
        icon: Icons.account_tree_outlined,
        body: _Flow(),
      ),
      _Spec(
        file: 'cac-nut-cua-giai',
        kicker: _partA,
        title: 'Các nút trên khung một giải',
        icon: Icons.touch_app_outlined,
        shot: s['row'],
        steps: const [
          '**"Lệ phí"**: xem lệ phí từng đơn vị và xác nhận đơn vị đã nộp.',
          '**"Quyền truy cập"**: cho tài khoản khác của liên đoàn xem hoặc sửa giải này.',
          '**"Xuất danh sách"**: tải danh sách VĐV, đơn vị, cán bộ, kết quả, lệ phí, file cho phần mềm SET.',
          '**"Xuất thẻ"**: tải thẻ A6 của VĐV và cán bộ đơn vị để in.',
          '**"Quyết định của giải"**: quyết định tổ chức giải và quyết định thành lập Ban tổ chức (trang sau).',
          '**"Trọng tài"**: chọn trọng tài của giải, chia đều các sàn, xuất danh sách.',
          '**"Báo cáo gửi Liên đoàn"**: báo cáo sau giải, trang điền sẵn số liệu.',
          '**"Bốc thăm"**: nhập sơ đồ từ SET hoặc bốc thăm trên web, chiếu màn hình 2, in và công bố sơ đồ (Phần C).',
          '**"Lịch thi đấu"**: xếp nội dung theo thảm và giờ dự kiến (Phần C).',
          '**"Kết quả & trao huy chương"**: nhập kết quả, chiếu bục trao huy chương, cập nhật hồ sơ, in giấy chứng nhận.',
          '**"Khóa ngay"**: đóng đăng ký ngay bây giờ (hạn đăng ký thành hôm nay). Khi đã khóa, nút thành **"Mở lại 7 ngày"**.',
          '**"Chỉnh sửa"**: mở lại biểu mẫu của giải (các trang sau).',
          '**"Xóa"**: xóa giải cùng mọi đăng ký. Không hoàn tác được.',
        ],
      ),
      _Spec(
        file: 'tao-giai-tu-dieu-le',
        kicker: _partA,
        title: 'Giải đã có điều lệ và quyết định: web tự điền',
        icon: Icons.document_scanner_outlined,
        shot: s['form-papers'],
        steps: const [
          'Bấm **"Tạo giải đấu"**. Ở đầu bước 1, khung **"Giải đã có điều lệ và quyết định?"**: bấm **"Tải điều lệ"**, chọn file điều lệ (PDF xuất từ Word, hoặc file Word). File này cũng được lưu làm **điều lệ của giải** để CLB tải về.',
          'Bấm **"Tải quyết định / công văn"** của Liên đoàn: web lấy **số văn bản** và **tên giải** theo dòng "V/v tổ chức giải …".',
          'Khung xanh ghi **web đã điền những gì** và **còn thiếu ô nào**: tên giải, ngày thi đấu, số ngày, địa điểm, hạn đăng ký, lệ phí và **toàn bộ nội dung thi đấu**.',
          'Kiểm tra lại từng ô, điền nốt ô còn thiếu, rồi đi tiếp các bước như trang sau.',
        ],
        note: 'File **scan hoặc ảnh chụp** không có chữ để đọc: nhập tay các ô đó. Quy định số VĐV tối thiểu mỗi nội dung đặt sau khi lưu, ở **"Gộp / hủy nội dung thiếu VĐV"**.',
      ),
      _Spec(
        file: 'tao-giai-1-thong-tin',
        kicker: _partA,
        title: 'Tạo giải, bước 1: Thông tin giải',
        icon: Icons.edit_note_rounded,
        shot: s['form-info'],
        steps: const [
          'Biểu mẫu có **5 bước**; bấm vào tên bước để chuyển. Bước đã đủ có dấu tích xanh.',
          '**Tên giải** (bắt buộc) và **số quyết định** tổ chức.',
          '**Ngày bắt đầu thi đấu** và **số ngày thi đấu** (bắt buộc).',
          '**Bắt đầu đăng ký** (từ đầu ngày) và **hạn đăng ký** (hết ngày): CLB chỉ đăng ký được trong khoảng này.',
          '**Địa điểm** và **ghi chú cho câu lạc bộ** (hiện trên trang Giải đấu).',
          'Tải **file điều lệ** (PDF hoặc Word) để CLB tải về.',
          '**"Tiếp tục"** sang bước sau. Khi sửa một giải có sẵn, **"Lưu thay đổi"** lưu ngay ở bước nào cũng được.',
        ],
        note: 'Sau hạn đăng ký chỉ quản trị viên nhập được: đăng ký thư ký giải thêm tính là **đăng ký muộn**, cộng lệ phí muộn; đăng ký **admin Liên đoàn** thêm thì không.',
      ),
      _Spec(
        file: 'tao-giai-2-noi-dung',
        kicker: _partA,
        title: 'Bước 2: Nội dung thi đấu',
        icon: Icons.format_list_bulleted_rounded,
        shot: s['form-categories'],
        steps: const [
          'Đang ở bước **"Nội dung thi đấu"**.',
          'Thêm một nội dung: gõ **tên** (VD: Kata cá nhân nam), chọn **cá nhân / đồng đội**, **giới tính**, **lứa tuổi**, rồi bấm **"Thêm"**.',
          'Danh sách **tự sắp xếp**: Kata trước Kumite, lứa tuổi nhỏ trước, nam trước nữ, hạng cân nhẹ trước. Bấm vào một nội dung để sửa, dấu X để xóa.',
          'Bật **"Cho phép đăng ký vượt lên 1 nhóm tuổi"** nếu điều lệ cho phép. **"Bốc thăm bằng SET (có bản quyền)"**: bật (mặc định) khi giải bốc thăm bằng SET, tắt khi bốc thăm trên web.',
          '**"Tạo nhanh nội dung"**: tạo cả loạt nội dung theo lứa tuổi và hạng cân (trang sau).',
          '**"Lấy nội dung từ điều lệ"**: đọc file Word, PDF có chữ hoặc đoạn dán vào. Bản scan không đọc được.',
        ],
        note: 'Trang web dùng giới tính và lứa tuổi của nội dung để **chỉ cho CLB chọn nội dung hợp** với từng VĐV.',
      ),
      _Spec(
        file: 'tao-nhanh-noi-dung',
        kicker: _partA,
        title: 'Tạo nhanh nội dung thi đấu',
        icon: Icons.bolt_rounded,
        shot: s['quick'],
        steps: const [
          'Mỗi khung là một **lứa tuổi**: gõ "đến 10", "11-15" hoặc "trên 15".',
          'Chọn **Nam / Nữ** cho Kata và Kumite, cá nhân và đồng đội.',
          'Gõ các **hạng cân** Kumite, cách nhau bằng dấu phẩy. Trang tự thêm hạng "trên" ở cuối.',
          '**"Thêm lứa tuổi"** cho nhóm tiếp theo.',
          'Xem danh sách sẽ tạo; bỏ chọn nội dung không tổ chức. Nội dung giải đã có thì không tạo lại.',
          'Bấm **"Thêm n nội dung"**, rồi lưu giải.',
        ],
        note: 'Tên nội dung được đặt **thống nhất**, nên danh sách và file cho SET sắp xếp đúng.',
      ),
      _Spec(
        file: 'tao-giai-3-le-phi',
        kicker: _partA,
        title: 'Bước 3: Lệ phí và giấy chứng nhận',
        icon: Icons.payments_outlined,
        shot: s['form-fees'],
        steps: const [
          'Đang ở bước **"Lệ phí & chứng nhận"**.',
          '**Lệ phí** (đồng, chỉ gõ chữ số): cá nhân nội dung thứ 1, từ nội dung thứ 2, đội tối đa 4 người, đội tối đa 7 người. Để trống nếu không thu.',
          '**Lệ phí đăng ký muộn**: mỗi VĐV thêm sau hạn, kể cả do thư ký giải nhập. VĐV do admin Liên đoàn thêm thì không tính.',
          '**Người ký** (họ tên, chức vụ) và **cơ quan cấp** giấy chứng nhận của giải: hiện ở trang xác nhận khi quét mã QR.',
        ],
        note: 'Trang web tự tính lệ phí của từng đơn vị theo các mức này (trang **"Lệ phí"**).',
      ),
      _Spec(
        file: 'tao-giai-4-anh-phoi',
        kicker: _partA,
        title: 'Bước 4: Ảnh, logo và phôi thẻ',
        icon: Icons.image_outlined,
        shot: s['form-media'],
        steps: const [
          'Đang ở bước **"Ảnh & phôi thẻ"**.',
          '**Ảnh nền** khung giải (ảnh ngang) và **logo giải** (in trên thẻ và màn hình trao huy chương). Chưa có ảnh nền: chọn một ảnh có sẵn.',
          '**Phôi thẻ** VĐV và phôi thẻ cán bộ đơn vị, khổ A6 dọc. Không tải phôi: chọn một nền có sẵn.',
          '**"Chỉnh vùng thông tin trên thẻ"**: kéo vùng in ảnh, họ tên, đơn vị, nội dung cho khớp phôi.',
          'Góc trái trên thẻ in **logo giải** hoặc **logo liên đoàn**.',
        ],
        note: 'Phôi thẻ cán bộ phải để trống **2,5 cm phía dưới** để trang web in chức danh (Trưởng đoàn, Huấn luyện viên, Săn sóc viên).',
      ),
      _Spec(
        file: 'tao-giai-5-xem-lai',
        kicker: _partA,
        title: 'Bước 5: Xem lại và lưu',
        icon: Icons.fact_check_outlined,
        shot: s['form-review'],
        steps: const [
          'Đang ở bước **"Xem lại & lưu"**.',
          'Danh sách kiểm tra: mục nào còn thiếu hiện đỏ, có nút **"Sửa"** để quay về đúng chỗ.',
          'Tóm tắt từng bước; **"Sửa"** ở cuối dòng để chỉnh.',
          'Bấm **"Tạo giải đấu"** (giải mới) hoặc **"Lưu thay đổi"**. Giải mới hiện ngay cho CLB trên trang Giải đấu.',
        ],
        note: 'Đóng biểu mẫu khi còn thay đổi chưa lưu, trang hỏi **"Bỏ các thay đổi?"** trước khi đóng.',
      ),
      _Spec(
        file: 'quyen-truy-cap',
        kicker: _partA,
        title: 'Cấp quyền giải cho tài khoản khác',
        icon: Icons.admin_panel_settings_outlined,
        shot: s['access'],
        steps: const [
          'Bấm **"Quyền truy cập"** trên khung giải. Mỗi dòng là một tài khoản của liên đoàn (Văn phòng Liên đoàn, chủ tịch, BCH…).',
          'Chọn **"Chỉ xem"** (xem danh sách, thẻ, kết quả, tải về) hoặc **"Xem và sửa"** (thêm sửa thông tin giải, đăng ký, kết quả). **"Không có quyền"** để thu lại.',
        ],
        note: '**Văn phòng Liên đoàn** luôn xem và xác nhận được lệ phí, không cần cấp quyền. Đặt mức lệ phí, cấp quyền, tạo và xóa giải: chỉ admin Liên đoàn và thư ký giải.',
      ),
      _Spec(
        file: 'quyet-dinh-cua-giai',
        kicker: _partA,
        title: 'Quyết định tổ chức giải và Ban tổ chức',
        icon: Icons.gavel_rounded,
        shot: s['decisions'],
        steps: const [
          '**1. Quyết định tổ chức giải**: bấm **"Cấp số từ sổ"** để lấy số kế tiếp trong sổ chung của Liên đoàn (hoặc gõ số), chọn ngày ra quyết định.',
          '**"Xem quyết định"**: xem trước, in, tải Word, PDF.',
          '**2. Ban tổ chức**: mỗi dòng Ông/Bà, họ tên, chức vụ, vai trò (Trưởng ban, Phó Trưởng ban, Ủy viên, Thư ký).',
          '**"Chọn từ BCH"** điền nhanh người trong Ban chấp hành; **"Thêm thành viên"** khi cần.',
          'Cấp số cho quyết định Ban tổ chức rồi bấm **"Xem quyết định"** của phần 2.',
          'Bấm **"Lưu"**. Quyết định đã có số thì cấp lại vẫn giữ số cũ.',
        ],
        note: 'Trang web **không in con dấu và chữ ký**: in ra, ký và đóng dấu bản chính thức.',
      ),
      _Spec(
        file: 'giai-tu-to-trinh',
        kicker: _partA,
        title: 'Giải do CLB xin tổ chức: tạo từ quyết định',
        icon: Icons.assignment_turned_in_outlined,
        shot: s['request-create'],
        steps: const [
          'CLB gửi **tờ trình xin tổ chức giải**; Văn phòng Liên đoàn duyệt và cấp số quyết định cho phép.',
          'Tờ trình đã duyệt hiện ở khung **"Tờ trình xin tổ chức giải"** đầu tab "Giải đấu". **"Quyết định"** để xem quyết định cho phép.',
          'Bấm **"Tạo giải từ quyết định"**: biểu mẫu tạo giải điền sẵn tên, ngày, địa điểm và số quyết định; bổ sung nội dung, lệ phí rồi lưu.',
        ],
        note: 'Lệ phí của giải do CLB tổ chức do **thư ký giải và CLB** thu và xác nhận; Văn phòng Liên đoàn không kiểm soát lệ phí giải này.',
      ),
      _Spec(
        file: 'tong-dang-ky',
        kicker: _partB,
        title: 'Danh sách tổng đăng ký',
        icon: Icons.groups_2_outlined,
        shot: s['overview'],
        steps: const [
          'Cuối tab "Giải đấu" là **"Danh sách tổng đăng ký"**.',
          'Chọn **giải** và **câu lạc bộ** (hoặc "Tất cả câu lạc bộ").',
          '**Tổng quan giải**: số đơn vị, VĐV (nam / nữ), tổng nội dung thi đấu và số đội, cán bộ đơn vị, đăng ký muộn, danh sách có chữ ký đã gửi, lệ phí đã xác nhận. Dòng đỏ: đơn vị chưa đăng ký cán bộ.',
        ],
        note: 'Kéo xuống dưới: **kiểm tra trước khi chốt**, cân ký, số lượt từng nội dung, xuất danh sách, tài khoản và đăng ký của các đơn vị.',
      ),
      _Spec(
        file: 'nhap-thay-don-vi',
        kicker: _partB,
        title: 'Nhập đăng ký thay một đơn vị',
        icon: Icons.how_to_reg_outlined,
        shot: s['bar'],
        steps: const [
          'Mở trang **"Giải đấu"**, chọn giải. Thanh trên cùng: chọn **đơn vị** cần nhập.',
          '**"Thêm đơn vị tham gia giải"**: tạo đơn vị gửi danh sách thẳng cho ban tổ chức, không qua trang web (trang sau).',
          'Chọn **"Vận động viên"** hoặc **"Cán bộ đơn vị"** rồi điền biểu mẫu như CLB vẫn làm.',
        ],
        note: 'Các tab bên dưới: **"Đăng ký"** để nhập, **"Đã đăng ký"** để xem, sửa, xóa. Nhập **sau hạn** được nhưng tính là đăng ký muộn.',
      ),
      _Spec(
        file: 'them-don-vi',
        kicker: _partB,
        title: 'Thêm đơn vị tham gia giải',
        icon: Icons.add_business_outlined,
        shot: s['unit-match'],
        steps: const [
          'Gõ **tên đơn vị**.',
          'Khi gõ, trang liệt kê **CLB của liên đoàn** và đơn vị đã có trong giải có tên giống. Nếu đúng là đơn vị đó, bấm **"Chọn"**, đừng tạo trùng.',
          'Tên mới hẳn: bấm **"Thêm đơn vị"**.',
        ],
        note: 'Đơn vị thêm ở đây **không có tài khoản** và không hiện ở trang Liên hệ; chỉ dùng cho giải này, ghi "(ngoài LĐ)" trong danh sách.',
      ),
      _Spec(
        file: 'nhap-vdv-don-vi-moi',
        kicker: _partB,
        title: 'Nhập VĐV cho đơn vị vừa thêm',
        icon: Icons.person_add_alt_outlined,
        shot: s['unit-form'],
        steps: const [
          'Đơn vị mới được **chọn sẵn** trên thanh trên cùng.',
          '**"Đổi tên đơn vị"**: tên in trên thẻ, kết quả và giấy chứng nhận của giải này.',
          'Ô **"Đơn vị"** đã điền sẵn.',
          'Nhập **họ tên, năm sinh, giới tính**, ảnh thẻ, rồi chọn nội dung ở cuối biểu mẫu và bấm đăng ký.',
        ],
        note: 'Nhập nhiều người một lần: **"Đăng ký theo bảng"** (mỗi dòng một hồ sơ, tick các nội dung hợp với người đó).',
      ),
      _Spec(
        file: 'tai-khoan-giai',
        kicker: _partB,
        title: 'Tài khoản đăng ký giải của các đơn vị',
        icon: Icons.manage_accounts_outlined,
        shot: s['accounts'],
        steps: const [
          'Mỗi dòng là tài khoản của một **đơn vị tự đăng ký dự giải**: người phụ trách, tên đăng nhập, đơn vị. Mỗi trang 7 dòng, có ô tìm kiếm.',
          '**"Đặt lại mật khẩu"** khi người dùng quên: gõ mật khẩu mới (ít nhất 8 ký tự), bấm "Đặt mật khẩu" rồi báo cho họ.',
          '**Khóa** tạm thời / **mở khóa** tài khoản.',
          '**"Gỡ"**: tài khoản không đăng ký được nữa; các đăng ký đã có vẫn giữ.',
        ],
        note: 'Các tài khoản này **tự xóa 7 ngày sau khi giải kết thúc**.',
      ),
      _Spec(
        file: 'le-phi',
        kicker: _partB,
        title: 'Xác nhận lệ phí của từng đơn vị',
        icon: Icons.price_check_rounded,
        shot: s['fees'],
        steps: const [
          'Bấm **"Lệ phí"** trên khung giải. Mỗi dòng là một đơn vị: số VĐV, số nội dung, số đội, đăng ký muộn, **tổng lệ phí**. Đơn vị nộp đủ: bấm **"Xác nhận đã nộp đủ"**.',
          'Đã xác nhận: dòng ghi **"Đã nộp"**; bấm **"Hủy"** nếu xác nhận nhầm.',
          'Tải **danh sách VĐV kèm lệ phí** hoặc **bảng tổng hợp lệ phí** (Excel, Word, PDF).',
          '**Tài khoản nhận lệ phí** của giải: nhập một lần, các đơn vị thấy ngay mã QR để chuyển khoản.',
          '**"Mã QR"**: mã đúng số tiền của đơn vị, tải về gửi cho họ.',
        ],
        note: '**Văn phòng Liên đoàn cũng xác nhận được**: thống nhất một người đối chiếu sao kê. Mã QR trên thẻ của đơn vị chỉ hợp lệ khi lệ phí **đã được xác nhận**.',
        warning: true,
      ),
      _Spec(
        file: 'kiem-tra-truoc-khi-chot',
        kicker: _partC,
        title: 'Kiểm tra trước khi chốt danh sách',
        icon: Icons.rule_rounded,
        shot: s['checks'],
        steps: const [
          'Trong "Danh sách tổng đăng ký", mục **"Kiểm tra trước khi chốt"** liệt kê những chỗ cần sửa. Bấm vào một dòng để xem chi tiết.',
          'Các mục khác: đội thiếu người, đăng ký trùng, sai giới tính hoặc lứa tuổi, chưa có ảnh, đơn vị chưa gửi danh sách có chữ ký, chưa xác nhận lệ phí.',
          '**"Cân ký trên web"**: ghi kết quả cân ký (trang sau).',
          '**"Gộp / hủy nội dung thiếu VĐV"**: chỉ hiện khi có nội dung chưa đủ.',
        ],
        note: 'Sửa hết các dòng đỏ **trước khi** xuất danh sách cho phần mềm SET.',
        warning: true,
      ),
      _Spec(
        file: 'can-ky',
        kicker: _partC,
        title: 'Cân ký trên web',
        icon: Icons.monitor_weight_outlined,
        shot: s['weigh'],
        steps: const [
          'Chọn **dung sai** (thừa hoặc thiếu) theo điều lệ: dòng trên cho **nam**, dòng dưới cho **nữ** ("Như nam" khi điều lệ chỉ ghi một mức). Giải tạo từ điều lệ đã có sẵn hai mức này.',
          'Mỗi đơn vị một nhóm. Gõ **số ký thực tế** (ví dụ 41,2) rồi Enter.',
          'Web tự chọn **Đạt, Vượt cân** hoặc **Thiếu cân**; bấm nút khác để đổi tay.',
          'Sai cân: bấm **"Nâng sang…"** hoặc **"Hạ sang…"** để chuyển sang hạng đúng.',
          'Điều lệ không cho đổi hạng: bấm **"Hủy nội dung"**.',
          'Cân xong một đơn vị: bấm **"Đơn vị xác nhận"** (trang sau).',
        ],
        note: 'Cân trên giấy: in **"Danh sách cân ký – mỗi đơn vị 1 bản"** trong "Xuất danh sách", đơn vị ký tay rồi nhập lại vào đây.',
      ),
      _Spec(
        file: 'xac-nhan-can-ky',
        kicker: _partC,
        title: 'Đơn vị xác nhận kết quả cân',
        icon: Icons.draw_rounded,
        shot: s['weigh-confirm'],
        steps: const [
          '**Họ tên trưởng đoàn**: có sẵn nếu đơn vị đã đăng ký trưởng đoàn.',
          'Trưởng đoàn xem lại kết quả rồi **ký vào ô** bằng ngón tay, bút cảm ứng hoặc chuột.',
          'Trên điện thoại: bấm **"Ký toàn màn hình"** cho dễ ký.',
          'Bấm nút **xác nhận** để lưu. Chữ ký được in lên danh sách cân ký của đơn vị.',
        ],
        note: 'Xác nhận xong, kết quả của đơn vị bị khóa. Cần sửa: bấm **"Bỏ xác nhận để sửa"**, sửa xong thì trưởng đoàn ký lại.',
      ),
      _Spec(
        file: 'link-to-can',
        kicker: _partC,
        title: 'Link cho tổ cân: cân bằng máy tính bảng',
        icon: Icons.tablet_mac_rounded,
        shot: s['weigh-link'],
        steps: const [
          'Bấm **"Link cho tổ cân"** trên khung giải, cạnh "Cân ký trên web". Chọn link dùng **hết hôm nay, hết ngày mai** hoặc **3 ngày** rồi bấm **"Tạo link"**.',
          'Tổ cân **quét mã QR** bằng camera của máy tính bảng hoặc điện thoại là vào được, không cần tài khoản.',
          '**"Sao chép link"** để gửi cho tổ cân qua Zalo.',
          'Cân xong, bấm **"Đóng link"**. Link cũng tự hết hạn theo ngày đã chọn.',
        ],
        note: 'Ai có link đều nhập được số ký: **chỉ đưa cho tổ cân**. Lộ link thì bấm "Tạo link mới", link cũ ngừng ngay. Chuyển hạng cân, hủy nội dung, bỏ xác nhận vẫn làm ở "Cân ký trên web".',
        warning: true,
      ),
      _Spec(
        file: 'ban-can-danh-sach',
        kicker: _partC,
        title: 'Máy ở bàn cân: tìm VĐV, lấy chữ ký',
        icon: Icons.fact_check_outlined,
        shot: s['weigh-station'],
        steps: const [
          '**"Quét thẻ"**: đưa mã QR trên thẻ VĐV vào khung, web mở đúng em đó. Máy không quét được thì chụp ảnh mã QR.',
          'Không có thẻ: gõ **tên, đơn vị** hoặc mã thẻ. Lọc danh sách theo **"Chưa cân", "Sai cân", "Tất cả"**.',
          'Bấm vào VĐV để nhập số ký (trang sau).',
          'Cân xong một đơn vị: **"Ký xác nhận"**. Trưởng đoàn hoặc huấn luyện viên **quét thẻ của mình** rồi ký trên màn hình.',
        ],
        note: 'Nhiều máy cân cùng lúc được, số liệu tự cập nhật cho nhau và vào thẳng "Cân ký trên web". Mất mạng thì ghi tạm ra giấy, trang tự kết nối lại.',
      ),
      _Spec(
        file: 'ban-can-nhap-ky',
        kicker: _partC,
        title: 'Máy ở bàn cân: nhập số ký',
        icon: Icons.dialpad_rounded,
        shot: s['weigh-scale'],
        steps: const [
          'So ảnh và tên với VĐV đứng cân, rồi gõ **số ký** bằng bàn phím lớn.',
          'Web báo ngay **Đạt, Vượt cân** hoặc **Thiếu cân**, đã tính mức sai số của giải.',
          'Bấm **"Lưu & VĐV tiếp theo"**.',
        ],
        note: 'Sai cân **vẫn lưu số ký**: thư ký giải quyết định chuyển hạng hoặc hủy nội dung. Đơn vị đã ký thì số ký bị khóa, cần sửa phải báo thư ký giải.',
      ),
      _Spec(
        file: 'gop-huy-noi-dung',
        kicker: _partC,
        title: 'Gộp hoặc hủy nội dung thiếu VĐV',
        icon: Icons.merge_rounded,
        shot: s['thin'],
        steps: const [
          'Chọn quy định của ban tổ chức: mỗi nội dung cần ít nhất **bao nhiêu VĐV (đội)**, từ **bao nhiêu đơn vị**. Mặc định là 3 và 3.',
          'Nội dung cá nhân chưa đủ: chọn nội dung nhận VĐV rồi bấm nút **gộp**.',
          'Không gộp được: bấm nút **hủy** nội dung hoặc đội.',
        ],
        note: 'Báo cho các đơn vị trước khi gộp hoặc hủy: đăng ký bị hủy **không lấy lại được**, lệ phí của đơn vị cũng tính lại.',
        warning: true,
      ),
      _Spec(
        file: 'xuat-danh-sach',
        kicker: _partC,
        title: 'Xuất danh sách của giải',
        icon: Icons.download_rounded,
        shot: s['exports'],
        steps: const [
          '**Vận động viên**, theo đơn vị: Kata cá nhân, Kata đồng đội, Kumite cá nhân, Kumite đồng đội; mỗi đội in liền nhau.',
          '**Tên các đơn vị** tham gia.',
          '**Nội dung thi đấu, mỗi đơn vị 1 bản**: in ra cho từng đơn vị ký xác nhận.',
          '**Kết quả thi đấu**: Vàng, Bạc, Đồng, Đồng của từng nội dung, theo thứ tự đã nhập kết quả.',
          '**Cán bộ đơn vị**: trưởng đoàn, huấn luyện viên, săn sóc viên.',
          '**Danh sách cân ký**, mỗi đơn vị 1 bản: hạng cân, số ký, kết quả và chữ ký.',
          '**Lệ phí**: bảng tổng hợp của các đơn vị.',
          '**Báo cáo tổng kết giải**: đơn vị, VĐV, nội dung, lệ phí, huy chương; lập sau giải.',
          '**File CSV cho phần mềm SET**: nhập vào SET **một lần** sau khi đã chốt, trước khi bốc thăm, theo thứ tự: nội dung, VĐV, cán bộ. Lứa tuổi nhỏ đứng trước.',
        ],
        note: 'Bấm **"Xuất danh sách"** trên khung giải để mở cửa sổ này.',
      ),
      _Spec(
        file: 'thay-doi-set',
        kicker: _partC,
        title: 'Đăng ký thay đổi sau khi đã nhập vào SET',
        icon: Icons.compare_arrows_rounded,
        shot: s['set-changes'],
        steps: const [
          'Tải file **"Vận động viên"** cho cả giải (không lọc đơn vị) để nhập vào SET: web **ghi nhận lần xuất** đó. Sau đó, khi có VĐV rút tên, đổi hạng cân hay đăng ký muộn, bấm **"Thay đổi từ lần xuất trước"** ở dòng File CSV cho SET.',
          'Web liệt kê từng thay đổi theo đơn vị: **Thêm**, **Rút**, **Đổi nội dung** (từ nội dung trước sang nội dung mới).',
          'Xuất danh sách này (**Excel, Word, PDF**) để làm trong SET: xóa tay các dòng **Rút** và nội dung cũ của dòng **Đổi nội dung**.',
          '**"Tải CSV bổ sung"**: file chỉ gồm người mới và nội dung mới. Nhập vào SET bằng **"Import Athlete Entry"** như lần đầu.',
          'Làm xong trong SET, bấm **"Đã cập nhật xong vào SET"**: lần sau, danh sách chỉ tính từ lúc này.',
        ],
        note: 'SET **chỉ thêm** khi nhập file, không tự xóa hay sửa: vì vậy phải xóa tay các dòng Rút. Nên **sao lưu thư mục database của SET** trước mỗi lần nhập.',
        warning: true,
      ),
      _Spec(
        file: 'xuat-the',
        kicker: _partC,
        title: 'Xuất thẻ VĐV và cán bộ đơn vị',
        icon: Icons.badge_outlined,
        shot: s['cards'],
        steps: const [
          'Chọn **đơn vị** hoặc "Tất cả đơn vị".',
          'Chọn **tất cả**, chỉ **vận động viên** hoặc chỉ **cán bộ đơn vị**.',
          'Tải **ảnh (ZIP)** hoặc **PDF khổ A6** để in.',
        ],
        note: 'Mỗi thẻ có **mã QR**; quét mã sẽ thấy thẻ hợp lệ hay chưa (đã xác nhận lệ phí hay chưa).',
      ),
      _Spec(
        file: 'lich-thi-dau',
        kicker: _partC,
        title: 'Lịch thi đấu theo thảm',
        icon: Icons.view_timeline_outlined,
        shot: s['schedule'],
        steps: const [
          'Bấm **"Lịch thi đấu"** trên khung giải. Chọn **số thảm**, giờ bắt đầu, **nghỉ trưa**, giờ **kết thúc buổi chiều** và giờ **trao huy chương** giữa buổi, cuối ngày.',
          'Bấm **"Tự xếp lịch"**: các thảm cùng đấu hết **một lứa tuổi rồi mới sang lứa tuổi sau**, Kata trước, Kumite sau. Nội dung có **chung VĐV** (cá nhân và đồng đội, Kata và Kumite) không bao giờ đấu cùng giờ.',
          'Mỗi thảm một cột, có **giờ dự kiến**. Dùng nút lên, xuống hoặc **"Chuyển sang thảm"** để sửa tay.',
          'Các lần **trao huy chương** hiện riêng; nội dung kéo quá giờ kết thúc được báo đỏ.',
          'Bấm **"Lưu & công bố lịch"**: mọi người xem được lịch ở trang **Giải đấu**. Xuất Excel, Word, PDF mỗi thảm một trang để dán tại thảm.',
          '**"Sơ đồ SET theo thảm"** và **"Tài khoản thư ký sàn"**: xem hai trang sau.',
        ],
        note: 'Làm lịch **sau khi đã chốt danh sách** (gộp, hủy nội dung xong). Đăng ký thay đổi thì bấm "Tự xếp lịch" lại rồi công bố lại.',
      ),
      _Spec(
        file: 'tai-khoan-thu-ky-san',
        kicker: _partC,
        title: 'Tài khoản thư ký sàn, mỗi thảm một tài khoản',
        icon: Icons.badge_outlined,
        shot: s['mat-accounts'],
        steps: const [
          '**Lưu lịch** trước, rồi bấm **"Tài khoản thư ký sàn"** trong cửa sổ "Lịch thi đấu". Ở dòng của thảm, bấm **"Tạo tài khoản"**.',
          'Web hiện **tên đăng nhập và mật khẩu một lần**: bấm "Chép" hoặc chụp màn hình để đưa cho thư ký của thảm. Sau đó ở đây chỉ còn tên đăng nhập.',
          'Quên mật khẩu: **"Đặt lại mật khẩu"**.',
          'Không dùng nữa: **"Xóa"**. Kết quả đã ghi vẫn giữ nguyên.',
        ],
        note: 'Tài khoản thảm **chỉ thấy nội dung lịch xếp ở thảm đó**, không xem được hồ sơ, lệ phí, đăng ký. Chuyển nội dung sang thảm khác rồi lưu lịch thì quyền đi theo. Tài khoản dùng đến hết ngày sau ngày thi cuối.',
      ),
      _Spec(
        file: 'so-do-set',
        kicker: _partC,
        title: 'Sơ đồ SET theo thảm',
        icon: Icons.account_tree_outlined,
        shot: s['set-draws'],
        steps: const [
          'Trong SET, in sơ đồ bằng **"All draws as PDF"**, chọn **"Save as only one PDF file"**.',
          'Trên web, mở **"Lịch thi đấu"**, bấm **"Sơ đồ SET theo thảm"** rồi **"Chọn file sơ đồ SET (PDF)"**.',
          'Web đọc tên nội dung trên từng trang và xếp theo lịch. Trang nào **chưa khớp** nội dung nào thì chọn nội dung cho trang đó, hoặc bỏ qua.',
          'Bấm **"Tải PDF"** cho từng thảm, hoặc **"Tải tất cả các thảm (ZIP)"**. Mỗi trang có **số thảm** trong ô Tatami, cùng **thứ tự và giờ** dự kiến.',
        ],
        note: 'Nhập nội dung vào SET bằng **file CSV của web** thì tên trùng khớp, web xếp được hết. File chỉ đọc trên máy, **không tải lên** máy chủ; máy cần có mạng ở lần dùng đầu.',
      ),
      _Spec(
        file: 'nhap-so-do-set',
        kicker: _partC,
        title: 'Giải dùng SET: nhập sơ đồ từ SET',
        icon: Icons.upload_file_outlined,
        shot: s['set-import'],
        steps: const [
          'Trong SET bốc thăm **một lượt tất cả** nội dung (Generate draws). Trên web bấm **"Bốc thăm"** trên khung giải, rồi **"Nhập sơ đồ từ SET"**, **"Tải công cụ xuất sơ đồ (.bat)"** một lần, chép vào thư mục SET cạnh Start-SET.exe, bấm đúp: công cụ tạo **so-do-SET.csv**.',
          '**"Chọn file so-do-SET.csv"**.',
          'Xem lại: số sơ đồ khớp với danh sách đăng ký; nội dung nào **không nhập được** có ghi lý do (VĐV trong SET khác web).',
          'Bấm **"Nhập n sơ đồ"**. Vị trí từng VĐV giữ **đúng như SET** đã bốc.',
        ],
        note: 'Công cụ chỉ **đọc** dữ liệu SET. SET chạy một máy thì đóng SET trước khi bấm công cụ; dùng máy chủ MySQL thì không cần. Bốc lại trong SET thì xuất và nhập lại file mới.',
      ),
      _Spec(
        file: 'boc-tham-set',
        kicker: _partC,
        title: 'Bốc thăm & sơ đồ: chiếu, in, công bố',
        icon: Icons.account_tree_outlined,
        shot: s['brackets-set'],
        steps: const [
          '**"Nhập sơ đồ từ SET"** (giải dùng SET, trang trước). Giải không dùng SET có nút bốc thăm thay chỗ này (trang sau).',
          '**"Chiếu tất cả lên màn hình 2"** (sau khi đã mở màn hình 2): từng nội dung lần lượt hiện cảnh bốc thăm, rồi các sơ đồ chiếu xoay vòng.',
          '**"Mở màn hình 2 (hoạt ảnh bốc thăm)"**: kéo cửa sổ mới sang máy chiếu, bấm F11. Mở trước khi chiếu.',
          '**"In tất cả sơ đồ"**: một file PDF, trang đầu là **mã QR** xem toàn bộ sơ đồ trên web.',
          '**"In sơ đồ theo đơn vị"**: chọn đơn vị, file chỉ có các sơ đồ có VĐV của đơn vị đó, để phát cho từng đơn vị.',
          '**"Công bố sơ đồ cho đơn vị"**: các đơn vị đăng nhập tài khoản CLB xem toàn bộ sơ đồ ở trang Giải đấu. **"Ẩn sơ đồ với đơn vị"** để thu lại.',
          'Mỗi dòng là một nội dung: **"Xem / in"**, **"Chiếu lên màn hình 2"** riêng nội dung đó; **"Sơ đồ điều khiển"** và **"Nhập kết quả trận"** dùng trong ngày thi.',
        ],
        note: 'Giải dùng SET: sơ đồ **chính thức là sơ đồ của SET**. Khách chưa đăng nhập không thấy sơ đồ.',
      ),
      _Spec(
        file: 'man-hinh-2-boc-tham',
        kicker: _partC,
        title: 'Màn hình 2: chiếu cảnh bốc thăm',
        icon: Icons.slideshow_outlined,
        shot: s['draw-screen'],
        steps: const [
          'Tên VĐV của nội dung xáo trộn kèm tiếng xổ số, rồi **từng tên vào đúng ô** trên sơ đồ kiểu SET: ô đỏ AKA, ô xanh AO; VĐV được miễn đấu vào thẳng vòng 2.',
          'Đầu màn hình: tên giải, **nội dung**, **thảm**. Hết nội dung cuối, các sơ đồ **chiếu xoay vòng** kèm **mã QR** để đơn vị xem trên điện thoại.',
          'Mép phải: nút **loa** (tắt tiếng) và nút **sang nội dung sau**.',
        ],
        note: 'Hoạt ảnh **chỉ để mọi người xem**: vị trí VĐV luôn đúng như sơ đồ đã bốc (giải dùng SET là đúng như SET). Sơ đồ để thi đấu là **bản in**.',
      ),
      _Spec(
        file: 'boc-tham-web',
        kicker: _partC,
        title: 'Giải không dùng SET: bốc thăm trên web',
        icon: Icons.shuffle_outlined,
        shot: s['brackets-web'],
        steps: const [
          '**"Bốc thăm n nội dung chưa bốc"**: bốc tất cả một lần. Web đặt VĐV có seed vào ô cố định như SET, bốc ngẫu nhiên người còn lại và tách VĐV cùng đơn vị ra xa nhau.',
          '**"Bốc thăm"** riêng một nội dung. Đã bốc thì nút thành **"Bốc lại"** (khi đổi seed, đổi đăng ký); web hỏi lại trước khi bốc.',
          '**"Xem / in"** sơ đồ của nội dung.',
          '**"Nhập kết quả trận"**: ghi người thắng từng trận (phần D).',
        ],
        note: 'Giải là "không dùng SET" khi **tắt "Bốc thăm bằng SET"** ở bước 2 của biểu mẫu giải. Số seed do **admin Liên đoàn** gắn (nút "Gắn số seed" trong cửa sổ này); gắn xong thì bốc lại nội dung đó.',
      ),
      _Spec(
        file: 'trang-thu-ky-san',
        kicker: _partD,
        title: 'Trang của thư ký sàn',
        icon: Icons.desktop_windows_outlined,
        shot: s['mat-desk'],
        steps: const [
          'Mỗi thảm **một máy tính có mạng**: mở karatelamdong.com, đăng nhập bằng **tài khoản của thảm**. Trang chỉ có các nội dung của thảm đó, theo thứ tự trong lịch.',
          '**"Trận kế tiếp"**: mở bảng điểm của trận sắp đấu, đã có sẵn tên hai VĐV.',
          '**"Sơ đồ điều khiển"**: xem cả sơ đồ của nội dung, chọn trận bất kỳ (trang sau).',
          'Hết buổi: **"Đăng xuất"**.',
        ],
        note: 'Thư ký giải vừa đổi lịch hoặc sơ đồ thì bấm **"Làm mới"**. Sau khi đã "Cập nhật thành tích vào hồ sơ", tài khoản thảm không sửa kết quả được nữa.',
      ),
      _Spec(
        file: 'so-do-dieu-khien',
        kicker: _partD,
        title: 'Sơ đồ điều khiển: bấm vào trận để mở bảng điểm',
        icon: Icons.account_tree_outlined,
        shot: s['board'],
        steps: const [
          'Mở từ trang của thư ký sàn, hoặc từ dòng nội dung trong "Bốc thăm & sơ đồ". **Bấm vào một trận**: **"Mở bảng điểm"**, hoặc ghi ngay **"AKA thắng", "AO thắng"**. Ghi nhầm thì bấm lại trận đó, chọn **"Xóa kết quả"**.',
          '**"Trận kế tiếp"**: mở bảng điểm của trận sắp đấu (viền vàng trên sơ đồ).',
          'Người thắng tự vào vòng sau, kết quả ghi ở bảng điểm tự hiện trên sơ đồ. Chưa thấy thì bấm **"Làm mới"**.',
        ],
        note: 'Trận chung kết có người thắng thì web **tự điền Vàng, Bạc, 2 Đồng** vào "Kết quả & trao huy chương". Nội dung đã nhập tay khác với sơ đồ thì web **hỏi trước khi thay**.',
      ),
      _Spec(
        file: 'bang-diem',
        kicker: _partD,
        title: 'Bảng điểm trên web',
        icon: Icons.scoreboard_outlined,
        shot: s['scoreboard'],
        steps: const [
          '**"Mở màn hình lớn"**: kéo cửa sổ đó sang máy chiếu hoặc TV của thảm, bấm đúp để toàn màn hình.',
          '**"Mở màn hình 2"**: màn hình cho phía trọng tài, đổi AKA hoặc AO sang bên trái bằng nút bên cạnh.',
          '**Thời gian còn lại**: bấm vào số để sửa. Trắng là dừng, vàng là đang chạy, đỏ là 15 giây cuối.',
          '**Chạy, dừng (Yame)**: bấm nút này hoặc **phím cách**. Chọn thời gian trận ở hàng bên dưới.',
        ],
        note: 'Cuối bảng có phần **đếm ngược**: gọi VĐV Kata 35 giây, Kata đồng đội tranh huy chương 5 phút, **nghỉ giải lao** theo số phút tự nhập.',
      ),
      _Spec(
        file: 'bang-diem-cham',
        kicker: _partD,
        title: 'Bảng điểm: chấm điểm và ghi kết quả',
        icon: Icons.sports_score_rounded,
        shot: s['scoreboard-score'],
        steps: const [
          'Kumite theo luật WKF: **+1 Yuko, +2 Waza-ari, +3 Ippon**. Bên ghi điểm trước tự có **Senshu**; trọng tài rút lại thì bấm **"Rút Senshu"**.',
          '**Lỗi**: bấm C1, C2, C3, HC, H theo lệnh trọng tài.',
          'Bấm nhầm: **"Hoàn tác"** (Ctrl+Z).',
          'Hơn 8 điểm hoặc hết giờ, web báo người thắng theo luật WKF. Bấm **"Ghi kết quả, sang Trận…"**: vừa ghi vào sơ đồ vừa mở trận kế tiếp, không phải mở cửa sổ mới.',
        ],
        note: 'Kata chấm cờ: chọn **tên bài** của hai bên thì trận mới lên màn hình lớn, nhập số cờ rồi bấm **"Công bố kết quả"**.',
      ),
      _Spec(
        file: 'nhap-ket-qua-tran',
        kicker: _partD,
        title: 'Chỉ ghi người thắng, không cần bảng điểm',
        icon: Icons.sports_martial_arts_outlined,
        shot: s['bouts'],
        steps: const [
          'Bấm **"Nhập kết quả trận"** ở dòng nội dung trong "Bốc thăm & sơ đồ". Mỗi trận một dòng: bấm **AKA** hoặc **AO** để ghi người thắng; người thắng vào vòng sau.',
          '**"Mở bảng điểm"**: chấm trận đó trên bảng điểm của web (trang trước).',
        ],
        note: 'Giải dùng SET cũng ghi trận trên web được sau khi đã nhập sơ đồ từ SET. Ghi trận trong SET thì cuối giải **nhập kết quả từ SET**.',
      ),
      _Spec(
        file: 'ket-qua',
        kicker: _partD,
        title: 'Nhập kết quả và trao huy chương',
        icon: Icons.emoji_events_outlined,
        shot: s['results'],
        steps: const [
          'Bấm **"Kết quả & trao huy chương"** trên khung giải, chọn **nội dung**. Số trong ngoặc là số hạng đã có (3/4).',
          'Chọn người (hoặc đội) cho **Vàng, Bạc, Đồng, Đồng**: lưu ngay khi chọn.',
          '**"Nhập kết quả từ SET"**: lấy huy chương phần mềm SET đã ghi (trang sau).',
          '**"Mở màn hình 2"**: bục trao huy chương với ảnh, tên, đơn vị; kéo cửa sổ sang màn hình thứ hai, bấm F11.',
          'Xong giải: **"Cập nhật thành tích vào hồ sơ"**: huy chương vào hồ sơ thành viên, cấp giấy chứng nhận có mã QR.',
          '**"In lên phôi"**: in giấy chứng nhận lên phôi giấy.',
          '**"Xuất kết quả"**: bảng kết quả thi đấu (Excel, Word, PDF).',
        ],
        note: 'Cập nhật nhầm: nút **"Hủy cập nhật vào hồ sơ"** hiện sau khi cập nhật, gỡ huy chương khỏi hồ sơ và thu hồi giấy; sửa xong cập nhật lại, **mã QR đã in vẫn dùng được**. '
            '**7 ngày sau khi giải kết thúc**, kết quả chỉ còn admin Liên đoàn xem được (huy chương vẫn ở hồ sơ và trang tra cứu): cần kiểm tra lại thì liên hệ admin.',
      ),
      _Spec(
        file: 'nhap-tu-set',
        kicker: _partD,
        title: 'Nhập kết quả từ phần mềm SET',
        icon: Icons.upload_file_rounded,
        shot: s['set'],
        steps: const [
          '**"Tải công cụ xuất kết quả (.bat)"** một lần, chép vào thư mục SET (cạnh Start-SET.exe). SET chạy một máy: đóng SET trước. Bấm đúp công cụ: nó tạo file **ket-qua-SET.csv**.',
          '**"Chọn file"** ket-qua-SET.csv.',
          'Xem lại: **"Mới"** (chưa có trên web), **"Thay"** (khác kết quả đang có), **"Giống"**. Dòng đỏ là chỗ trang không khớp được: nhập tay.',
          'Bấm **"Nhập n kết quả"**.',
        ],
        note: 'Công cụ chỉ **đọc** dữ liệu SET, không sửa gì. Nhập lại file mới bao nhiêu lần cũng được.',
      ),
      _Spec(
        file: 'in-len-phoi',
        kicker: _partD,
        title: 'In giấy chứng nhận lên phôi',
        icon: Icons.print_outlined,
        shot: s['forms'],
        steps: const [
          'Chọn **nội dung** cần in (hoặc tất cả). Thứ tự giống bảng kết quả đã xuất.',
          'Giấy **đã in** ghi "Đã in" và giờ in, và **không được chọn sẵn**; muốn in lại thì tick vào.',
          '**"Chọn tất cả"** hoặc tick từng giấy.',
          '**"Căn chỉnh vị trí in"**: đặt các dòng cho khớp phôi (trang sau).',
          '**"In trang thử"** trên giấy trắng, đặt lên phôi soi đèn để so.',
          'Bấm **"In n giấy"**.',
        ],
        note: 'Giấy ghi **"chưa có mã QR"** khi kết quả chưa cập nhật vào hồ sơ: bấm **"Cập nhật thành tích vào hồ sơ"** trước khi in.',
        warning: true,
      ),
      _Spec(
        file: 'can-chinh',
        kicker: _partD,
        title: 'Căn chỉnh vị trí in trên phôi',
        icon: Icons.tune_rounded,
        shot: s['layout'],
        steps: const [
          'Trang A4 ngang: bấm vào một dòng rồi **kéo**, hoặc dùng phím mũi tên (0,5 mm; giữ Shift: 2 mm).',
          'Chọn dòng cần chỉnh: **họ tên, đơn vị, thành tích, nội dung, mã QR**.',
          'Chỉnh **cách mép, cỡ chữ, độ dài**, căn trái / giữa / phải.',
          '**"Tải ảnh phôi"**: ảnh chụp phôi trống làm nền để căn cho dễ (không bao giờ được in ra).',
          'Bấm **"Lưu cho giải này"**.',
        ],
        note: 'Khi in: khổ **A4 ngang**, tỷ lệ **100 %**, lề **"Không"**. Máy in lệch: chỉnh **độ lệch máy in** ngay trong cửa sổ này (lưu riêng cho từng máy).',
      ),
      _Spec(
        file: 'tong-sap',
        kicker: _partD,
        title: 'Tổng sắp huy chương',
        icon: Icons.leaderboard_outlined,
        shot: s['tally'],
        steps: const [
          'Trang **"Giải đấu"** có **bảng tổng sắp**: xếp theo số Vàng, rồi Bạc, rồi Đồng.',
          'Tải bảng tổng sắp ra **Excel, Word, PDF**.',
          '**"Chiếu lên màn hình 2"**: hiện bảng tổng sắp trên màn hình lớn ở bế mạc.',
          '**"Giữ kín kết quả với khách"**: giữ kín tới lúc trao giải; bấm **"Công bố kết quả"** để mọi người xem.',
        ],
        note: 'Giữ kín **trước** khi trao giải: khách và CLB không xem được cả tổng sắp lẫn huy chương từng nội dung. Trang ai đang mở sẵn chỉ đổi sau khi tải lại.',
      ),
      const _Spec(
        file: 'ghi-nho',
        kicker: 'Ghi nhớ',
        title: 'Những điều cần nhớ',
        icon: Icons.lightbulb_outline_rounded,
        body: _Reminders(),
      ),
    ];

/// The cover: what each part holds.
class _Contents extends StatelessWidget {
  const _Contents();

  static const _parts = [
    ('Phần A · Chuẩn bị giải', Icons.edit_calendar_outlined, [
      'Các nút trên khung một giải',
      'Tạo giải từ điều lệ và quyết định, hoặc theo 5 bước',
      'Cấp quyền xem / sửa cho tài khoản khác',
    ]),
    ('Phần B · Trong thời gian đăng ký', Icons.how_to_reg_outlined, [
      'Danh sách tổng đăng ký',
      'Nhập đăng ký thay đơn vị, thêm đơn vị ngoài',
      'Tài khoản đăng ký giải, xác nhận lệ phí',
    ]),
    ('Phần C · Trước ngày thi', Icons.download_rounded, [
      'Kiểm tra trước khi chốt, cân ký, link cho tổ cân',
      'Gộp nội dung, xuất danh sách, file cho SET, in thẻ',
      'Lịch thi đấu, tài khoản thư ký sàn, bốc thăm',
    ]),
    ('Phần D · Ngày thi và sau giải', Icons.emoji_events_outlined, [
      'Thư ký sàn, sơ đồ điều khiển, bảng điểm',
      'Kết quả, bục trao huy chương, nhập từ SET',
      'Cập nhật hồ sơ, in giấy chứng nhận, tổng sắp',
    ]),
  ];

  Widget _part(String title, IconData icon, List<String> items) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
          decoration: BoxDecoration(
            color: UIColor.white,
            border: Border.all(color: UIColor.line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: UIColor.red, size: 36),
            const SizedBox(height: 10),
            Text(title, style: _t(24, weight: FontWeight.w800, height: 1.25)),
            const SizedBox(height: 20),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 3, right: 10),
                    child: Icon(Icons.check_circle_rounded, color: UIColor.success, size: 24),
                  ),
                  Expanded(child: Text(item, style: _t(20, color: UIColor.textBody))),
                ]),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rich(
          'Bộ ảnh hướng dẫn từng bước những việc **thư ký giải** làm trên trang web, từ lúc tạo giải đến khi in giấy chứng nhận. '
          'Số đỏ trên ảnh ứng với số thứ tự của bước bên trái.',
          size: 20,
        ),
        const SizedBox(height: 20),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, (title, icon, items)) in _parts.indexed) ...[
              if (i > 0) const SizedBox(width: 20),
              _part(title, icon, items),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        const _Note('Thư ký giải có **toàn quyền phần giải đấu như admin Liên đoàn**: tạo, sửa giải, đăng ký, lệ phí, kết quả và cấp quyền cho tài khoản khác.'),
      ]);
}

/// The life of a tournament, who does each step.
class _Flow extends StatelessWidget {
  const _Flow();

  static const _steps = [
    ('Thư ký giải', 'Tạo giải: thông tin, nội dung, lệ phí, phôi thẻ', true),
    ('Thư ký giải', 'Cấp quyền xem / sửa cho tài khoản khác (nếu cần)', true),
    ('CLB', 'Đăng ký VĐV, cán bộ; gửi danh sách có chữ ký; nộp lệ phí', false),
    ('Thư ký giải', 'Theo dõi tổng đăng ký, nhập thay đơn vị; cùng Văn phòng xác nhận lệ phí', true),
    ('Thư ký giải', 'Khóa đăng ký, kiểm tra, cân ký, gộp nội dung; file SET, in thẻ', true),
    ('Thư ký giải', 'Lịch thi đấu, tài khoản thư ký sàn; bốc thăm, công bố sơ đồ', true),
    ('Thư ký giải', 'Ngày thi: bảng điểm từng thảm, kết quả, bục trao huy chương', true),
    ('Thư ký giải', 'Cập nhật thành tích vào hồ sơ (cấp giấy có mã QR)', true),
    ('Thư ký giải', 'In giấy chứng nhận lên phôi, tổng sắp huy chương', true),
  ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rich('Ô đỏ là việc của **thư ký giải**, ô xám là việc của **câu lạc bộ**. Các trang sau đi lần lượt từng bước.', size: 20),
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
        const _Note('Đơn vị **không đăng ký qua web** (gửi danh sách thẳng cho ban tổ chức): thư ký giải thêm đơn vị và nhập thay ở bước 4.'),
      ]);
}

class _Reminders extends StatelessWidget {
  const _Reminders();

  static const _items = [
    'Sau mỗi lần trang web được cập nhật, nếu thấy giao diện cũ: bấm **Ctrl + Shift + R** để tải lại.',
    'Để yên **30 phút** trang tự đăng xuất; việc đang nhập dở chưa lưu sẽ mất.',
    '**Mã QR** trên thẻ chỉ hợp lệ sau khi **xác nhận lệ phí** của đơn vị; giấy chứng nhận chỉ có mã QR sau khi **cập nhật thành tích vào hồ sơ**.',
    'File SET: nhập vào SET **một lần**, sau khi chốt nội dung và trước khi bốc thăm. Thay đổi sau đó sửa tay trong SET.',
    'In lên phôi: khổ **A4 ngang**, tỷ lệ **100 %**, lề **"Không"**; in trang thử trước khi in hàng loạt.',
    '**"Hủy cập nhật vào hồ sơ"** chỉ dùng khi cập nhật nhầm: huy chương được gỡ, giấy bị thu hồi cho tới khi cập nhật lại.',
    'Tài khoản giải của các đơn vị và đăng ký chưa xác nhận lệ phí của đơn vị ngoài **tự xóa 7 ngày sau khi giải kết thúc**.',
    'Cần đặt lại mật khẩu hoặc gặp lỗi: liên hệ **admin Liên đoàn**.',
  ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final item in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.only(right: 16, top: 3),
                child: Icon(Icons.check_circle_rounded, color: UIColor.success, size: 32),
              ),
              Expanded(child: _rich(item, size: 23)),
            ]),
          ),
      ]);
}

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
  final doc = pw.Document(title: _title);
  for (final png in pngs) {
    doc.addPage(pw.Page(
      pageFormat: pdf.PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(18),
      build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
    ));
  }
  final bytes = (await tester.runAsync(doc.save))!;
  File('${dir.path}/Hướng dẫn công việc Thư ký giải.pdf').writeAsBytesSync(bytes);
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
                  child: Text('$_title · karatelamdong.com · ảnh chụp trên dữ liệu mẫu',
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

