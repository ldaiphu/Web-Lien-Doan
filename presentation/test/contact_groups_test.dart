import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/contact/contact_page.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('"Liên hệ" keeps the clubs of one Trưởng CLB next to each other, each on its own card', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    repo.contactList
      ..clear()
      ..addAll(const [
        ClubContact(id: 'm', name: 'CLB Mai', area: 'Đà Lạt'),
        ClubContact(id: 'z', name: 'Võ đường Zeta', area: 'Bảo Lộc', headGroup: 'b'),
        ClubContact(id: 'b', name: 'CLB Bình', area: 'Đà Lạt', headGroup: 'b'),
        ClubContact(id: 'a', name: 'CLB An', area: 'Đà Lạt'),
      ]);
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Liên hệ')));
    await tester.pumpAndSettle();

    final cards = tester.widgetList<ClubContactCard>(find.byType(ClubContactCard)).map((c) => c.contact.name).toList();
    expect(cards, ['CLB An', 'CLB Bình', 'Võ đường Zeta', 'CLB Mai']);
    expect(find.text('Cùng Trưởng CLB với: Võ đường Zeta'), findsOneWidget);
    expect(find.text('Cùng Trưởng CLB với: CLB Bình'), findsOneWidget);
    expect(find.byKey(const ValueKey('club-siblings:a')), findsNothing);
  });
}
