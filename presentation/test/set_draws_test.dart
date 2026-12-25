import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/admin/set_draws_dialog.dart';
import 'package:presentation/utils/files_stub.dart' show debugPickFile;
import 'package:presentation/utils/pdf_draws.dart';

// Made-up categories; the "PDF" is a stand-in, read through fake functions.
const _kata = 'Kata cá nhân nam';
const _k35 = 'Kumite cá nhân nam 35kg';
const _k40 = 'Kumite cá nhân nam 40kg';

DrawPageText _page(String title) =>
    DrawPageText(width: 1010, height: 710, items: [(text: title, x: 30, y: 685, size: 15), (text: 'Tatami', x: 855, y: 681, size: 7)]);

void main() {
  testWidgets('SET\'s draws go to their mats in the schedule\'s order, and unknown pages can be assigned', (tester) async {
    final t = Tournament(id: 't1', name: 'Giải mẫu', startDate: DateTime(2027, 1, 1), days: 1, categories: const [_kata, _k35, _k40]);
    const timeline = [
      [
        ScheduledCategory(category: _k35, mat: 1, entries: 8, bouts: 11, start: 480, end: 530),
        ScheduledCategory(category: _kata, mat: 1, entries: 8, bouts: 11, start: 535, end: 580),
      ],
      [ScheduledCategory(category: _k40, mat: 2, entries: 9, bouts: 12, start: 480, end: 540)],
    ];
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picked = <List<DrawPagePick>>[];
    debugPickFile = () async => PickedFile(Uint8List.fromList([1]), 'giai_draws.pdf', 'application/pdf');
    addTearDown(() => debugPickFile = null);
    await tester.pumpWidget(MaterialApp(

      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showSetDrawsDialog(
            context,
            t,
            timeline,
            // SET's order is by name; the last page is a category the web does not know
            readPages: (_) async => [_page('KATA CÁ NHÂN NAM'), _page(_k35), _page(_k40), _page('Kumite cá nhân nam hạng cân nặng')],
            pickPages: (_, pages) async {
              picked.add(pages);
              return Uint8List(0);
            },
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('set-draws-pick')));
    await tester.pumpAndSettle();
    expect(find.text('4 trang · 3 trang đã xếp vào thảm · 1 trang chưa khớp'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-draws-row:1')), findsOneWidget);
    expect(find.byKey(const ValueKey('set-draws-row:2')), findsOneWidget);
    expect(find.byKey(const ValueKey('set-draws-assign:3')), findsOneWidget);
    expect(find.byKey(const ValueKey('set-draws-missing')), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('set-draws-mat:1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('set-draws-mat:1')));
    await tester.pumpAndSettle();
    // mat 1: 35kg first (its page 2), then kata (page 1), numbered and timed
    expect([for (final p in picked.single) (p.page, p.box, p.note)], [(1, '1', '#1  08:00'), (0, '1', '#2  08:55')]);

    await tester.ensureVisible(find.byKey(const ValueKey('set-draws-zip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('set-draws-zip')));
    await tester.pumpAndSettle();
    expect(picked.length, 3, reason: 'one PDF per mat in the ZIP');
    expect(picked.last.single.page, 2);
  });
}
