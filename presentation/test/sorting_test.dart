import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';

import 'fake_repository.dart';
import 'sorting_demo.dart';

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('members and exam candidates by belt or birth year (${width.toInt()} px)', (tester) async {
      tester.view.physicalSize = Size(width, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(sortingDemo());
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      state.go(AppPage.athletes);
      await tester.pumpAndSettle();

      /// The names on the page, in reading order.
      List<String> shown(List<String> names) {
        final at = {for (final n in names) n: tester.getTopLeft(find.text(n).first)};
        return [...names]..sort((a, b) {
            final y = at[a]!.dy.compareTo(at[b]!.dy);
            return y != 0 ? y : at[a]!.dx.compareTo(at[b]!.dx);
          });
      }

      Future<void> pick(String key, PersonSort sort) async {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(sort.label).last);
        await tester.pumpAndSettle();
      }

      const own = ['Đỗ Hải Yến', 'Trịnh Văn Khoa', 'Mai Thu Hà', 'Lý Minh Quân', 'Tô Ngọc Ánh'];
      expect(shown(own), ['Lý Minh Quân', 'Mai Thu Hà', 'Trịnh Văn Khoa', 'Tô Ngọc Ánh', 'Đỗ Hải Yến']);
      await pick('athletes-sort', PersonSort.oldest);
      expect(shown(own), ['Mai Thu Hà', 'Lý Minh Quân', 'Tô Ngọc Ánh', 'Trịnh Văn Khoa', 'Đỗ Hải Yến']);

      // the exam: one club after the other, Karate Center (invited) first by name
      state.openExam('e2');
      await tester.pumpAndSettle();
      const all = [...own, 'Phan Thị Mai', 'Bùi Đức Long'];
      expect(shown(all), ['Phan Thị Mai', 'Bùi Đức Long', 'Tô Ngọc Ánh', 'Đỗ Hải Yến', 'Mai Thu Hà', 'Trịnh Văn Khoa', 'Lý Minh Quân']);
      await pick('exam-sort', PersonSort.youngest);
      expect(shown(all), ['Phan Thị Mai', 'Bùi Đức Long', 'Đỗ Hải Yến', 'Trịnh Văn Khoa', 'Tô Ngọc Ánh', 'Lý Minh Quân', 'Mai Thu Hà']);
      expect(tester.takeException(), isNull);

      // the printed list of the exam follows the same order
      final sheet = examExport(state, state.examById('e2')!);
      expect([for (final r in sheet.rows) r[1]],
          ['Phan Thị Mai', 'Bùi Đức Long', 'Tô Ngọc Ánh', 'Đỗ Hải Yến', 'Mai Thu Hà', 'Trịnh Văn Khoa', 'Lý Minh Quân']);
    });
  }
}
