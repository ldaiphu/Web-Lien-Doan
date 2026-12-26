import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/athlete_widgets.dart';

import 'fake_repository.dart';
import 'many_members_demo.dart';

void main() {
  testWidgets('5,000 profiles: 48 at a time, and a new filter starts on page 1', (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(manyMembersDemo());
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.adminClubId = null;
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    final total = state.visibleAthletes.length;
    expect(total, greaterThan(5000));
    expect(find.byType(AthleteProfileCard), findsNWidgets(48));
    expect(find.text('1–48 trong $total hồ sơ'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('athletes-next')));
    await tester.tap(find.byKey(const ValueKey('athletes-next')));
    await tester.pumpAndSettle();
    expect(find.text('49–96 trong $total hồ sơ'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Võ Sinh Mẫu 4321');
    await tester.pumpAndSettle();
    expect(find.byType(AthleteProfileCard), findsOneWidget);
    expect(find.byKey(const ValueKey('athletes-count')), findsNothing, reason: 'one page needs no page numbers');
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('49–96 trong $total hồ sơ'), findsOneWidget, reason: 'the same list again is where it was left');
  });
}
