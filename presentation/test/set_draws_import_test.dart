import 'dart:convert';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/admin/set_draws_import.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// Made-up people only.
void main() {
  testWidgets('SET\'s draw is taken over with its order and byes, and marked as drawn in SET', (tester) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const c = 'Kumite cá nhân nữ';
    final repo = FakeRepository();
    repo.registrationList.addAll(const [
      Registration(id: 'k1', tournamentId: 't1', clubId: 'c1', fullName: 'Trần Thị Mai', birthYear: 2010, gender: 'Nữ', category: c),
      Registration(id: 'k2', tournamentId: 't1', clubId: 'c2', fullName: 'Lê Thu Hà', birthYear: 2010, gender: 'Nữ', category: c),
      Registration(id: 'k3', tournamentId: 't1', clubId: 'c1', fullName: 'Phạm Thị Lan', birthYear: 2011, gender: 'Nữ', category: c),
    ]);
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    String unit(String club) => SetEntryExport.clubName(state.unitName('t1', club));
    String line(int pos, String person, String club) =>
        '${['Giải mẫu', SetEntryExport.categoryName(c), '', '1', '$pos', person, '2010-01-01', '${unit(club)}(X)', ''].map((f) => '"$f"').join(';')}\r\n';
    final csv = '"event";"category";"team";"pool";"pos";"person";"birth";"club";"team_name"\r\n'
        '${line(0, 'Lê_Thu Hà', 'c2')}${line(1, 'Phạm_Thị Lan', 'c1')}${line(2, 'Trần_Thị Mai', 'c1')}';
    SetDrawsImportDialog.debugPick = () async => PickedFile(Uint8List.fromList(utf8.encode(csv)), 'so-do-SET.csv', 'text/csv');
    addTearDown(() => SetDrawsImportDialog.debugPick = null);

    await tester.pumpWidget(AppScope(
      state: state,
      child: const MaterialApp(home: Scaffold(body: SetDrawsImportDialog(tournamentId: 't1'))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('set-draws-pick')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 sơ đồ khớp'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-draws-save')));
    await tester.pumpAndSettle();

    final b = repo.bracketList.single;
    expect(b.fromSet, isTrue);
    // SET's order on SET's lines: the bye beside seed 1, above the third entrant
    expect([for (final p in b.positions) p == null ? null : b.entrants[p].registrationId], ['k2', 'k3', null, 'k1']);
  });
}
