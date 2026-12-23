import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/admin/quick_categories_dialog.dart';

void main() {
  testWidgets('"Tạo nhanh nội dung" makes the ticked categories; ones the tournament has are left out', (tester) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<ImportedCategory>? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showQuickCategoriesDialog(
              context,
              categories: const ['Quyền nam nhóm 1'],
              ages: const {'Quyền nam nhóm 1': AgeGroup('Đến 10', maxAge: 10)},
              kinds: const {},
              genders: const {},
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    Finder key(String k) => find.byKey(ValueKey(k));

    await tester.enterText(key('quick-age:0'), 'đến 10');
    await tester.enterText(key('quick-weights:0:Nam'), '30, 35');
    await tester.pumpAndSettle();
    expect(find.text('Sẽ tạo 6 nội dung: 5 mới, 1 giải đã có. Bỏ chọn nội dung không tổ chức.'), findsOneWidget);
    expect(find.text('Giải đã có: Quyền nam nhóm 1'), findsOneWidget);

    // the next age group starts with the same ticks; an age it can't read holds the button back
    await tester.tap(key('quick-add-age'));
    await tester.pumpAndSettle();
    await tester.enterText(key('quick-age:1'), 'nhi đồng');
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa hiểu lứa tuổi này'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.descendant(of: key('quick-save'), matching: find.byType(FilledButton))).onPressed, isNull);
    await tester.enterText(key('quick-age:1'), '11-15');
    for (final k in ['quick-kind:1:kata:single:Nam', 'quick-kind:1:kata:single:Nữ', 'quick-kind:1:kumite:single:Nam', 'quick-kind:1:kumite:single:Nữ']) {
      await tester.tap(key(k));
    }
    await tester.tap(key('quick-kind:1:kumite:team:Nam'));
    await tester.pumpAndSettle();
    // a third group removed again leaves nothing behind
    await tester.tap(key('quick-add-age'));
    await tester.pumpAndSettle();
    await tester.tap(key('quick-remove:2'));
    await tester.pumpAndSettle();

    await tester.tap(key('quick:Kata cá nhân nữ đến 10 tuổi'));
    await tester.pumpAndSettle();
    await tester.tap(key('quick-save'));
    await tester.pumpAndSettle();
    expect([for (final c in result!) (c.name, c.kind)], [
      ('Kumite cá nhân nam đến 10 tuổi 30kg', CategoryKind.individual),
      ('Kumite cá nhân nam đến 10 tuổi 35kg', CategoryKind.individual),
      ('Kumite cá nhân nam đến 10 tuổi trên 35kg', CategoryKind.individual),
      ('Kumite cá nhân nữ đến 10 tuổi', CategoryKind.individual),
      ('Kumite đồng đội nam 11-15 tuổi', CategoryKind.team7),
    ]);
  });
}
