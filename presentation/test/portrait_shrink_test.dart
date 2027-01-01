import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

/// A photo-like JPEG (noise, so it stays heavy) of the given size.
Uint8List _photo(int w, int h) {
  final p = img.Image(width: w, height: h);
  var seed = 7;
  for (final px in p) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    px
      ..r = seed & 0xff
      ..g = (seed >> 8) & 0xff
      ..b = (seed >> 16) & 0xff;
  }
  return img.encodeJpg(p, quality: 95);
}

void main() {
  testWidgets('a master makes the heavy member portraits lighter and leaves the light ones', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    final heavy = repo.athleteList.firstWhere((a) => a.clubId == 'c1');
    final light = repo.athleteList.firstWhere((a) => a.id != heavy.id);
    final heavyBytes = _photo(1500, 2000);
    final lightBytes = _photo(150, 200);
    repo
      ..athleteImages['c1/heavy.jpg'] = heavyBytes
      ..athleteImages['c1/light.jpg'] = lightBytes;
    for (final (a, path) in [(heavy, 'c1/heavy.jpg'), (light, 'c1/light.jpg')]) {
      final i = repo.athleteList.indexOf(a);
      repo.athleteList[i] = a.copyWith(portraitPath: path);
    }
    // the others have no portrait
    for (var i = 0; i < repo.athleteList.length; i++) {
      final a = repo.athleteList[i];
      if (a.id != heavy.id && a.id != light.id) repo.athleteList[i] = a.copyWith(clearPortrait: true);
    }

    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:Giao diện & Zalo')));
    await tester.pumpAndSettle();
    expect(find.textContaining('(2 ảnh)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('portrait-shrink-run')));
    await tester.tap(find.byKey(const ValueKey('portrait-shrink-run')));
    await tester.pumpAndSettle();
    expect(find.text('Thu nhỏ ảnh chân dung?'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Bắt đầu'));
      for (var i = 0; i < 100 && repo.athleteList.firstWhere((a) => a.id == heavy.id).portraitPath == 'c1/heavy.jpg'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    final newPath = repo.athleteList.firstWhere((a) => a.id == heavy.id).portraitPath!;
    expect(newPath, isNot('c1/heavy.jpg'));
    final fitted = img.decodeImage(repo.athleteImages[newPath]!)!;
    expect((fitted.width, fitted.height), (1200, 1600));
    expect(repo.athleteImages[newPath]!.length, lessThan(heavyBytes.length));
    expect(repo.athleteList.firstWhere((a) => a.id == light.id).portraitPath, 'c1/light.jpg');
    expect(repo.athleteImages['c1/heavy.jpg'], heavyBytes, reason: 'the old file stays for cards made from it');
    expect(find.textContaining('Đã xem 2/2 ảnh, thu nhỏ 1 ảnh'), findsOneWidget);
    expect(find.textContaining('1 ảnh đã nhẹ sẵn'), findsOneWidget);
  });
}
