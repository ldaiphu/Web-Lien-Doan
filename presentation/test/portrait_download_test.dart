import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/portrait_export.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

Future<AppState> _members(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.athletes);
  await tester.pumpAndSettle();
  return state;
}

/// Every profile gets a portrait path: its club, then its id.
FakeRepository _repo({required MemberPosition position}) {
  final repo = FakeRepository()..positions[FakeRepository.coachEmail] = position;
  for (var i = 0; i < repo.athleteList.length; i++) {
    final a = repo.athleteList[i];
    repo.athleteList[i] = a.copyWith(portraitPath: '${a.clubId}/${a.id}.jpg');
  }
  return repo;
}

void main() {
  testWidgets('a Trưởng CLB downloads the portraits of its own club only', (tester) async {
    final repo = _repo(position: MemberPosition.clubHead);
    final state = await _members(tester, repo);
    expect(find.byKey(const ValueKey('portraits-download')), findsOneWidget);

    final own = repo.athleteList.where((a) => a.clubId == 'c1').toList();
    for (final a in own.skip(1)) {
      repo.athleteImages[a.portraitPath!] = Uint8List.fromList([1]);
    }
    final other = repo.athleteList.firstWhere((a) => a.clubId != 'c1');
    repo.athleteImages[other.portraitPath!] = Uint8List.fromList([2]);
    final (files, failed) = await memberPortraitFiles(state, [...own, other, own[1]]);
    expect(failed, 1, reason: 'the first one has no file');
    expect(files.length, own.length, reason: 'the same name twice gives two files; the other club gives none');
    expect(files.values.every((b) => b.single == 1), isTrue);
  });

  testWidgets('an HLV has no portrait download', (tester) async {
    await _members(tester, _repo(position: MemberPosition.coach));
    expect(find.byKey(const ValueKey('portraits-download')), findsNothing);
  });
}
