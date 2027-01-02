import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_rental/pages.dart';
import 'club_rental/store.dart';
import 'fake_repository.dart';

void main() {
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
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = RentalStore();
      final state = RentalState(demoRepository(), store);
      await tester.pumpWidget(RentalApp(state: state, store: store));
      await tester.runAsync(() async {
        await state.init();
        await state.signIn(kOwnerLogin, 'secret123');
      });
      Future<void> settle() => tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 8));
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await settle();
        await tester.tap(f);
        await settle();
      }

      Future<void> open(Section s) => tap(width >= 900 ? find.byKey(ValueKey('nav:${s.name}')) : find.byType(NavigationDestination).at(s.index));
      await settle();
      await tap(find.byKey(const ValueKey('try')));
      expect(find.textContaining('Học phí chưa đóng'), findsOneWidget);

      await open(Section.members);
      expect(find.text('Thêm hồ sơ'), findsOneWidget);
      expect(find.textContaining('iên đoàn'), findsNothing);
      await open(Section.management);
      await tap(find.text('Học phí').first);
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
          belt: false, detail: 'Hoàn thành khóa hè', event: 'Khóa hè Mẫu', day: DateTime(2026, 7, 1))))!;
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
      await open(Section.management);
      expect(find.text('Tạm khóa vì gói đã hết hạn'), findsOneWidget);
      await open(Section.tournaments);
      await tap(find.byKey(const ValueKey('desk:manage')));
      expect(find.text('Tạm khóa vì gói đã hết hạn'), findsOneWidget);

      await open(Section.verify);
      expect(find.byKey(const ValueKey('cert-issue')), findsNothing);

      await open(Section.plan);
      await tap(find.byKey(const ValueKey('plan:medium')));
      await tap(find.byKey(const ValueKey('months:12')));
      await tap(find.byKey(const ValueKey('paid')));
      expect(store.mine.pending!.amount, 199000 * 12 * 80 ~/ 100);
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
  }
}
