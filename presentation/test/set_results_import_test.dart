import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/admin/set_results_import.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;

const _kataBoys = 'Kata cá nhân nam từ 11-15 tuổi';
const _kataTeam = 'Kata đồng đội nam từ 11-15 tuổi';

String _csv(List<List<String>> rows) => [
      '"event";"category";"team";"place";"place_real";"person";"birth";"club";"team_name"',
      for (final r in rows) r.map((f) => '"$f"').join(';'),
    ].join('\r\n');

Future<AppState> _open(WidgetTester tester, List<List<String>> rows) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  SetResultsImportDialog.debugPick = () async => PickedFile(
        utf8.encode(_csv(rows)),
        'ket-qua-SET.csv',
        'text/csv',
      );
  addTearDown(() => SetResultsImportDialog.debugPick = null);

  state.go(AppPage.admin);
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Kết quả & trao huy chương').first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('results-import-set')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('set-results-dialog')), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('set-results-pick')));
  await tester.pumpAndSettle();
  return state;
}

const _event = 'Giải mẫu';

void main() {
  testWidgets('SET medals are matched to the registrations, previewed, and saved as the results', (tester) async {
    // SET: gold and silver the other way round from the site, the same bronzes, a team gold the
    // site already has, and one person the site does not know
    final state = await _open(tester, [
      [_event, _kataBoys, '', '1', '1', 'Bùi_Văn Tám', '2012-01-01', 'Karate Center(Karate Center)', ''],
      [_event, _kataBoys, '', '2', '2', 'Nguyễn_Văn Một', '2012-01-01', 'Quang Trung Karate(Quang Trung Karate)', ''],
      [_event, _kataBoys, '', '3', '3', 'Lý_Văn_Mười Hai', '2012-01-01', 'CLB Karate Mẫu Ba(CLB Karate Mẫu Ba)', ''],
      [_event, _kataBoys, '', '3', '4', 'Hồ_Văn_Mười Ba', '2012-01-01', 'CLB Karate Mẫu Ba(CLB Karate Mẫu Ba)', ''],
      [_event, _kataTeam, 't', '1', '0', '', '', 'Karate Center(Karate Center)', 'Karate Center - Đội 1 - $_kataTeam(Bùi_Văn, Hoàng_Văn, Mai_Văn)'],
      [_event, _kataTeam, 't', '4', '0', '', '', 'Võ đường lạ(Võ đường lạ)', 'Võ đường lạ - Đội 1(X)'],
    ]);

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('set-results-summary'))).data,
      '5 huy chương khớp với danh sách đăng ký: 0 mới, 2 khác với kết quả đang có, 3 giống. '
      '1 huy chương không nhập được (bên dưới).',
    );
    expect(find.byKey(const ValueKey('set-results-match:$_kataBoys:4')), findsOneWidget);
    expect(find.byKey(const ValueKey('set-results-problem:0')), findsOneWidget);
    expect(find.text('Nhập 2 kết quả'), findsOneWidget);

    // keeping the site's results leaves nothing to do
    await tester.tap(find.byKey(const ValueKey('set-results-replace')));
    await tester.pumpAndSettle();
    expect(find.text('Nhập 0 kết quả'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-results-replace')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('set-results-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('set-results-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('set-results-done')), findsOneWidget);
    final kata = {for (final r in state.resultsOf('t1')) if (r.category == _kataBoys) r.place: r.fullName};
    expect(kata, {1: 'Bùi Văn Tám', 2: 'Nguyễn Văn Một', 3: 'Lý Văn Mười Hai', 4: 'Hồ Văn Mười Ba'});
  });

  testWidgets('a person SET moves to another place leaves no second result behind', (tester) async {
    final state = await _open(tester, [
      [_event, _kataBoys, '', '1', '1', 'Bùi_Văn Tám', '2012-01-01', 'Karate Center(Karate Center)', ''],
    ]);
    expect(find.byKey(const ValueKey('set-results-stale')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-results-save')));
    await tester.pumpAndSettle();
    final kata = {for (final r in state.resultsOf('t1')) if (r.category == _kataBoys) r.place: r.fullName};
    expect(kata, {1: 'Bùi Văn Tám', 3: 'Lý Văn Mười Hai', 4: 'Hồ Văn Mười Ba'});
  });

  test('the downloadable tool is SET\'s cmd line followed by Java that only reads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final text = await rootBundle.loadString(kSetResultsToolAsset);
    expect(text.split('\n').first, startsWith('#! 2>nul & cls & "%~dp0jre\\bin\\java.exe" --source 17'));
    expect(text, contains('ACCESS_MODE_DATA=r'));
    expect(text, isNot(matches(RegExp(r'\b(INSERT|UPDATE|DELETE|DROP)\b'))));
    expect(RegExp(r'[^\x00-\x7F]').hasMatch(text), isFalse); // javac reads it in the machine's code page
  });
}
