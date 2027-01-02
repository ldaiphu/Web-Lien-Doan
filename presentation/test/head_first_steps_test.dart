import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

PickedFile _file(String name) => PickedFile(Uint8List(4), name, 'image/jpeg');

Future<AppState> _newHead(WidgetTester tester, FakeRepository repo, Size size) async {
  repo
    ..requireProfiles = true
    ..users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null)
    ..headInviteList.add(HeadInvite(id: 'i1', fullName: 'Lê Thị Mẫu', phone: '0912345678', code: 'TRMOI2026'));
  final state = await _pump(tester, repo, size);
  await state.registerCoach(
      username: 'truong.moi', password: FakeRepository.password, fullName: 'Lê Thị Mẫu', phone: '0912345678', clubCode: 'TRMOI2026');
  await tester.pumpAndSettle();
  return state;
}

Future<void> _send(AppState state) => state.saveMyProfile(
      AccountProfile(
        userId: '',
        fullName: 'Lê Thị Mẫu',
        birthYear: 1980,
        phone: '0912345678',
        clubName: 'CLB Karate Mẫu',
        clubCommune: kLamDongCommunes.first,
      ),
      portrait: PickedImage(Uint8List(4), 'image/jpeg'),
      papers: {for (final f in ProfileFile.values) f: _file('${f.name}.jpg')},
    );

void main() {
  for (final size in const [Size(390, 844), Size(800, 1280), Size(1440, 1600)]) {
    testWidgets('a new Trưởng CLB sends the club with the profile; the office checks both at once (${size.width})', (tester) async {
      final repo = FakeRepository();
      final state = await _newHead(tester, repo, size);

      // the club is typed in with the papers, kept by "Lưu tạm"
      await _tap(tester, _key('profile-step:papers'));
      expect(find.textContaining('Cần điền: Tên câu lạc bộ'), findsOneWidget);
      await tester.enterText(find.widgetWithText(AppTextField, 'Tên câu lạc bộ *'), 'CLB Karate Mẫu');
      await tester.pumpAndSettle();
      expect(find.textContaining('Cần điền: Phường, xã nơi CLB tập'), findsOneWidget);
      await _tap(tester, _key('profile-keep'));
      expect(state.myProfileDraft!.profile.clubName, 'CLB Karate Mẫu');
      expect(tester.takeException(), isNull);

      await _send(state);
      await tester.pumpAndSettle();
      expect(state.myProfile!.status, ProfileStatus.pending);
      expect(state.headClubs.single.clubName, 'CLB Karate Mẫu');
      expect(state.headClubs.single.decisionPath, state.myProfile!.files[ProfileFile.decision]);
      expect(find.text('Liên đoàn xác thực câu lạc bộ cùng với hồ sơ.'), findsOneWidget);

      // the office: one card, one button for both, then the message to send
      await state.signIn('ketoan', FakeRepository.password);
      await tester.pumpAndSettle();
      state.go(AppPage.admin);
      state.pickAdminTab('Xác thực Trưởng CLB');
      await tester.pumpAndSettle();
      expect(state.clubsToReview, isEmpty);
      expect(_key('admin-todo:head-clubs'), findsNothing);
      expect(find.text('Câu lạc bộ khai báo: CLB Karate Mẫu'), findsOneWidget);
      await _tap(tester, _key('profile-approve:u-${loginToEmail('truong.moi')}'));
      expect(find.text('Xác thực hồ sơ và câu lạc bộ'), findsOneWidget);
      await _tap(tester, find.descendant(of: find.byType(AppDialog), matching: find.widgetWithText(AppButton, 'Xác thực')));
      expect(repo.profiles['u-${loginToEmail('truong.moi')}']!.status, ProfileStatus.approved);
      expect(repo.clubList.any((c) => c.name == 'CLB Karate Mẫu'), isTrue);
      expect(_key('head-message-dialog'), findsOneWidget);
      expect(find.textContaining('CLB Karate Mẫu đã được xác thực'), findsOneWidget);
      expect(_key('head-message-zalo'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.widgetWithText(AppOutlineButton, 'Đóng'));

      await state.signIn('truong.moi', FakeRepository.password);
      await tester.pumpAndSettle();
      expect(state.profileGate, isFalse);
      expect(state.session.club?.clubName, 'CLB Karate Mẫu');
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 1600)]) {
    testWidgets('lost papers are reported instead of sent (${size.width})', (tester) async {
      final repo = FakeRepository();
      final state = await _newHead(tester, repo, size);
      await _tap(tester, _key('profile-step:papers'));
      expect(_key('paper-lost:idFront'), findsNothing); // the CCCD is always sent
      await _tap(tester, _key('paper-lost:application'));
      await _tap(tester, _key('paper-lost:decision'));
      expect(find.text('Đã báo thất lạc'), findsNWidgets(2));
      await _tap(tester, find.widgetWithText(AppOutlineButton, 'Tôi có giấy này').first);
      expect(_key('paper-lost:application'), findsOneWidget);
      await _tap(tester, _key('paper-lost:application'));
      expect(find.textContaining('Cần điền: Tên câu lạc bộ, Phường, xã nơi CLB tập, CCCD mặt trước, CCCD mặt sau'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, _key('profile-keep'));
      expect(state.myProfileDraft!.profile.lostPapers, {ProfileFile.application, ProfileFile.decision});

      AccountProfile profile(Set<ProfileFile> lost) => AccountProfile(
            userId: '',
            fullName: 'Lê Thị Mẫu',
            birthYear: 1980,
            phone: '0912345678',
            clubName: 'CLB Karate Mẫu',
            clubCommune: kLamDongCommunes.first,
            lostPapers: lost,
          );
      final cards = {for (final f in ProfileFile.values) if (f.imageOnly) f: _file('${f.name}.jpg')};
      final portrait = PickedImage(Uint8List(4), 'image/jpeg');
      // nothing said about the decision: refused
      await expectLater(state.saveMyProfile(profile({ProfileFile.application}), portrait: portrait, papers: cards), throwsA(isA<AppException>()));
      await state.saveMyProfile(profile({ProfileFile.application, ProfileFile.decision}), portrait: portrait, papers: cards);
      await tester.pumpAndSettle();
      expect(state.headClubs.single.decisionPath, isNull);
      expect(find.text('Quyết định thành lập: báo thất lạc'), findsOneWidget);

      // the office is told, and may still approve both
      await state.signIn('ketoan', FakeRepository.password);
      await tester.pumpAndSettle();
      state.go(AppPage.admin);
      state.pickAdminTab('Xác thực Trưởng CLB');
      await tester.pumpAndSettle();
      expect(find.textContaining('Trưởng CLB báo thất lạc: Đơn thành lập CLB, Quyết định thành lập CLB'), findsOneWidget);
      await _tap(tester, _key('profile-approve:u-${loginToEmail('truong.moi')}'));
      expect(find.textContaining('báo thất lạc quyết định thành lập'), findsOneWidget);
      await _tap(tester, find.descendant(of: find.byType(AppDialog), matching: find.widgetWithText(AppButton, 'Xác thực')));
      expect(repo.clubList.any((c) => c.name == 'CLB Karate Mẫu'), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a waiting Trưởng CLB sees the review without reloading the page', (tester) async {
    final repo = FakeRepository();
    final state = await _newHead(tester, repo, const Size(390, 844));
    await _send(state);
    await tester.pumpAndSettle();
    final id = 'u-${loginToEmail('truong.moi')}';
    repo.profiles[id] = repo.profiles[id]!.reviewed(ProfileStatus.rejected, note: 'ảnh CCCD bị mờ', at: DateTime.now());
    await state.checkNews();
    await tester.pumpAndSettle();
    expect(find.textContaining('ảnh CCCD bị mờ'), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1440, 1200)]) {
    testWidgets('members one after the other, and what profiles lack (${size.width})', (tester) async {
      final repo = FakeRepository();
      final state = await _pump(tester, repo, size);
      await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
      state.go(AppPage.athletes);
      await tester.pumpAndSettle();
      final before = repo.athleteList.length;
      await _tap(tester, find.widgetWithText(AppButton, 'Thêm hồ sơ'));
      expect(find.text('Cần điền: Họ và tên, Năm sinh, Giới tính'), findsOneWidget);

      Future<void> fill(String name) async {
        await tester.enterText(find.widgetWithText(AppTextField, 'Họ và tên *'), name);
        await tester.enterText(find.widgetWithText(AppTextField, 'Năm sinh *'), '2014');
      }

      await fill('Võ Sinh Một');
      // the gender is asked for before saving
      await _tap(tester, _key('athlete-save-next'));
      expect(find.text('Chọn giới tính.'), findsOneWidget);
      expect(repo.athleteList, hasLength(before));
      await _tap(tester, find.widgetWithText(AppDropdown<String>, 'Giới tính *'));
      await _tap(tester, find.text('Nữ').last);
      expect(find.text('Đã đủ phần bắt buộc'), findsOneWidget);
      await _tap(tester, _key('athlete-save-next'));
      expect(repo.athleteList, hasLength(before + 1));
      expect(find.textContaining('Đã lưu Võ Sinh Một'), findsOneWidget);
      expect(find.text('Cần điền: Họ và tên, Năm sinh, Giới tính'), findsOneWidget); // an empty form again

      // the same person again is told first
      await fill('vo sinh mot');
      await _tap(tester, find.widgetWithText(AppDropdown<String>, 'Giới tính *'));
      await _tap(tester, find.text('Nữ').last);
      await _tap(tester, find.widgetWithText(AppButton, 'Lưu hồ sơ'));
      expect(find.textContaining('Câu lạc bộ đã có hồ sơ'), findsOneWidget);
      expect(repo.athleteList, hasLength(before + 1));
      await _tap(tester, find.widgetWithText(AppOutlineButton, 'Hủy'));
      expect(tester.takeException(), isNull);

      // "Hồ sơ cần bổ sung" lists only those without a portrait
      final lacking = state.visibleAthletes.where((a) => a.portraitPath == null).length;
      await _tap(tester, _key('athletes-gap:portrait'));
      expect(find.text('$lacking / ${state.visibleAthletes.length} hồ sơ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
