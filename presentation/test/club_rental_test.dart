import 'dart:io';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/athletes/management_page.dart' show dayTitle;
import 'package:presentation/state/page_history.dart';
import 'package:presentation/utils/exports.dart';

import 'club_rental/pages.dart';
import 'club_rental/store.dart';
import 'fake_repository.dart';

/// The demo opened at one width, signed in as the club's owner.
class _Site {
  final WidgetTester tester;
  final double width;
  final history = MemoryHistoryBackend();
  final store = RentalStore();
  late final state = RentalState(demoRepository(), store, history: history);

  _Site(this.tester, this.width);

  static Future<_Site> start(WidgetTester tester, double width) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final site = _Site(tester, width);
    await tester.pumpWidget(RentalApp(state: site.state, store: site.store));
    await tester.runAsync(() async {
      await site.state.init();
      await site.state.signIn(kOwnerLogin, 'secret123');
    });
    await site.settle();
    await site.tap(find.byKey(const ValueKey('try')));
    return site;
  }

  Future<void> settle() => tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 8));

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await settle();
    await tester.tap(f);
    await settle();
  }

  Future<void> tapKey(String key) => tap(find.byKey(ValueKey(key)));

  Future<void> open(Section s) async {
    if (width >= 900) return tapKey('nav:${s.name}');
    if (s.index < 4) return tap(find.byType(NavigationDestination).at(s.index));
    await tap(find.byType(NavigationDestination).last);
    await tapKey('more:${s.name}');
  }

  Future<void> type(String key, String text) =>
      tester.enterText(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);

  /// The browser's Back button.
  Future<void> back() async {
    history.back();
    await settle();
  }
}

/// A Gói Nhỏ account with one 6-month term that began [daysAgo] days ago.
RentalClub _small(int daysAgo) {
  final from = dayOf(DateTime.now()).subtract(Duration(days: daysAgo));
  return RentalClub(id: 'x', name: 'X', owner: 'X', place: 'X', students: 55, terms: [PaidTerm.of(Order.plan(Plan.small, 6, from), from)]);
}

void main() {
  test('an upgrade costs the difference for the days left, in thousands', () {
    final prices = RentalPrices.standard;
    final fresh = _small(0).upgradeTo(Plan.medium, prices);
    expect((fresh.next, fresh.credit, fresh.due), (1075000, 535000, 540000));
    final c = _small(91), u = c.upgradeTo(Plan.medium, prices);
    final total = dayOf(c.expires).difference(dayOf(c.terms.single.from)).inDays;
    expect(u.due, (540000 * c.daysLeft / total / 1000).round() * 1000);
    expect(u.due, closeTo(270000, 5000));
    expect(u.next - u.credit, u.due);
    // a second upgrade counts from the plan already upgraded to
    final store = RentalStore(), mine = store.mine, ends = mine.expires;
    store.order(Order.upgrade(mine.upgradeTo(Plan.medium, prices), DateTime.now()));
    store.confirm(mine);
    expect((mine.plan, mine.expires), (Plan.medium, ends));
    final again = mine.upgradeTo(Plan.large, prices);
    expect(again.due, closeTo((prices.price(Plan.large, 6) - prices.price(Plan.medium, 6)) * mine.terms.single.left, 1000));
    // a renewal bought meanwhile begins when this term ends
    store.order(Order.plan(Plan.small, 1, DateTime.now()));
    store.confirm(mine);
    expect((mine.plan, mine.terms.last.from), (Plan.medium, ends));
  });

  test('the plan that fits, and the warnings from 80 %', () {
    expect([for (final n in [0, 50, 51, 150, 151]) Plan.fitting(n)], [Plan.small, Plan.small, Plan.medium, Plan.medium, Plan.large]);
    final c = _small(0);
    expect([for (final n in [39, 40, 50, 51]) ((c..students = n).nearlyFull, c.over)], [(false, false), (true, false), (true, false), (false, true)]);
    final trial = RentalClub(id: 'x', name: 'X', owner: 'X', place: 'X', students: 60, trialEnds: DateTime(2099));
    expect((trial.trial, trial.over, trial.canUpgrade), (true, true, false));
  });

  // the real font: the test font hides or invents overflows
  setUpAll(() async {
    final loader = FontLoader('packages/ui_kit/be_vietnam_pro');
    for (final f in Directory('../ui_kit/assets/fonts').listSync().whereType<File>()) {
      if (f.path.contains('be_vietnam_pro') && f.path.endsWith('.ttf')) loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  });

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('a club orders a plan, the operator confirms it, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:store, :state, :settle, :tap, :open, :type) = site;
      expect(find.textContaining('Học phí chưa đóng'), findsOneWidget);

      await open(Section.members);
      expect(find.text('Thêm hồ sơ'), findsOneWidget);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await open(Section.management);
      await tap(find.text('Học phí').first);
      expect(find.textContaining('iên đoàn'), findsNothing);

      // a belt exam: candidates, fee, marks, closed for who paid, the last one later, reopened
      await open(Section.exams);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await tap(find.byKey(const ValueKey('exam-new')));
      await type('exam-name', 'Kỳ thi thử');
      await type('exam-fee', '100.000');
      await tap(find.byKey(const ValueKey('exam-save')));
      final exam = state.clubExams.firstWhere((e) => e.name == 'Kỳ thi thử');
      expect(exam.entryFee, 100000);
      await tap(find.byKey(const ValueKey('exam-add')));
      for (final id in ['v10', 'v11', 'v12']) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('pick:$id')), 120,
            scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
        await tap(find.byKey(ValueKey('pick:$id')));
      }
      await tap(find.byKey(const ValueKey('pick-save')));
      BeltExamEntry of(String id) => state.candidatesOf(exam).firstWhere((e) => e.athleteId == id);
      String belt(String id) => state.athletes.firstWhere((a) => a.id == id).beltRank!;
      final [b10, b11, b12] = [for (final id in ['v10', 'v11', 'v12']) belt(id)];
      String next(String b) => kBeltRanks[beltIndex(b) + 1];
      expect(of('v10').targetBelt, next(b10));
      // paid through the window with its QR code, then the next one reduced and unpaid
      await tap(find.byKey(ValueKey('fee:${of('v10').id}')));
      expect(find.textContaining('THI DAI'), findsWidgets);
      await tap(find.byKey(const ValueKey('fee-paid')));
      await tap(find.byKey(ValueKey('fee:${of('v11').id}')));
      await type('fee-amount', '50000');
      await settle();
      await tap(find.byKey(const ValueKey('fee-save')));
      expect(state.feeOf(exam, of('v11')), 50000);
      expect(state.owesFee(exam, of('v11')), isTrue);
      expect(state.owesFee(exam, of('v10')), isFalse);
      // scores give the result; a tap gives it without scores
      await tap(find.byKey(ValueKey('marks:${of('v10').id}')));
      await type('score:kata', '7,5');
      await type('score:kihon', '12');
      await tap(find.byKey(const ValueKey('marks-save')));
      expect(find.textContaining('Điểm là số'), findsOneWidget);
      await type('score:kihon', '6');
      await tap(find.byKey(const ValueKey('marks-save')));
      expect(of('v10').result, ExamResult.passed);
      await tap(find.byKey(ValueKey('result:${of('v11').id}:passed')));
      // two judges mark on their own links; their average comes in
      await tap(find.byKey(const ValueKey('exam-judges')));
      await tap(find.byKey(const ValueKey('judge-count:2')));
      await tap(find.byKey(const ValueKey('judge-links-open')));
      expect(find.textContaining('iên đoàn'), findsNothing);
      final links = await state.repo.examJudgeLinks(exam.id!);
      expect(links, hasLength(2));
      for (final (l, score) in [(links[0], 4.0), (links[1], 5.0)]) {
        await state.repo.saveExamJudgeMarks(l.token, of('v12').id!, {ExamPart.kata: ExamMark.score(score)});
      }
      await tap(find.text('Đóng'));
      await tap(find.byKey(const ValueKey('exam-pull')));
      await tap(find.text('Lấy điểm'));
      expect(state.marksOf(of('v12')).marks[ExamPart.kata]!.score, 4.5);
      expect(of('v12').result, ExamResult.failed);
      // the result screen takes only who every judge finished and agrees on
      Future<void> judged(List<bool> verdicts) async {
        for (final (i, l) in links.indexed) {
          await state.repo.saveExamJudgeMarks(l.token, of('v12').id!, {for (final p in ExamPart.values) p: const ExamMark.score(4)}, verdict: verdicts[i]);
        }
      }

      await state.repo.saveExamMarks([ExamMarks(entryId: of('v12').id!, examId: exam.id!)]);
      await state.setResult(of('v12'), ExamResult.pending);
      expect(await state.pullFinished(exam), {of('v12').id});
      await judged([true, false]);
      expect(await state.pullFinished(exam), {of('v12').id});
      expect(of('v12').result, ExamResult.pending);
      await judged([false, false]);
      expect(await state.pullFinished(exam), isEmpty);
      expect(of('v12').result, ExamResult.failed);
      // groups, and the honours given from the result screen's window
      await tap(find.byKey(const ValueKey('exam-groups')));
      await tap(find.byKey(const ValueKey('exam-group-divide')));
      await tap(find.byKey(const ValueKey('exam-groups-save')));
      expect(state.groupsOf(exam).groupOf(of('v10').id), isNotNull);
      await tap(find.byKey(const ValueKey('exam-project')));
      await tap(find.byKey(const ValueKey('honor-pick:top:0')));
      await tap(find.textContaining(of('v10').fullName).last);
      expect(of('v10').result, ExamResult.top);
      await tap(find.text('Đóng').last);
      await tap(find.byKey(const ValueKey('exam-close')));
      await tap(find.byKey(const ValueKey('close-paid')));
      expect(await state.repo.examJudgeLinks(exam.id!), isEmpty);
      expect([belt('v10'), belt('v11'), belt('v12')], [next(b10), b11, b12]);
      expect(state.certificateOf(of('v10'))!.issuer, store.unit.name);
      expect(state.certificateOf(of('v11')), isNull);
      expect(() => state.setResult(of('v12'), ExamResult.passed), throwsA(isA<AppException>()));
      await tap(find.byKey(ValueKey('exam-award:${of('v11').id}')));
      expect(belt('v11'), next(b11));
      final code = state.certificateOf(of('v10'))!.code;
      await tap(find.byKey(const ValueKey('exam-reopen')));
      await tap(find.text('Mở lại').last);
      expect([belt('v10'), belt('v11')], [b10, b11]);
      expect(state.certificates.firstWhere((c) => c.code == code).revoked, isTrue);
      expect(find.textContaining('iên đoàn'), findsNothing);

      // tournaments: the club enters people, the organisers run them on the same data
      await open(Section.tournaments);
      expect(state.isMaster, isFalse);
      expect(find.text('Giải Karate mở rộng Mẫu'), findsWidgets);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await tap(find.byKey(const ValueKey('desk:manage')));
      expect(state.isMaster, isTrue);
      expect(find.byKey(const ValueKey('tournament-create')), findsOneWidget);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await tap(find.byKey(const ValueKey('desk:live')));
      expect(find.textContaining('iên đoàn'), findsNothing);
      await open(Section.members);
      expect(state.isMaster, isFalse);
      expect(find.text('Thêm hồ sơ'), findsOneWidget);

      // verification: look-ups, a certificate issued, its page names the unit, then revoked
      await open(Section.verify);
      await tap(find.byKey(const ValueKey('sample:$kSampleCertificate')));
      expect(find.text('Giấy chứng nhận hợp lệ'), findsOneWidget);
      expect(find.text('ĐƠN VỊ XÁC THỰC'), findsOneWidget);
      await tap(find.byKey(const ValueKey('verify-close')));
      await tap(find.byKey(const ValueKey('sample:TD1001')));
      expect(find.text('Thẻ cán bộ hợp lệ'), findsOneWidget);
      expect(find.text('ĐƠN VỊ XÁC THỰC'), findsOneWidget);
      await tap(find.byKey(const ValueKey('verify-close')));
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('verify-code')), matching: find.byType(EditableText)), 'KHONGCO');
      await tap(find.byKey(const ValueKey('verify-find')));
      expect(find.byKey(const ValueKey('verify-error')), findsOneWidget);
      final made = (await tester.runAsync(() => state.issueCertificate(state.athletes.first,
          belt: false, detail: 'Hoàn thành khóa hè', event: 'Khóa hè Mẫu', day: DateTime(2099, 7, 1))))!;
      await settle();
      expect(find.byKey(ValueKey('cert:${made.code}')), findsOneWidget);
      await tester.runAsync(() => state.revokeCertificate(made.code));
      await settle();
      // what the windows of the QR codes read
      final other = RentalStore(), otherRepo = demoRepository();
      unpackVerify(packVerify(store, state.repo as FakeRepository), other, otherRepo);
      expect((await otherRepo.verifyCertificate(made.code))!.revoked, isTrue);
      expect(other.unit.name, store.unit.name);
      // another name: the unit waits to be checked again
      await tap(find.byKey(const ValueKey('unit-edit')));
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('unit-name')), matching: find.byType(EditableText)), 'Võ đường Khác');
      await tap(find.byKey(const ValueKey('unit-save')));
      expect(store.unit.checked, isFalse);
      expect(find.textContaining('iên đoàn'), findsNothing);

      // expired: read-only members, no attendance, no organising
      await open(Section.plan);
      await tap(find.byKey(const ValueKey('toggle-expired')));
      await open(Section.members);
      expect(find.text('Thêm hồ sơ'), findsNothing);
      await open(Section.exams);
      expect(find.byKey(const ValueKey('exam-new')), findsNothing);
      await open(Section.management);
      expect(find.text('Tạm khóa vì gói đã hết hạn'), findsOneWidget);
      await open(Section.tournaments);
      await tap(find.byKey(const ValueKey('desk:manage')));
      expect(find.text('Tạm khóa vì gói đã hết hạn'), findsOneWidget);

      await open(Section.verify);
      expect(find.byKey(const ValueKey('cert-issue')), findsNothing);

      // the operator changes the prices and turns the tournament fee off and on; the club pays one
      await tap(find.byKey(const ValueKey('view:admin')));
      await tap(find.byKey(const ValueKey('prices-edit')));
      await type('price-plan:medium', '210.000');
      await type('price-limit:2', '90');
      await tap(find.byKey(const ValueKey('prices-save')));
      expect(find.text('Phải lớn hơn mức 1.'), findsOneWidget);
      await type('price-limit:2', '250');
      await type('price-fee:1', '250.000');
      await tap(find.byKey(const ValueKey('prices-save')));
      expect(store.prices.monthly[Plan.medium], 210000);
      await tap(find.byKey(const ValueKey('tournaments-open')));
      await tap(find.byKey(const ValueKey('view:club')));
      await open(Section.plan);
      expect(find.byKey(const ValueKey('tournament-name')), findsNothing);
      await tap(find.byKey(const ValueKey('view:admin')));
      await tap(find.byKey(const ValueKey('tournaments-open')));
      await tap(find.byKey(const ValueKey('view:club')));
      await open(Section.plan);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await type('tournament-name', 'Giải thử');
      await tap(find.byKey(const ValueKey('tier:0')));
      await tap(find.byKey(const ValueKey('tournament-paid')));
      expect(store.mine.pending!.amount, 250000);
      final ends = store.mine.expires;
      await tap(find.byKey(const ValueKey('go-admin')));
      await tap(find.byKey(const ValueKey('confirm:c1')));
      expect(store.receipts.first.order.label, 'Giải thử · Đến 100 VĐV');
      expect(store.mine.expires, ends);
      await tap(find.byKey(const ValueKey('view:club')));

      await open(Section.plan);
      await tap(find.byKey(const ValueKey('plan:medium')));
      await tap(find.byKey(const ValueKey('months:12')));
      await tap(find.byKey(const ValueKey('paid')));
      expect(store.mine.pending!.amount, 210000 * 12 * 80 ~/ 100);
      await tap(find.byKey(const ValueKey('go-admin')));
      await tap(find.byKey(const ValueKey('unit-check')));
      expect(store.unit.checked, isTrue);
      await tap(find.byKey(const ValueKey('confirm:c1')));
      expect(store.mine.expired, isFalse);
      expect(store.mine.plan, Plan.medium);
      expect(store.mine.daysLeft, inInclusiveRange(364, 366));

      await tester.tap(find.byKey(const ValueKey('view:club')));
      await settle();
      await open(Section.members);
      expect(find.text('Thêm hồ sơ'), findsOneWidget);
    });

    testWidgets('the browser\'s Back goes to the page before, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:state, :open, :tapKey, :back) = site;
      await open(Section.members);
      await open(Section.exams);
      final exam = state.clubExams.first;
      await tapKey('exam-open:${exam.id}');
      expect(site.history.location, '/thi-len-dai/${exam.id}');
      // an open dialog only closes
      await tapKey('exam-add');
      expect(find.byKey(const ValueKey('pick-save')), findsOneWidget);
      await back();
      expect(find.byKey(const ValueKey('pick-save')), findsNothing);
      expect(find.byKey(const ValueKey('exam-back')), findsOneWidget);
      // the exam, its list, the page before, the overview, the landing page
      await back();
      expect(find.byKey(ValueKey('exam-open:${exam.id}')), findsOneWidget);
      await back();
      expect(find.text('Thêm hồ sơ'), findsOneWidget);
      await back();
      expect(find.textContaining('Học phí chưa đóng'), findsOneWidget);
      await back();
      expect(find.byKey(const ValueKey('try')), findsOneWidget);
      expect(site.history.at, 1);
      // the first page: a dialog there closes too, then the browser leaves the site
      await tapKey('sample:$kSampleCertificate');
      expect(find.byKey(const ValueKey('verify-close')), findsOneWidget);
      await back();
      expect(find.byKey(const ValueKey('verify-close')), findsNothing);
      expect(site.history.at, 1);
      await back();
      expect(site.history.at, 0);
      // forward again, then the organisers' desk and back to the club's account
      site.history.go(2);
      await site.settle();
      await open(Section.tournaments);
      await tapKey('desk:manage');
      expect(state.isMaster, isTrue);
      await back();
      expect(state.isMaster, isFalse);
      expect(site.history.location, '/giai-dau');
    });

    testWidgets('unpaid tuition lists every month, last year\'s too, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:state, :open, :tapKey) = site;
      final repo = state.repo as FakeRepository;
      // v17 has paid nothing since December of last year
      final now = monthOf(DateTime.now()), from = DateTime(now.year - 1, 12);
      repo.rateRows
        ..clear()
        ..add(TuitionRate(clubId: 'c1', fromMonth: from, mode: TuitionMode.month, amount: 300000));
      repo.paymentRows.removeWhere((p) => p.athleteId == 'v17');
      repo.termRows
        ..removeWhere((t) => t.athleteId == 'v17')
        ..add(StudentTerm(athleteId: 'v17', clubId: 'c1', startMonth: from));
      await open(Section.members);
      await open(Section.overview);
      // the overview: every name, each with its QR code and message
      await tapKey('owes-all');
      await tapKey('owes:v17');
      expect(find.byKey(const ValueKey('tuition-qr-dialog')), findsOneWidget);
      expect(find.textContaining('tháng 12/${from.year}'), findsWidgets);
      await site.back();
      expect(find.byKey(const ValueKey('tuition-qr-dialog')), findsNothing);
      await open(Section.management);
      await site.tap(find.text('Học phí').first);
      final row = find.byKey(const ValueKey('debt:v17'));
      expect(find.descendant(of: row, matching: find.textContaining('Tháng 12/${from.year}: 300.000')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining('Tháng ${monthLabel(now)}: 300.000')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining(groupThousands(300000 * (now.month + 1)))), findsOneWidget);
      await tapKey('debt-qr:v17');
      expect(find.byKey(const ValueKey('tuition-qr-dialog')), findsOneWidget);
      await site.back();
      // recording last year's month leaves this year's
      await tapKey('debt-pay:v17');
      await site.tap(find.text('Lưu khoản đóng'));
      expect(repo.paymentRows.last.fromMonth, from);
      expect(find.descendant(of: row, matching: find.textContaining('12/${from.year}')), findsNothing);
    });

    testWidgets('a parent is found, called and named with the tuition QR code, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:state, :open, :tapKey, :type) = site;
      await open(Section.members);
      await tester.enterText(find.byType(EditableText).first, '0900000003');
      await site.settle();
      expect(find.text('Bùi Tuấn Kiệt'), findsNothing);
      await site.tap(find.text('Phạm Đức Duy').first);
      expect(find.text('Phạm Thị Mẫu · 0900000003'), findsOneWidget);
      expect(find.byKey(const ValueKey('parent-call')), findsOneWidget);
      await site.tap(find.text('Chỉnh sửa'));
      await type('parent-name', 'Lê Văn Khác');
      await site.tap(find.text('Lưu thay đổi'));
      expect(state.athleteById('v3')!.parentName, 'Lê Văn Khác');
      await site.back();
      final list = athletesExport(state, clubId: 'c1');
      final column = list.columns.indexWhere((c) => c.title == 'Họ tên phụ huynh');
      expect(list.rows.firstWhere((r) => r[1] == 'Phạm Đức Duy').skip(column).take(2), ['Lê Văn Khác', '0900000003']);
      await open(Section.overview);
      await tapKey('owes:v3');
      expect(find.text('Gửi phụ huynh: Lê Văn Khác · 0900000003'), findsOneWidget);
    });

    testWidgets('one account, two clubs, over its plan, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:state, :store, :open, :tapKey, :type) = site;
      // the overview says so, and how it is counted
      expect(find.text('Vượt mức Gói Nhỏ: 55/50 võ sinh'), findsOneWidget);
      const sum = 'Võ đường Mẫu 22 em + Võ đường Mẫu 2 33 em = 55 em, nên dùng Gói Vừa.';
      expect(find.textContaining(sum), findsOneWidget);
      // the other club: its own members, attendance, tuition and exams
      await tapKey('club-picker');
      await tapKey('club-pick:own2');
      expect(state.activeClubId, 'own2');
      expect(find.byKey(const ValueKey('owes:w1')), findsOneWidget);
      expect(find.byKey(const ValueKey('owes:v3')), findsNothing);
      await open(Section.members);
      expect(state.visibleAthletes, hasLength(34));
      await open(Section.management);
      if (width >= 700) await site.tap(find.text('Theo buổi'));
      expect(find.byKey(const ValueKey('session:v3')), findsNothing);
      await open(Section.exams);
      expect(state.clubExams, isEmpty);
      // over the limit members are still added, with a reminder
      await state.saveAthlete(const Athlete(clubId: 'own2', fullName: 'Mới Văn Mẫu', birthYear: 2015));
      await site.settle();
      expect(store.mine.students, 56);
      expect(find.textContaining('Đã có 56/50 võ sinh'), findsOneWidget);
      // a third club
      await tapKey('club-picker');
      await tapKey('club-add');
      await type('club-name', 'Võ đường Mẫu 3');
      await tapKey('club-save');
      expect(state.clubName(state.activeClubId), 'Võ đường Mẫu 3');
      expect(state.visibleAthletes, isEmpty);
      expect(state.ownClubs, hasLength(3));
      await tapKey('club-picker');
      await tapKey('club-pick:c1');
      expect(state.clubExams, isNotEmpty);
      // upgrade: the sum shown, the operator confirms it, no time added
      await open(Section.plan);
      expect(find.textContaining('iên đoàn'), findsNothing);
      final ends = store.mine.expires, u = store.mine.upgradeTo(Plan.medium, store.prices);
      await tapKey('plan-upgrade');
      expect(find.textContaining('VDS NANG VUA'), findsWidgets);
      expect(find.text(formatVnd(u.due)), findsWidgets);
      await tapKey('upgrade-paid');
      expect((store.mine.pending!.amount, store.mine.plan), (u.due, Plan.small));
      await tapKey('go-admin');
      await tapKey('confirm:c1');
      expect((store.mine.plan, store.mine.expires), (Plan.medium, ends));
      expect(store.receipts.first.order.amount, u.due);
      await site.back();
      expect(find.byKey(const ValueKey('plan-notice')), findsNothing);
    });

    testWidgets('attendance by session, at $width', (tester) async {
      final site = await _Site.start(tester, width);
      final _Site(:state, :open, :tapKey) = site;
      await open(Section.management);
      // first on phones, one tap away elsewhere
      final bySession = find.byKey(const ValueKey('attendance-all'));
      expect(bySession, width < 700 ? findsOneWidget : findsNothing);
      if (width >= 700) await site.tap(find.text('Theo buổi'));
      final today = dayOf(DateTime.now());
      final marks = (state.repo as FakeRepository).attendanceRows;
      AttendanceMark? of(String id, DateTime d) => marks.where((m) => m.athleteId == id && m.day == d).firstOrNull?.mark;
      var d = today;
      while (!const {1, 3, 5}.contains(d.weekday)) {
        d = DateTime(d.year, d.month, d.day - 1);
      }
      expect(find.text(dayTitle(d)), findsOneWidget);
      expect(find.textContaining('đây là buổi gần nhất'), d == today ? findsNothing : findsOneWidget);
      // back over the month's edge, each session by its date, and forward again
      var steps = 0;
      while (d.month == today.month || steps == 0) {
        await site.tap(find.byTooltip('Trước'));
        steps++;
        do {
          d = DateTime(d.year, d.month, d.day - 1);
        } while (!const {1, 3, 5}.contains(d.weekday));
        expect(find.text(dayTitle(d)), findsOneWidget);
      }
      // a day outside the schedule: nobody marked, then the whole class present but one
      marks.removeWhere((m) => m.day == d);
      await open(Section.members);
      await open(Section.management);
      if (width >= 700) await site.tap(find.text('Theo buổi'));
      for (; steps > 0; steps--) {
        await site.tap(find.byTooltip('Trước'));
      }
      expect(find.textContaining('Chưa điểm danh'), findsOneWidget);
      await tapKey('attendance-all');
      expect([for (var i = 0; i < 22; i++) of('v$i', d)], everyElement(AttendanceMark.present));
      await tapKey('session:v3:excused');
      await tapKey('session:v4:absent');
      expect([of('v3', d), of('v4', d)], [AttendanceMark.excused, null]);
      expect(find.textContaining('Có mặt 20 · Có phép 1 · Không phép 1'), findsOneWidget);
      // whole names, in the month's table too
      expect(tester.renderObject<RenderParagraph>(find.text('Đặng Ngọc Hân')).didExceedMaxLines, isFalse);
      await site.tap(find.text('Cả tháng'));
      expect(find.text('Tháng ${monthLabel(monthOf(d))}'), findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(find.text('Đặng Ngọc Hân')).didExceedMaxLines, isFalse);
      expect(find.descendant(of: find.byKey(ValueKey('attendance:v3:${toSqlDate(d)}')), matching: find.text('x')), findsOneWidget);
    });
  }
}
