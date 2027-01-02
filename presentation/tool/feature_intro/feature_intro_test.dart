// Renders "Giới thiệu tính năng mới của website": an A4 PDF for the clubs, the tournament organisers
// and the executive board, one page per new feature with real screens on made-up data.
//
// Every page says "ĐANG THỬ NGHIỆM" (the user, 2027-01-02: "pdf giới thiệu tính năng mới luôn có ghi
// chú đang thử nghiệm"): keep that in every introduction of new features.
//
//   cd presentation
//   flutter test tool/feature_intro/feature_intro_test.dart --dart-define=FEATURE_INTRO_OUT=<absolute folder>
//
// Without FEATURE_INTRO_OUT the tests are skipped. With --dart-define=FEATURE_INTRO_RAW=true every
// screen is also saved in <out>/raw.

import 'dart:io';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:pdf/pdf.dart' as pdf;
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:presentation/screen/admin/bracket_board.dart';
import 'package:presentation/screen/exams/exam_result_screen.dart';
import 'package:presentation/screen/scoreboard/scoreboard_display.dart';
import 'package:presentation/screen/tournaments/draw_screen.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/phone_download.dart';
import 'package:presentation/widgets/qr_scan_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';
import '../../test/preview_results_export.dart' show seedResultsExportDemo;
import '../../test/preview_schedule.dart' show seedScheduleDemo;
import '../../test/weigh_station_demo.dart' show seedWeighStationDemo, weighDemoToken;
import '../club_vip_guide/club_vip_guide_test.dart' show vipGuideDemo, vipGuideLogin;
import '../exam_judge_guide/exam_judge_guide_test.dart' show judgeGuideDemo;
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('FEATURE_INTRO_OUT');
const _raw = bool.fromEnvironment('FEATURE_INTRO_RAW');

const _title = 'Giới thiệu tính năng mới của website';
const _trial = 'ĐANG THỬ NGHIỆM';
const _club = 'CLB Karate Mẫu';
const _event = 'Giải Karate mẫu';

/// The screens, by name, as the scenes take them.
final _shots = <String, Uint8List>{};

/// The kit drives the site here; its guide pages are not used.
const _book = GuideBook(heading: '', coverTitle: '', coverAudience: '', parts: [], fileName: '', pdfTitle: '', coverNote: '');

enum _Device { phone, tablet, desktop }

Guide<FakeRepository> _site(WidgetTester tester, FakeRepository repo, Map<String, Uint8List> files, _Device on, {String login = FakeRepository.coachEmail}) =>
    Guide(tester, repo, _book, files: files, login: login, tablet: on == _Device.tablet, layout: on == _Device.desktop ? GuideLayout.desktop : null);

Finder _k(String key) => find.byKey(ValueKey(key));

Finder _starts(String key) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(key));

void _keep(String name, Uint8List png) {
  _shots[name] = png;
  if (!_raw) return;
  final dir = Directory('$_out/raw')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(png);
}

void _scene(String name, Future<void> Function(WidgetTester tester, Map<String, Uint8List> files) work) => testWidgets(name, (tester) async {
      final scan = QrScanDialog.scan;
      debugDisableShadows = false;
      try {
        await work(tester, <String, Uint8List>{});
      } finally {
        QrScanDialog.scan = scan;
        debugNetworkImageHttpClientProvider = null;
        debugDisableShadows = true;
      }
    }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 5)));

// ------------------------------------------------------------------ made-up people

const _people = [
  ('Nguyễn Thị Mẫu An', 2015, 'Nữ', 'Đai trắng'), ('Trần Văn Mẫu Bình', 2014, 'Nam', 'Đai trắng'), ('Lê Thị Mẫu Chi', 2015, 'Nữ', 'Đai vàng'), //
  ('Phạm Văn Mẫu Dũng', 2013, 'Nam', 'Đai vàng'), ('Hoàng Thị Mẫu Giang', 2014, 'Nữ', 'Đai cam'), ('Vũ Văn Mẫu Hải', 2012, 'Nam', 'Đai cam'),
  ('Đặng Thị Mẫu Khánh', 2013, 'Nữ', 'Đai xanh lá'), ('Bùi Văn Mẫu Long', 2012, 'Nam', 'Đai xanh lá'), ('Đỗ Thị Mẫu Minh', 2014, 'Nữ', 'Đai trắng'),
  ('Hồ Văn Mẫu Nam', 2015, 'Nam', 'Đai trắng'), ('Ngô Thị Mẫu Oanh', 2013, 'Nữ', 'Đai vàng'), ('Dương Văn Mẫu Phúc', 2012, 'Nam', 'Đai cam'),
  ('Lý Văn Mẫu Quân', 1998, 'Nam', 'Huyền đai Nhất đẳng'), //
];

const _looks = <GuideLook>[
  (skin: Color(0xFFF2CDB0), hair: Color(0xFF2B1F1B), style: 2, bg: Color(0xFFE4E0F0)),
  (skin: Color(0xFFE8BC97), hair: Color(0xFF2D2420), style: 0, bg: Color(0xFFDDE9DF)),
  (skin: Color(0xFFF1C9AA), hair: Color(0xFF34251F), style: 1, bg: Color(0xFFDCE8EE)),
  (skin: Color(0xFFDDAA83), hair: Color(0xFF231C19), style: 0, bg: Color(0xFFF0E3D4)),
  (skin: Color(0xFFEBC09C), hair: Color(0xFF2A201C), style: 2, bg: Color(0xFFE2E6EA)),
  (skin: Color(0xFFD9A47C), hair: Color(0xFF1E1A18), style: 0, bg: Color(0xFFE7E1D3)),
];

/// The category of the draw, the control bracket and the scoreboard, and its eight entrants.
const _kumite = 'Kumite cá nhân nam 14-17 tuổi 55kg';
const _kata = 'Kata cá nhân nữ 14-17 tuổi';
const _fighters = [
  ('Nguyễn Văn An', 'c1'), ('Trần Minh Bình', 'c2'), ('Lê Quốc Cường', 'c3'), ('Phạm Hữu Dũng', 'c4'), //
  ('Hoàng Gia Hải', 'c5'), ('Võ Thành Khoa', 'c1'), ('Đặng Đức Long', 'c2'), ('Bùi Tuấn Minh', 'c3'),
];

void _rename(FakeRepository repo, Map<String, String> names) {
  for (final (i, c) in repo.clubList.indexed.toList()) {
    if (names[c.id] case final name?) repo.clubList[i] = Club(id: c.id, name: name);
  }
  for (final (i, c) in repo.contactList.indexed.toList()) {
    if (names[c.id] case final name?) repo.contactList[i] = ClubContact(id: c.id, name: name);
  }
}

/// A tournament drawn on the site, entered by five clubs.
FakeRepository _tournament() {
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
  _rename(repo, const {
    'c1': '$_club Một', 'c2': '$_club Hai', 'c3': '$_club Ba', 'c4': '$_club Bốn', 'c5': '$_club Năm', //
  });
  repo.tournamentList.removeWhere((t) => t.id != 't9');
  repo.tournamentList[0] = Tournament.fromJson({...repo.tournamentList.single.toJson(), 'id': 't9', 'name': _event, 'draws_in_set': false});
  repo.registrationList.removeWhere((r) => r.category == _kumite);
  for (final (i, (name, club)) in _fighters.indexed) {
    repo.registrationList.add(Registration(id: 'f$i', tournamentId: 't9', clubId: club, fullName: name, birthYear: 2012, gender: 'Nam', category: _kumite));
  }
  return repo;
}

// ------------------------------------------------------------------ scenes

Future<void> _examList(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = FakeRepository();
  _rename(repo, const {'c1': _club});
  repo.athleteList.removeWhere((a) => a.clubId == 'c1');
  for (final (i, (name, year, gender, belt)) in _people.indexed) {
    repo.athleteList.add(Athlete(id: 'p$i', clubId: 'c1', fullName: name, birthYear: year, gender: gender, beltRank: belt));
  }
  repo.examList
    ..clear()
    ..add(BeltExam(
      id: 'own',
      name: 'Kỳ thi thăng đai $_club',
      examDate: DateTime.now().add(const Duration(days: 12)),
      clubId: 'c1',
      status: ExamStatus.confirmed,
    ));
  repo.entryList.clear();
  final g = _site(tester, repo, files, _Device.phone);
  await useLiveLook(tester, repo, files);
  await g.open();
  await g.signInAs(FakeRepository.coachEmail);
  g.state.openExam('own');
  await g.settle();
  await g.tap(guideButton(find.text('Chọn nhanh từ hồ sơ')));
  await g.tap(_k('bulk-add-all'));
  _keep('exam-pick', await g.picture());
  await g.tap(guideButton(find.textContaining(RegExp(r'^Thêm \d+ thí sinh$'))));
  // the message at the bottom goes away before the picture
  await tester.pump(const Duration(seconds: 6));
  await g.reveal(find.text('Danh sách dự thi').last, alignment: 0.05);
  _keep('exam-list', await g.picture());
  await g.reveal(find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').startsWith('Tìm họ tên')), alignment: 0.06);
  _keep('exam-rows', await g.picture());
}

Future<void> _judges(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = judgeGuideDemo();
  final g = _site(tester, repo, files, _Device.phone);
  await useLiveLook(tester, repo, files);
  Future<void> sheet() async {
    g.state.openExam('e2');
    await g.settle();
    await g.tap(_k('exam-marks'));
  }

  await g.open();
  await g.signInAs(FakeRepository.coachEmail);
  await sheet();
  await g.tap(_k('mark-groups'));
  await g.tap(_k('exam-group-divide'));
  await g.tap(_k('exam-groups-save'));
  await g.closeDialogs();
  await sheet();
  await g.tap(_k('mark-judge-links'));
  await g.tap(_k('judge-count:3'));
  await g.tap(_k('judge-links-open'));
  await g.reveal(_k('judge-link:1'), alignment: 0.1);
  _keep('judge-qr', await g.picture());

  final link = Uri.parse('https://$guideSite/cham-thi/${repo.judgeLinkList.firstWhere((l) => l.judge == 1).token}');
  await g.open(location: link);
  final first = _starts('judge-mark:').first;
  await g.tap(first);
  _keep('judge-pick', await g.picture());
  await g.closeDialogs();

  final pad = _site(tester, repo, files, _Device.tablet);
  await pad.open(location: link);
  final ids = {
    for (final e in _starts('judge-mark:').evaluate()) (e.widget.key! as ValueKey<String>).value.substring('judge-mark:'.length).split('|').first,
  };
  for (final (i, id) in ids.take(3).indexed) {
    for (final (j, part) in ExamPart.values.indexed) {
      if (i == 2 && j > 1) break;
      await pad.tap(_k('judge-mark:$id|${part.name}'));
      await pad.tap(_k('judge-score:${ExamMark.scoreText(6.5 + (i + j) % 4 / 2)}'));
    }
  }
  await pad.reveal(_k('judge-entry:${ids.first}'), alignment: 0);
  _keep('judge-tablet', await pad.picture());
}

Future<void> _results(WidgetTester tester, Map<String, Uint8List> files) async {
  final faces = await tester.runAsync(() async => [for (final look in _looks) await drawPortrait(look)]);
  for (final (i, png) in faces!.indexed) {
    files['face$i.png'] = png;
  }
  final g = _site(tester, FakeRepository(), files, _Device.desktop);
  await g.open();
  ExamScreenPerson person(int i, ExamResult result, {String level = 'Đai vàng'}) => ExamScreenPerson(
        number: 101 + i,
        name: _people[i].$1,
        birthYear: _people[i].$2,
        club: i % 4 == 3 ? '$_club Hai' : _club,
        level: level,
        photo: 'https://demo.invalid/face${_people[i].$3 == 'Nữ' ? const [0, 2, 4][i % 3] : const [1, 3, 5][i % 3]}.png',
        result: result,
      );
  const exam = 'Kỳ thi thăng đai $_club';
  for (final (name, frame) in [
    (
      'result-group',
      ExamScreenFrame.ofGroup(
        exam: exam,
        host: _club,
        heading: 'Nhóm 1 · Đai vàng',
        next: 'Nhóm 2 · Đai cam',
        people: [for (var i = 0; i < 6; i++) person(i, ExamResult.passed)],
      )
    ),
    (
      'result-runner-up',
      ExamScreenFrame(kind: ExamScreenKind.runnerUp, exam: exam, host: _club, people: [for (final i in const [6, 7]) person(i, ExamResult.runnerUp, level: 'Đai cam')])
    ),
    ('result-top', ExamScreenFrame(kind: ExamScreenKind.top, exam: exam, host: _club, people: [person(4, ExamResult.top, level: 'Đai cam')])),
  ]) {
    _keep(name, await _screen(g, ExamResultScreen(key: UniqueKey(), initialFrame: frame)));
  }
}

/// A big screen, which opens in a window of its own, over the whole view.
Future<Uint8List> _screen(Guide<FakeRepository> g, Widget screen) async {
  final nav = g.tester.state<NavigatorState>(find.byType(Navigator).last);
  // ignore: unawaited_futures
  nav.push(MaterialPageRoute<void>(builder: (_) => screen));
  for (var i = 0; i < 3; i++) {
    await g.settle();
  }
  final png = await g.picture();
  nav.pop();
  await g.settle();
  return png;
}

Future<void> _vip(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = vipGuideDemo();
  final g = _site(tester, repo, files, _Device.phone, login: vipGuideLogin);
  await useLiveLook(tester, repo, files);
  await g.open();
  await g.signInAs(vipGuideLogin);
  g.state.go(AppPage.athletes);
  await g.settle();
  await g.tap(guideButton(find.text('Quản lý')));
  // early in a month or a year the tables are nearly empty: the time before is shown instead
  Future<void> before() async {
    final back = find.byTooltip('Trước').first;
    await g.reveal(back);
    await g.tap(back);
  }

  if (DateTime.now().day < 14) await before();
  await g.reveal(_k('attendance-name:s1'), alignment: 0.35);
  _keep('vip-attendance', await g.picture());
  await g.tap(find.text('Học phí').first);
  if (DateTime.now().month < 4) {
    await before();
    await g.reveal(find.text('T12'));
  }
  await g.reveal(_k('tuition-student:s3'), alignment: 0.5);
  _keep('vip-tuition', await g.picture());
  await g.reveal(find.text('Lệ phí thi đai').first, alignment: 0.2);
  await g.tap(find.text('Lệ phí thi đai').first);
  await g.reveal(_k('club-exam-fee:x-s2'));
  await g.tap(_k('club-exam-fee:x-s2'));
  await g.tap(_k('club-exam-with-tuition'));
  _keep('vip-fee', await g.picture());
}

Future<void> _weigh(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = _tournament();
  seedWeighStationDemo(repo);
  // the unit that signs is weighed in full
  for (final r in repo.registrationList.where((r) => r.tournamentId == 't9' && !r.isCoach && r.clubId == 'c1')) {
    final (limit, over) = categoryWeight(r.category);
    if (limit == null) continue;
    repo.weighInList.add(WeighIn(
        registrationId: r.id!, tournamentId: 't9', category: r.category, result: WeighResult.ok, weightKg: over ? limit + 2 : limit - 0.5));
  }
  QrScanDialog.scan = (_, _, _) async => 'HLV1002';
  final g = _site(tester, repo, files, _Device.tablet);
  await g.open(location: Uri.parse('https://$guideSite/can-ky/$weighDemoToken'));
  await g.tap(_starts('weigh-station-entry:'));
  for (final c in const ['2', '4', ',', '6']) {
    await g.tap(_k('weigh-key:$c'));
  }
  _keep('weigh-scale', await g.picture());
  final back = _k('weigh-station-back');
  if (back.evaluate().isNotEmpty) await g.tap(back);
  await g.typeKey('weigh-station-search', '$_club Một');
  await g.tap(_k('weigh-station-sign:c1'));
  await g.tap(_k('weigh-signer-scan'));
  final pad = _k('weigh-signature');
  await g.reveal(pad);
  final pen = await tester.startGesture(tester.getCenter(pad) - const Offset(110, -10));
  for (final d in const [Offset(18, -42), Offset(16, 46), Offset(22, -38), Offset(18, 34), Offset(26, -30), Offset(20, 22), Offset(34, -14), Offset(30, 12)]) {
    await pen.moveBy(d);
  }
  await pen.up();
  _keep('weigh-sign', await g.picture());
}

Future<void> _brackets(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = _tournament();
  final g = _site(tester, repo, files, _Device.desktop, login: FakeRepository.masterEmail);
  await useLiveLook(tester, repo, files);
  await g.open();
  await g.signInAs(FakeRepository.masterEmail);
  final state = g.state;
  final t = state.tournamentById('t9')!;
  for (final c in t.categories.where((c) => repo.registrationList.where((r) => r.tournamentId == 't9' && r.category == c).length > 1 && !t.isTeam(c))) {
    await state.drawBracket(t, c, BracketMode.bronzePair);
  }
  await state.setBracketsPublished('t9', true);
  final draw = state.bracketOf('t9', _kumite)!;
  _keep('draw-screen',
      await _screen(g, DrawScreen(stepMs: 20, holdSeconds: 600, initial: DrawShow.of(draw, event: _event, category: _kumite, mat: 2))));

  // the first bouts are decided, the next one is marked
  for (final score in const ['4 – 1', '2 – 0', '5 – 3']) {
    final b = state.bracketOf('t9', _kumite)!;
    final bout = b.play.readyBouts.first;
    await state.setBracketBout(b, bout.key, BoutResult(winner: bout.a, loser: bout.b, score: score));
  }
  // ignore: unawaited_futures
  showBracketBoard(tester.element(find.byType(Scaffold).first), t, _kumite);
  await g.settle();
  // the lower part of the window is empty
  _keep('board', await g.picture(const Rect.fromLTWH(0, 0, 1010, 500)));
  _keep('board-cover', await g.picture(const Rect.fromLTWH(0, 0, 857, 495)));
  await g.closeDialogs();

  _keep(
      'score-kumite',
      await _screen(
          g,
          ScoreboardDisplay(
              initialFrame: ScoreboardFrame(
            title: _event,
            category: _kumite,
            round: 'Bán kết',
            aka: const BoardCompetitor(name: 'Nguyễn Văn An', unit: '$_club Một'),
            ao: const BoardCompetitor(name: 'Trần Minh Bình', unit: '$_club Hai'),
            kumite: const KumiteBout().score(Side.aka, 2).score(Side.ao, 1).score(Side.aka, 3).penalize(Side.ao, 1),
            clock: const BoutClock(durationMs: 120000, remainingMs: 74320),
            mat: 2,
          ))));
  _keep(
      'score-kata',
      await _screen(
          g,
          ScoreboardDisplay(
              initialFrame: ScoreboardFrame(
            kata: true,
            title: _event,
            category: _kata,
            round: 'Chung kết',
            aka: const BoardCompetitor(name: 'Đỗ Thu Lan', unit: '$_club Ba', kata: 'Kanku Dai'),
            ao: const BoardCompetitor(name: 'Ngô Bảo Ngân', unit: '$_club Bốn', kata: 'Unsu'),
            kataBout: const KataBout().setFlags(4).announce(),
            mat: 1,
          ))));

  // what a unit sees once the brackets are published
  final phone = _site(tester, repo, files, _Device.phone);
  await phone.open();
  await phone.signInAs(FakeRepository.coachEmail);
  phone.state.go(AppPage.tournaments);
  await phone.settle();
  await phone.reveal(find.descendant(of: _k('brackets-section'), matching: find.text('Sơ đồ thi đấu')), alignment: 0.04);
  _keep('unit-brackets', await phone.picture());
}

Future<void> _downloads(WidgetTester tester, Map<String, Uint8List> files) async {
  final repo = _tournament();
  final g = _site(tester, repo, files, _Device.phone);
  await useLiveLook(tester, repo, files);
  await g.open();
  await g.signInAs(FakeRepository.coachEmail);
  g.state.go(AppPage.athletes);
  await g.settle();
  const file = 'Danh sach thanh vien.xlsx';
  // ignore: unawaited_futures
  showDialog<void>(
    context: tester.element(find.byType(Scaffold).first),
    builder: (_) => PhoneDownloadDialog(bytes: Uint8List(3), filename: file, mimeType: mimeOfFile(file), phone: PhoneBrowser.android, inApp: false),
  );
  await g.settle();
  _keep('download', await g.picture());
}

// ------------------------------------------------------------------ the PDF

/// A page: what it is called, in one sentence, its pictures, its points and who can use it.
class _Feature {
  const _Feature(this.title, this.lead, this.pictures, this.points, this.who);
  final String title, lead;

  /// Rows of pictures: (the screen, its width in points, its caption).
  final List<List<(String, double, String)>> pictures;
  final List<String> points;
  final String who;
}

const _features = [
  _Feature(
    'Lập danh sách thi thăng đai',
    'Đưa cả câu lạc bộ vào danh sách dự thi trong vài lần bấm.',
    [
      [('exam-pick', 158, 'Chọn cả câu lạc bộ một lần'), ('exam-list', 158, 'Bổ sung tới hết ngày thi'), ('exam-rows', 158, 'Danh sách có ô tìm')],
    ],
    [
      'Bấm **“Chọn nhanh từ hồ sơ”** rồi **“Chọn tất cả”**. Cấp đai dự thi điền sẵn, sửa được cho từng em. Hồ sơ từ **Nhất đẳng trở lên** không chọn sẵn.',
      'Danh sách dự thi mỗi trang **10 thí sinh**, tìm theo họ tên, năm sinh, câu lạc bộ hoặc cấp đai.',
      'Liên đoàn đã xác nhận kỳ thi mà còn thiếu em nào, câu lạc bộ **tự bổ sung tới hết ngày thi**. Văn phòng Liên đoàn nhận được thông báo.',
    ],
    'Trưởng CLB, HLV và trợ giảng của câu lạc bộ.',
  ),
  _Feature(
    'Giám khảo chấm trên điện thoại',
    'Quét một mã QR là chấm được, không cần tài khoản.',
    [
      [('judge-qr', 140, 'Mỗi giám khảo một mã QR'), ('judge-pick', 140, 'Chạm để chọn điểm'), ('judge-tablet', 200, 'Trang chấm trên máy tính bảng')],
    ],
    [
      'Câu lạc bộ chọn **1 đến 7 giám khảo**, phân công ai chấm phần nào: Kata, Waza, Kumite, Kihon, Thể lực.',
      'Giám khảo chạm vào ô để chọn điểm, hoặc chỉ ghi **Đạt / Không đạt**. Kết luận tự điền, vẫn đổi được. Điểm tự lưu.',
      'Câu lạc bộ bấm **“Lấy điểm giám khảo”**: web tính điểm trung bình, câu lạc bộ xem lại rồi gửi Liên đoàn.',
      'Bảng chấm trên web là **đề xuất**: Liên đoàn đối chiếu với bảng giấy có chữ ký giám khảo rồi mới công nhận kết quả.',
      'Không dùng link thì câu lạc bộ vẫn tự nhập điểm cuối cùng như trước.',
    ],
    'Câu lạc bộ mở kỳ thi. Liên đoàn cho phép từng kỳ thi.',
  ),
  _Feature(
    'Chiếu kết quả thi lên màn hình',
    'Nhóm nào chấm xong, kết quả tự lên TV hoặc máy chiếu.',
    [
      [('result-group', 440, 'Kết quả của một nhóm, có ảnh chân dung')],
      [('result-runner-up', 249, 'Công bố á khoa'), ('result-top', 249, 'Công bố thủ khoa')],
    ],
    [
      'Thí sinh được **chia nhóm** theo cấp đai và tuổi gần nhau, có số báo danh và sàn thi. In được danh sách gọi vào sàn.',
      'Bật **“Tự động chiếu”**: màn hình lần lượt đổi nhóm, nhóm vừa chấm xong tự vào, không phải bấm từng nhóm.',
      'Màn hình chỉ hiện các em **Đạt**, không hiện điểm. Ảnh chân dung chỉ hiện khi Liên đoàn cho phép.',
      'Cuối kỳ thi, bấm lần đầu hiện danh hiệu **thủ khoa, á khoa**, bấm lần nữa mới hiện tên.',
    ],
    'Câu lạc bộ mở kỳ thi.',
  ),
  _Feature(
    'Quản lý câu lạc bộ (VIP)',
    'Điểm danh, học phí, lệ phí thi đai và kho ảnh ở cùng một chỗ.',
    [
      [('vip-attendance', 158, 'Điểm danh từng buổi'), ('vip-tuition', 158, 'Học phí từng tháng'), ('vip-fee', 158, 'Một mã QR cho cả hai khoản')],
    ],
    [
      '**Điểm danh** theo lịch tập, một lần bấm cho cả lớp. Tải được ảnh bảng điểm danh của từng em để gửi phụ huynh.',
      '**Học phí** theo tháng hoặc theo buổi tập. Web cho biết em nào còn nợ và nợ những tháng nào.',
      '**Lệ phí thi đai** cộng được cả học phí còn nợ vào **một mã QR** để phụ huynh đóng cùng lúc. Tiền vào thẳng tài khoản của câu lạc bộ; nhận được tiền thì câu lạc bộ bấm ghi nhận.',
      '**Kho ảnh** 2 GB để lưu ảnh tập luyện và thi đấu (Gói 2).',
    ],
    'Câu lạc bộ có gói VIP. Trưởng CLB quản lý học phí và lệ phí; HLV, trợ giảng điểm danh.',
  ),
  _Feature(
    'Cân ký bằng máy tính bảng',
    'Tổ cân mở bằng link hoặc mã QR, không cần tài khoản.',
    [
      [('weigh-scale', 249, 'Nhập số ký, web báo đạt hay sai cân'), ('weigh-sign', 249, 'Huấn luyện viên ký xác nhận')],
    ],
    [
      'Quét **mã QR trên thẻ VĐV**, hoặc tìm theo tên và đơn vị. Camera không quét được thì chụp ảnh mã QR.',
      'Nhập số ký bằng bàn phím số lớn. Web báo ngay **đạt hay sai hạng cân**, theo mức sai số của giải.',
      'Cân xong một đơn vị, **trưởng đoàn hoặc HLV** quét thẻ rồi ký ngay trên màn hình.',
      'Nhiều máy cùng cân một lúc, số liệu tự cập nhật cho nhau.',
    ],
    'Tổ cân, sau khi ban tổ chức giải mở link. Link tự hết hạn.',
  ),
  _Feature(
    'Bốc thăm và sơ đồ thi đấu',
    'Khán giả xem cảnh bốc thăm trên màn hình, các đơn vị xem sơ đồ trên web.',
    [
      [('draw-screen', 362, 'Màn hình 2 chiếu bốc thăm'), ('unit-brackets', 137, 'Đơn vị xem sơ đồ')],
    ],
    [
      'Mỗi giải chọn một cách: bốc thăm bằng **phần mềm SET** rồi nhập sơ đồ lên web, hoặc **bốc thăm ngay trên web**.',
      '**Màn hình 2** chiếu cảnh bốc thăm lần lượt từng nội dung, xong thì chiếu các sơ đồ.',
      'Ban tổ chức **công bố** thì các đơn vị dự giải mới xem và in được sơ đồ. **Một mã QR** xem được toàn bộ sơ đồ.',
      'Thư ký giải in được sơ đồ riêng của từng đơn vị.',
    ],
    'Ban tổ chức giải. Các đơn vị xem sau khi công bố.',
  ),
  _Feature(
    'Sơ đồ điều khiển và bảng điểm',
    'Bấm vào một trận trên sơ đồ là mở bảng điểm của trận đó.',
    [
      [('board', 515, 'Sơ đồ điều khiển: người thắng tự vào vòng sau')],
      [('score-kumite', 250, 'Bảng điểm Kumite'), ('score-kata', 250, 'Bảng điểm Kata')],
    ],
    [
      'Bảng điểm chiếu lên màn hình lớn: điểm, lỗi phạt, Senshu, đồng hồ của **Kumite**; tên bài và số cờ của **Kata**; có đếm ngược gọi vào thi và giờ nghỉ giải lao.',
      'Xong một trận, một lần bấm vừa **ghi kết quả vào sơ đồ** vừa mở trận kế tiếp.',
      'Mỗi thảm có một tài khoản **thư ký sàn**, chỉ thấy các nội dung của thảm mình.',
      'Huy chương từ sơ đồ chuyển sang phần **kết quả** để công bố, trao giải và in giấy chứng nhận.',
    ],
    'Ban tổ chức giải và thư ký sàn.',
  ),
];

/// The step-by-step guides that go with these features.
const _guides = [
  'Hướng dẫn thi thăng đai',
  'Hướng dẫn chấm thi thăng đai bằng điện thoại, bằng máy tính bảng',
  'Hướng dẫn quản lý CLB VIP: điểm danh, học phí, lệ phí thi đai',
  'Hướng dẫn giải đấu cho CLB liên đoàn',
  'Hướng dẫn công việc Thư ký giải',
];

late pw.Font _regular, _bold;

pdf.PdfColor _c(Color c) => pdf.PdfColor.fromInt(c.toARGB32());

pw.TextStyle _s(double size, {pw.Font? font, Color color = UIColor.text, double line = 2.5}) =>
    pw.TextStyle(font: font ?? _regular, fontSize: size, color: _c(color), lineSpacing: line);

/// [text] with `**bold**` parts.
pw.Widget _rich(String text, {double size = 12.5, Color color = UIColor.text}) => pw.RichText(
      text: pw.TextSpan(children: [
        for (final (i, part) in composeVi(text).split('**').indexed) pw.TextSpan(text: part, style: _s(size, font: i.isOdd ? _bold : _regular, color: color)),
      ]),
    );

pw.Widget _text(String text, pw.TextStyle style) => pw.Text(composeVi(text), style: style);

pw.Widget _trialPill({double size = 9}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: size, vertical: size * 0.45),
      decoration: pw.BoxDecoration(
        color: _c(UIColor.deadlineBg),
        border: pw.Border.all(color: _c(UIColor.deadlineLine)),
        borderRadius: pw.BorderRadius.circular(size),
      ),
      child: _text(_trial, _s(size, font: _bold, color: UIColor.deadlineText)),
    );

/// A screen of this run, or the one kept by FEATURE_INTRO_RAW when only some scenes were run
/// (`--plain-name "the weigh-in"`, then `--plain-name "$_title"`).
Uint8List _png(String name) => _shots[name] ?? File('$_out/raw/$name.png').readAsBytesSync();

pw.Widget _picture((String, double, String) p) {
  final (name, width, caption) = p;
  final image = pw.MemoryImage(_png(name));
  final radius = image.height! > image.width! ? 10.0 : 6.0;
  return pw.SizedBox(
    width: width,
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Container(
        foregroundDecoration: pw.BoxDecoration(border: pw.Border.all(color: _c(UIColor.fieldLine), width: 0.8), borderRadius: pw.BorderRadius.circular(radius)),
        child: pw.ClipRRect(
          horizontalRadius: radius,
          verticalRadius: radius,
          child: pw.Image(image, width: width),
        ),
      ),
      pw.SizedBox(height: 4),
      _text(caption, _s(10, color: UIColor.textBody)),
    ]),
  );
}

pw.Widget _bullet(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          width: 5,
          height: 5,
          margin: const pw.EdgeInsets.only(top: 6.5, right: 8),
          decoration: pw.BoxDecoration(color: _c(UIColor.red), shape: pw.BoxShape.circle),
        ),
        pw.Expanded(child: _rich(text)),
      ]),
    );

pw.Widget _box(List<pw.Widget> children) => pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: pw.BoxDecoration(color: _c(UIColor.iconBg), borderRadius: pw.BorderRadius.circular(8)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
    );

pw.Page _page(int number, int pages, String title, String lead, List<pw.Widget> body) => pw.Page(
      pageFormat: pdf.PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 28),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            width: 28,
            height: 28,
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(color: _c(UIColor.red), borderRadius: pw.BorderRadius.circular(8)),
            child: _text('$number', _s(15, font: _bold, color: UIColor.white)),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Padding(padding: const pw.EdgeInsets.only(top: 1), child: _text(title, _s(18, font: _bold, color: UIColor.ink, line: 1))),
          ),
          pw.SizedBox(width: 10),
          pw.Padding(padding: const pw.EdgeInsets.only(top: 5), child: _trialPill()),
        ]),
        pw.SizedBox(height: 6),
        _text(lead, _s(12.5, color: UIColor.textBody)),
        pw.SizedBox(height: 14),
        ...body,
        pw.Spacer(),
        pw.Divider(color: _c(UIColor.line), height: 12, thickness: 0.8),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          _text('$guideSite · Tính năng mới, đang thử nghiệm · Ảnh chụp với dữ liệu mẫu', _s(8.5, color: UIColor.textMuted)),
          _text('${number + 1}/$pages', _s(8.5, color: UIColor.textMuted)),
        ]),
      ]),
    );

pw.Page _cover() => pw.Page(
      pageFormat: pdf.PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Container(
        color: _c(UIColor.sidebar),
        padding: const pw.EdgeInsets.fromLTRB(42, 46, 42, 34),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', _s(12, font: _bold, color: UIColor.brandRing)),
          pw.SizedBox(height: 14),
          _text('Giới thiệu tính năng mới\ncủa website', _s(31, font: _bold, color: UIColor.white, line: 2)),
          pw.SizedBox(height: 12),
          pw.Row(children: [
            _trialPill(size: 11),
            pw.SizedBox(width: 12),
            _text('$guideSite · cập nhật ngày ${formatDate(DateTime.now())}', _s(11, color: UIColor.sidebarText)),
          ]),
          pw.SizedBox(height: 12),
          _text('Các tính năng trong tài liệu này đang được thử nghiệm: có thể còn lỗi và còn thay đổi theo góp ý của các đơn vị.',
              _s(12.5, color: UIColor.white)),
          pw.SizedBox(height: 20),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final (name, width) in const [('board-cover', 384.0), ('judge-pick', 100.0)]) ...[
              pw.ClipRRect(
                horizontalRadius: 7,
                verticalRadius: 7,
                child: pw.Image(pw.MemoryImage(_png(name)), width: width, height: 222, fit: pw.BoxFit.cover, alignment: pw.Alignment.topLeft),
              ),
              if (name == 'board-cover') pw.SizedBox(width: 20),
            ],
          ]),
          pw.SizedBox(height: 22),
          for (final row in const [
            [
              ('Danh sách thi thăng đai', 'Chọn cả câu lạc bộ trong một lần bấm'),
              ('Giám khảo chấm thi', 'Quét mã QR, chấm trên điện thoại'),
            ],
            [
              ('Chiếu kết quả thi', 'Nhóm chấm xong tự lên màn hình'),
              ('Quản lý câu lạc bộ (VIP)', 'Điểm danh, học phí, lệ phí thi đai, kho ảnh'),
            ],
            [
              ('Cân ký', 'Cân và ký xác nhận trên máy tính bảng'),
              ('Bốc thăm, sơ đồ', 'Chiếu cảnh bốc thăm, xem sơ đồ trên web'),
            ],
            [
              ('Bảng điểm Kumite, Kata', 'Mở từ sơ đồ, chiếu lên màn hình lớn'),
              ('Tải file, xuất danh sách', 'Lưu vào điện thoại, xuất theo từng đơn vị'),
            ],
          ])
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                for (final (i, (name, what)) in row.indexed) ...[
                  if (i > 0) pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      decoration: pw.BoxDecoration(color: _c(UIColor.sidebarActive), borderRadius: pw.BorderRadius.circular(8)),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        _text(name, _s(13, font: _bold, color: UIColor.white)),
                        pw.SizedBox(height: 2),
                        _text(what, _s(10.5, color: UIColor.sidebarText)),
                      ]),
                    ),
                  ),
                ],
              ]),
            ),
          pw.Spacer(),
          _text('Ảnh chụp từ website với dữ liệu mẫu: tên người, câu lạc bộ, giải đấu và tài khoản ngân hàng đều là ví dụ.',
              _s(9, color: UIColor.sidebarMuted)),
        ]),
      ),
    );

Future<Uint8List> _document() async {
  Future<pw.Font> face(String name) async => pw.Font.ttf(await rootBundle.load('packages/ui_kit/assets/fonts/be_vietnam_pro_$name.ttf'));
  _regular = await face('regular');
  _bold = await face('bold');
  final doc = pw.Document(title: '$_title (đang thử nghiệm)', author: 'Liên đoàn Karate tỉnh Lâm Đồng');
  final pages = _features.length + 2;
  doc.addPage(_cover());
  for (final (i, f) in _features.indexed) {
    doc.addPage(_page(i + 1, pages, f.title, f.lead, [
      for (final row in f.pictures) ...[
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final (j, p) in row.indexed) ...[if (j > 0) pw.SizedBox(width: 16), _picture(p)],
        ]),
        pw.SizedBox(height: 10),
      ],
      pw.SizedBox(height: 4),
      for (final p in f.points) _bullet(p),
      pw.SizedBox(height: 4),
      _box([_rich('**Ai dùng được:** ${f.who}')]),
    ]));
  }
  doc.addPage(_page(pages - 1, pages, 'Tải file, xuất danh sách, hướng dẫn', 'Dùng điện thoại vẫn tải, mở và gửi được file của web.', [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _picture(const ('download', 172, 'Sau khi tải một file về điện thoại')),
      pw.SizedBox(width: 22),
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final p in const [
            'File nằm trong mục **Tải về** của điện thoại iPhone hoặc Android.',
            'Bấm **“Mở bằng ứng dụng khác”** để xem bằng Google Trang tính, Google Tài liệu, hoặc gửi qua Zalo.',
            'Câu lạc bộ xuất danh sách của mình ra **Excel, Word, PDF**.',
            'Ban tổ chức giải và Liên đoàn xuất danh sách **toàn bộ** hoặc **theo từng đơn vị**.',
          ])
            _bullet(p),
          pw.SizedBox(height: 10),
          _box([
            _text('Tài liệu hướng dẫn từng bước (PDF)', _s(12.5, font: _bold, color: UIColor.ink)),
            pw.SizedBox(height: 6),
            for (final name in _guides) _bullet(name),
          ]),
        ]),
      ),
    ]),
    pw.SizedBox(height: 18),
    pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _c(UIColor.deadlineBg),
        border: pw.Border.all(color: _c(UIColor.deadlineLine)),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _text('Các tính năng này đang thử nghiệm', _s(14, font: _bold, color: UIColor.deadlineText)),
        pw.SizedBox(height: 5),
        _rich('Gặp lỗi hoặc có góp ý, mời các đơn vị nhắn **Zalo admin** ở trang **Liên hệ** trên $guideSite. Chụp ảnh màn hình và ghi rõ đang làm '
            'việc gì thì lỗi được tìm ra nhanh hơn.'),
      ]),
    ),
  ]));
  return doc.save();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
  });

  _scene('the candidates list', _examList);
  _scene('the judges', _judges);
  _scene('the exam results on a big screen', _results);
  _scene('a VIP club', _vip);
  _scene('the weigh-in', _weigh);
  _scene('draws, brackets and the scoreboard', _brackets);
  _scene('downloads on a phone', _downloads);

  testWidgets(_title, (tester) async {
    final bytes = (await tester.runAsync(_document))!;
    Directory(_out).createSync(recursive: true);
    File('$_out/$_title (đang thử nghiệm).pdf').writeAsBytesSync(bytes);
  }, skip: _out.isEmpty);
}
