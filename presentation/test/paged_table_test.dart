import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/widgets/paged_table.dart';

void main() {
  testWidgets('seven rows a page, page numbers, and a search that ignores accents and word order', (tester) async {
    Widget table(List<String> names) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PagedTable(
                id: 'x',
                searchHint: 'Tìm',
                unit: 'nội dung',
                columns: const ['Tên'],
                rows: [for (final n in names) (search: n, cells: () => [Text(n)])],
              ),
            ),
          ),
        );
    final names = [for (var i = 1; i <= 50; i++) 'Kumite nam số $i', 'Kata nữ đồng đội'];
    await tester.pumpWidget(table(names));
    Finder key(String k) => find.byKey(ValueKey(k));
    expect(find.textContaining('Kumite nam'), findsNWidgets(7));
    expect(find.text('1–7 trong 51 nội dung'), findsOneWidget);
    // 1 2 ... 8
    expect(key('x-page:2'), findsOneWidget);
    expect(key('x-page:3'), findsNothing);
    await tester.tap(key('x-page:8'));
    await tester.pump();
    expect(find.text('50–51 trong 51 nội dung'), findsOneWidget);
    expect(find.text('Kata nữ đồng đội'), findsOneWidget);
    await tester.tap(key('x-prev'));
    await tester.pump();
    expect(find.text('Kumite nam số 43'), findsOneWidget);

    // rows going away bring a page past the end back to the last one
    await tester.pumpWidget(table(names.take(8).toList()));
    expect(find.text('8–8 trong 8 nội dung'), findsOneWidget);
    await tester.pumpWidget(table(names));

    await tester.enterText(key('x-search'), 'doi nu');
    await tester.pump();
    expect(find.text('1–1 trong 1 nội dung tìm thấy'), findsOneWidget);
    expect(key('x-page:1'), findsNothing);
    // typed with combining marks
    await tester.enterText(key('x-search'), 'nu\u031B\u0303');
    await tester.pump();
    expect(find.text('Kata nữ đồng đội'), findsOneWidget);
    await tester.enterText(key('x-search'), 'judo');
    await tester.pump();
    expect(find.text('Không tìm thấy nội dung phù hợp.'), findsOneWidget);
  });
}
