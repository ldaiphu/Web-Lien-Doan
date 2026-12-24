import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

Future<(AppState, FakeRepository)> _signedIn(String email) async {
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  final state = AppState(repo);
  await state.init();
  await state.signIn(email, FakeRepository.password);
  return (state, repo);
}

void main() {
  test('the report: units, athletes by gender, categories, fees and the medal standings', () async {
    final (state, _) = await _signedIn(FakeRepository.masterEmail);
    final t = state.tournamentById('t1')!;
    final o = TournamentOverview.compute(t, state.registrations);
    final tally = state.medalTallyOf(t);
    final table = tournamentReportExport(state, t);
    final leads = [for (final p in table.preamble) p.lead];
    expect(leads, ['1. Đơn vị tham gia:', '2. Vận động viên:', '3. Nội dung thi đấu:', '4. Lệ phí:', '5. Tổng sắp huy chương:']);
    expect(table.preamble[0].text, startsWith('${o.units.length} đơn vị'));
    expect(table.preamble[1].text, startsWith('${o.athletes} vận động viên (${o.men} nam, ${o.women} nữ)'));
    expect(table.preamble[3].text, startsWith('Tổng phải thu '));
    expect(table.rows.length, tally.rows.length);
    expect(table.totalRow, ['', 'Tổng cộng', tally.gold, tally.silver, tally.bronze, tally.total]);
    expect(table.portrait, isTrue);
  });

  test('without the right to see fees the report leaves them out', () async {
    final (state, _) = await _signedIn(FakeRepository.viewerEmail);
    final t = state.tournamentById('t1')!;
    expect(state.canSeeTournamentFees(t.id), isFalse);
    final leads = [for (final p in tournamentReportExport(state, t).preamble) p.lead];
    expect(leads, isNot(contains('4. Lệ phí:')));
    expect(leads.last, '4. Tổng sắp huy chương:');
  });

  test('one copy per unit, in the order and numbers of the units list, signed by the unit and the checking team', () async {
    final (state, _) = await _signedIn(FakeRepository.masterEmail);
    final t = state.tournamentById('t1')!;
    final order = tournamentUnitOrder(state, t);
    final names = [for (final (i, u) in order.indexed) '${i + 1}. ${state.unitName(t.id, u)}'];

    final athletes = tournamentExportByUnit(state, t);
    expect([for (final p in athletes.parts) p.sheetName], names);
    for (final (i, p) in athletes.parts.indexed) {
      expect(p.signers, kUnitCopySigners);
      expect(p.rows, isNotEmpty);
      expect([for (final c in p.columns) c.title], isNot(contains('Lệ phí (đ)')), reason: 'no fees for the checking team');
      expect(p.totalRow, isNull);
      expect(p.summary, isNot(contains('lệ phí')));
      expect(p.subtitle, contains(state.unitName(t.id, order[i])));
    }

    final weighed = weighInByUnit(state, t);
    expect(weighed.parts, isNotEmpty);
    for (final p in weighed.parts) {
      expect(p.signers, kUnitCopySigners);
      // its heading carries the unit's number in the units list
      expect(names, contains(p.sheetName));
      expect('${p.rows.first.single}', startsWith('${p.sheetName} ('));
    }
  });

  test('the per-unit weigh-in copies carry the verdicts marked on the web', () async {
    final (state, _) = await _signedIn(FakeRepository.masterEmail);
    final t = state.tournamentById('t1')!;
    await state.loadWeighIns(t.id!);
    final first = weighInByUnit(state, t).parts.first;
    final name = first.rows[1][1];
    final r = state.registrations.firstWhere((x) => x.tournamentId == t.id && x.fullName.trim() == name && categoryWeight(x.category).$1 != null);
    await state.setWeighIn(r, WeighResult.over);
    final marked = weighInByUnit(state, t).parts.first;
    expect(marked.rows[1][6], 'Vượt cân');
    expect(marked.summary, contains('Kết quả cân trên web: 0 đạt, 1 vượt cân, 0 thiếu cân'));
  });
}

