import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/shell/app_shell.dart' show Sidebar;
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

// The federation's Trưởng CLB records (request of 2026-12-14): the kế toán types name, phone and
// papers; the person signs up with the same name and phone, and the record becomes the account's
// "Bản liên đoàn lưu".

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

FakeRepository _repo() {
  final repo = FakeRepository()..requireProfiles = true;
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  return repo;
}

void main() {
  testWidgets('the kế toán adds a record with papers; the sign-up links it as the account\'s copy', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canManageHeadInvites, isTrue);

    final linked = await state.saveHeadInvite(
      fullName: 'Phạm Thị Mẫu',
      phone: '0123 456 701',
      add: {ProfileFile.idFront: _file('truoc.jpg'), ProfileFile.decision: _file('qd.pdf')},
      note: '  Bản scan gốc  ',
    );
    expect(linked, isNull); // nobody has this name and phone yet
    final record = repo.headInviteList.single;
    expect(record.files.keys, unorderedEquals([ProfileFile.idFront, ProfileFile.decision]));
    expect(record.files.values, everyElement(startsWith('head-records/invites/')));
    expect(record.note, 'Bản scan gốc');
    expect(state.headInvites.single.id, record.id);

    // the same name and phone cannot wait twice
    await expectLater(
      state.saveHeadInvite(fullName: 'pham thi mau', phone: '+84 123 456 701'),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('chưa đăng ký'))),
    );
    // replacing a paper deletes the old file once saved; a refused save deletes the new one
    final oldFront = record.files[ProfileFile.idFront]!;
    await state.saveHeadInvite(
      existing: state.headInvites.single,
      fullName: 'Phạm Thị Mẫu',
      phone: '0123 456 701',
      keep: {ProfileFile.decision: record.files[ProfileFile.decision]!},
      add: {ProfileFile.idFront: _file('truoc-moi.jpg')},
    );
    expect(repo.removedDocumentFiles, [oldFront]);
    expect(repo.headInviteList.single.note, isNull);
    await expectLater(
      state.saveHeadInvite(existing: state.headInvites.single, fullName: 'Phạm Thị Mẫu', phone: '12', add: {ProfileFile.idBack: _file('x.jpg')}),
      throwsA(isA<AppException>()),
    );
    expect(repo.removedDocumentFiles.last, repo.uploadedHeadInviteFiles.last);

    // The person signs up with name and phone: the record is the account's copy, papers included.
    await state.signOut();
    await state.registerCoach(
        username: 'pham.mau', password: FakeRepository.password, fullName: 'Pham Thi Mau', phone: '0123456701', headByName: true);
    final uid = 'u-${loginToEmail('pham.mau')}';
    expect(state.isClubless, isTrue);
    expect(repo.headInviteList.single.usedBy, uid);
    expect(repo.users[loginToEmail('pham.mau')]!.$3, 'Phạm Thị Mẫu');
    // a second sign-up with the same name and phone is refused
    await state.signOut();
    await expectLater(
      state.registerCoach(username: 'ke.khac', password: FakeRepository.password, fullName: 'Phạm Thị Mẫu', phone: '0123456701', headByName: true),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('đã được dùng'))),
    );

    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    final copy = state.headPaperCopies[uid]!;
    expect(copy.recordId, record.id);
    expect(copy.files, repo.headInviteList.single.files);

    // editing "Bản liên đoàn lưu" of that account writes into the record
    await state.saveHeadPaperCopy(uid, keep: {...copy.files}, add: {ProfileFile.application: _file('don.pdf')}, note: 'Đã đối chiếu');
    expect(repo.headInviteList.single.files.keys, contains(ProfileFile.application));
    expect(repo.headInviteList.single.note, 'Đã đối chiếu');
    expect(repo.headPaperCopyMap, isEmpty);

    // the panel lists it as registered, with the account and the button to its copy
    await _openAdminTab(tester, 'CLB & tài khoản');
    expect(find.text('Hồ sơ Trưởng CLB (0 chưa đăng ký)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('head-invite-show-used')));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey('head-invite:${record.id}'));
    expect(find.descendant(of: row, matching: find.text('Đã đăng ký')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('tài khoản: pham.mau')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.byKey(ValueKey('head-copy:$uid'))), findsOneWidget);
    expect(find.byKey(ValueKey('head-invite-edit:${record.id}')), findsNothing); // name and phone are the account's now
    expect(find.byKey(ValueKey('head-invite-delete:${record.id}')), findsNothing);

    // Removing the account ("Gỡ") frees the record, papers kept, for the right person to sign up.
    await repo.removeCoach(uid);
    expect(repo.headInviteList.single.used, isFalse);
    expect(repo.headInviteList.single.files.keys, contains(ProfileFile.application));
    expect((await repo.headSignupMatch('Phạm Thị Mẫu', '0123456701')).fullName, 'Phạm Thị Mẫu');
  });

  testWidgets('a record with the name and phone of an existing Trưởng CLB account is linked to it at once', (tester) async {
    final repo = _repo();
    repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    repo.signUpPhones[loginToEmail('truong.clb')] = '0912 345 678';
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openAdminTab(tester, 'CLB & tài khoản');

    await tester.tap(find.byKey(const ValueKey('head-invite-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('head-record-name')), 'le van truong');
    await tester.enterText(find.byKey(const ValueKey('head-record-phone')), '0912345678');
    await tester.tap(find.byKey(const ValueKey('head-record-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('gắn vào tài khoản Trưởng CLB "truong.clb"'), findsOneWidget);
    expect(repo.headInviteList.single.usedBy, 'u-${loginToEmail('truong.clb')}');
    expect(state.headPaperCopies['u-${loginToEmail('truong.clb')}']?.recordId, repo.headInviteList.single.id);
  });

  testWidgets('a free record without a phone is flagged; the chủ tịch only views the records', (tester) async {
    final repo = _repo();
    repo.headInviteList
      ..add(const HeadInvite(id: 'i-old', fullName: 'Người Không Số', code: 'TROLDCODE'))
      ..add(const HeadInvite(id: 'i-ok', fullName: 'Người Có Số', phone: '0123 456 702', files: {ProfileFile.idBack: 'head-records/invites/sau.jpg'}));
    final state = await _pump(tester, repo);
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openAdminTab(tester, 'CLB & tài khoản');
    expect(find.text('Hồ sơ Trưởng CLB (2 chưa đăng ký)'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('head-invite:i-old')), matching: find.text('Thiếu số điện thoại')),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('head-invite:i-ok')), matching: find.text('1/4 giấy tờ')), findsOneWidget);

    // deleting a free record deletes its papers too
    await state.deleteHeadInvite('i-ok');
    expect(repo.removedDocumentFiles, ['head-records/invites/sau.jpg']);

    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canViewHeadInvites, isTrue);
    expect(state.canManageHeadInvites, isFalse);
    await _openAdminTab(tester, 'CLB & tài khoản');
    expect(find.text('Hồ sơ Trưởng CLB (1 chưa đăng ký)'), findsOneWidget);
    expect(find.byKey(const ValueKey('head-invite-create')), findsNothing);
    expect(find.byKey(const ValueKey('head-invite-edit:i-old')), findsNothing);
    await expectLater(repo.saveHeadInvite(fullName: 'A B', phone: '0123456703'), throwsA(isA<AppException>()));
  });
}
