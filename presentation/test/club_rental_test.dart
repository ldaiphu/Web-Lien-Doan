import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_rental/pages.dart';
import 'club_rental/store.dart';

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

      await open(Section.plan);
      await tap(find.byKey(const ValueKey('plan:medium')));
      await tap(find.byKey(const ValueKey('months:12')));
      await tap(find.byKey(const ValueKey('paid')));
      expect(store.mine.pending!.amount, 199000 * 12 * 80 ~/ 100);
      await tap(find.byKey(const ValueKey('go-admin')));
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
