import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

/// Loses the connection once, at the second candidate saved.
class _DropsOnce extends FakeRepository {
  int _saves = 0;

  @override
  Future<void> saveBeltExamEntry(BeltExamEntry entry) async {
    if (++_saves == 2) throw const AppException('Mất kết nối.');
    await super.saveBeltExamEntry(entry);
  }
}

T _with<T extends FakeRepository>(T repo, {int entries = 0}) {
  // organized by the coach's club (c1), still waiting for the federation: the club changes its list
  repo.examList.add(BeltExam(id: 'own', name: 'Kỳ thi CLB', examDate: DateTime(2099, 3, 15), clubId: 'c1'));
  for (var i = 1; i <= entries; i++) {
    repo.entryList.add(BeltExamEntry(
      id: 'x$i',
      examId: 'own',
      clubId: 'c1',
      fullName: 'Thí Sinh ${i.toString().padLeft(2, '0')}',
      birthYear: 2012,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
    ));
  }
  return repo;
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, {Size size = const Size(1440, 2600)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  state.openExam('own');
  await tester.pumpAndSettle();
  return state;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => tester.widget<Text>(_k(key)).data!;

FakeRepository _repo({int entries = 0}) => _with(FakeRepository(), entries: entries);

void main() {
  for (final size in const [Size(1440, 2600), Size(390, 2600)]) {
    testWidgets('"Danh sách dự thi" shows ten candidates a page, with a search box (${size.width.toInt()} px)', (tester) async {
      await _pump(tester, _repo(entries: 12), size: size);
      expect(_text(tester, 'exam-entries-count'), '1–10 trong 12 thí sinh');
      expect(find.text('Thí Sinh 10'), findsOneWidget);
      expect(find.text('Thí Sinh 11'), findsNothing);

      await _tap(tester, _k('exam-entries-next'));
      expect(_text(tester, 'exam-entries-count'), '11–12 trong 12 thí sinh');
      expect(find.text('Thí Sinh 12'), findsOneWidget);
      expect(find.text('Thí Sinh 01'), findsNothing);

      // the search ignores accents and case, and starts on page 1
      await tester.enterText(_k('exam-entries-search'), 'thi sinh 07');
      await tester.pumpAndSettle();
      expect(_text(tester, 'exam-entries-count'), '1–1 trong 1 thí sinh tìm thấy');
      expect(find.text('Thí Sinh 07'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a short list has no search box nor page numbers', (tester) async {
    await _pump(tester, _repo(entries: 3));
    expect(find.text('Thí Sinh 03'), findsOneWidget);
    expect(_k('exam-entries-search'), findsNothing);
    expect(_k('exam-entries-count'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Chọn tất cả" ticks every member below black belt with a known belt, and unticks them again', (tester) async {
    final repo = _repo()
      ..athleteList.addAll(const [
        Athlete(id: 'b1', clubId: 'c1', fullName: 'Võ Sinh Nâu', birthYear: 2008, gender: 'Nam', beltRank: 'Đai nâu cấp 1'),
        Athlete(id: 'b2', clubId: 'c1', fullName: 'Võ Sinh Đen', birthYear: 2000, gender: 'Nam', beltRank: 'Huyền đai Nhất đẳng'),
        Athlete(id: 'b3', clubId: 'c1', fullName: 'Võ Sinh Nhị Đẳng', birthYear: 1995, gender: 'Nữ', beltRank: 'Huyền đai Nhị đẳng'),
      ]);
    await _pump(tester, repo, size: const Size(390, 2600));
    await _tap(tester, find.text('Chọn nhanh từ hồ sơ'));
    // a1 (blue belt) and b1 (brown belt) are picked; a2 has no belt; black belts are not listed at all
    expect(find.text('Võ Sinh Đen'), findsNothing);
    expect(find.text('Võ Sinh Nhị Đẳng'), findsNothing);
    expect(find.text('Chọn tất cả (2)'), findsOneWidget);
    expect(_text(tester, 'bulk-add-all-note'), contains('1 hồ sơ chưa ghi cấp đai'));

    await _tap(tester, _k('bulk-add-all'));
    expect(find.text('Thêm 2 thí sinh'), findsOneWidget);
    expect(find.text('Bỏ chọn tất cả'), findsOneWidget);
    await _tap(tester, _k('bulk-add-all'));
    expect(find.text('Thêm vào danh sách'), findsOneWidget);

    await _tap(tester, _k('bulk-add-all'));
    await _tap(tester, find.text('Thêm 2 thí sinh'));
    final added = {for (final e in repo.entryList) e.athleteId: e.targetBelt};
    expect(added, {'a1': 'Kiểm tra đai đỏ', 'b1': 'Kiểm tra đai nâu lần 2'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('after an error the dialog goes on with those not added yet', (tester) async {
    final repo = _with(_DropsOnce())
      ..athleteList.add(const Athlete(
          id: 'b1', clubId: 'c1', fullName: 'Võ Sinh Nâu', birthYear: 2008, gender: 'Nam', beltRank: 'Đai nâu cấp 1'));
    await _pump(tester, repo);
    await _tap(tester, find.text('Chọn nhanh từ hồ sơ'));
    await _tap(tester, _k('bulk-add-all'));
    await _tap(tester, find.text('Thêm 2 thí sinh'));
    expect(find.textContaining('Đã thêm 1 thí sinh. Mất kết nối.'), findsOneWidget);
    await _tap(tester, find.text('Thêm 1 thí sinh'));
    expect([for (final e in repo.entryList) e.athleteId]..sort(), ['a1', 'b1'], reason: 'nobody twice');
    expect(tester.takeException(), isNull);
  });
}
