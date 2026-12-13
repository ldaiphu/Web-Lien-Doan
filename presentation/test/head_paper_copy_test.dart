import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/shell/app_shell.dart' show Sidebar;
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

// "Bản liên đoàn lưu": the federation's own copy of a Trưởng CLB's papers, next to the ones the
// person sent with the profile.

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

Future<void> _openAdminTab(WidgetTester tester, String tab) async {
  await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Quản trị viên')));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text(tab)).first);
  await tester.pumpAndSettle();
}

PickedFile _file(String name) => PickedFile(Uint8List(4), name, name.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg');

/// A Trưởng CLB who sent a profile with its four papers; returns the account id.
Future<String> _headWithProfile(WidgetTester tester, FakeRepository repo, AppState state) async {
  final head = loginToEmail('truong.moi');
  repo.users[head] = (null, null, 'Lê Văn Trưởng');
  repo.positions[head] = MemberPosition.clubHead;
  await state.signIn('truong.moi', FakeRepository.password);
  await tester.pumpAndSettle();
  await state.saveMyProfile(
    const AccountProfile(userId: '', fullName: 'Lê Văn Trưởng', birthYear: 1978, phone: '0912345678'),
    papers: {
      ProfileFile.idFront: _file('truoc.jpg'),
      ProfileFile.idBack: _file('sau.jpg'),
      ProfileFile.application: _file('don.pdf'),
      ProfileFile.decision: _file('qd.pdf'),
    },
  );
  return 'u-$head';
}

void main() {
  testWidgets('the accountant keeps the federation copy next to the papers the Trưởng CLB sent', (tester) async {
    final repo = FakeRepository()..requireProfiles = true;
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final state = await _pump(tester, repo);
    final uid = await _headWithProfile(tester, repo, state);
    // club accounts never read the copies
    expect(state.headPaperCopies, isEmpty);
    await expectLater(repo.headPaperCopies(), throwsA(isA<AppException>()));

    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canEditHeadPaperCopies, isTrue);
    await _openAdminTab(tester, 'Xác thực Trưởng CLB');
    expect(find.text('Đối chiếu giấy tờ'), findsOneWidget);
    expect(find.byKey(const ValueKey('head-copy-pair:decision')), findsOneWidget);
    expect(find.text('Tải bản liên đoàn lưu'), findsOneWidget);

    await state.saveHeadPaperCopy(uid, keep: const {}, add: {
      ProfileFile.idFront: _file('cccd-truoc.jpg'),
      ProfileFile.decision: _file('qd-goc.pdf'),
    }, note: '  Khớp bản gốc  ');
    await tester.pumpAndSettle();
    final copy = repo.headPaperCopyMap[uid]!;
    expect(copy.files.keys, unorderedEquals([ProfileFile.idFront, ProfileFile.decision]));
    expect(copy.files.values, everyElement(startsWith('head-records/heads/$uid/')));
    expect(copy.note, 'Khớp bản gốc');
    expect(find.text('Ghi chú đối chiếu: Khớp bản gốc'), findsOneWidget);

    // The dialog: removing a stored paper deletes its file once saved.
    final oldFront = copy.files[ProfileFile.idFront]!;
    await tester.tap(find.byKey(ValueKey('head-copy:$uid')));
    await tester.pumpAndSettle();
    expect(find.text('Bản liên đoàn lưu'), findsWidgets);
    final front = find.byKey(const ValueKey('head-copy-field:idFront'));
    await tester.ensureVisible(front);
    await tester.tap(find.descendant(of: front, matching: find.widgetWithText(AppOutlineButton, 'Gỡ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('head-copy-save')));
    await tester.pumpAndSettle();
    expect(repo.headPaperCopyMap[uid]!.files.keys, [ProfileFile.decision]);
    expect(repo.removedDocumentFiles, contains(oldFront));
    expect(find.text('Sửa bản liên đoàn lưu'), findsOneWidget);

    // Nothing left: the row goes.
    await state.saveHeadPaperCopy(uid, keep: const {}, note: '');
    expect(repo.headPaperCopyMap, isEmpty);
    expect(state.headPaperCopies, isEmpty);
  });

  testWidgets('the president views the federation copy but does not change it', (tester) async {
    final repo = FakeRepository()..requireProfiles = true;
    final state = await _pump(tester, repo);
    final uid = await _headWithProfile(tester, repo, state);
    repo.headPaperCopyMap[uid] = HeadPaperCopy(userId: uid, files: {ProfileFile.idBack: 'head-records/heads/$uid/sau.jpg'});

    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.headPaperCopies[uid]?.files[ProfileFile.idBack], 'head-records/heads/$uid/sau.jpg');
    expect(state.canEditHeadPaperCopies, isFalse);
    await _openAdminTab(tester, 'Xác thực Trưởng CLB');
    expect(find.text('Đối chiếu giấy tờ'), findsOneWidget);
    expect(find.byKey(ValueKey('head-copy:$uid')), findsNothing);
    await expectLater(repo.uploadHeadPaperCopyFile(uid, _file('x.jpg')), throwsA(isA<AppException>()));
  });

  test('copies read and write the columns of club_head_id_cards', () {
    final copy = HeadPaperCopy.fromJson({
      'user_id': 'u1',
      'id_front_path': 'head-records/heads/u1/a.jpg',
      'id_back_path': '',
      'application_path': null,
      'decision_path': 'head-records/heads/u1/b.pdf',
      'note': ' ',
      'updated_at': '2026-12-13T08:00:00Z',
    });
    expect(copy.files, {ProfileFile.idFront: 'head-records/heads/u1/a.jpg', ProfileFile.decision: 'head-records/heads/u1/b.pdf'});
    expect(copy.note, isNull);
    expect(copy.toJson(), {
      'user_id': 'u1',
      'id_front_path': 'head-records/heads/u1/a.jpg',
      'id_back_path': null,
      'application_path': null,
      'decision_path': 'head-records/heads/u1/b.pdf',
      'note': null,
    });
    expect(const HeadPaperCopy(userId: 'u1', note: ' ').isEmpty, isTrue);
    // the copies live in the documents bucket, like the profiles' papers
    expect(isProfileDocumentPath('head-records/heads/u1/a.jpg'), isTrue);
    expect(isProfileDocumentPath('heads/u1/old.jpg'), isFalse);
  });
}
