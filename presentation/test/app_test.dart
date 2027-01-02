import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/admin_content.dart' show StaffAdmin;
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/admin/tournament_admin.dart' show TournamentAccessDialog, TournamentFeesDialog;
import 'package:presentation/screen/athletes/athlete_dialogs.dart' show showAthleteDetail;
import 'package:presentation/screen/athletes/management_export.dart';
import 'package:presentation/screen/athletes/management_page.dart' show attendanceLook;
import 'package:presentation/screen/exams/exam_grading.dart' show sendGeneratedExamDecision;
import 'package:presentation/screen/home/home_page.dart' show ContactFederationButton;
import 'package:presentation/screen/home/post_widgets.dart';
import 'package:presentation/screen/overview/board_export.dart';
import 'package:presentation/screen/profile/own_profile.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/club_people_export.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/widgets/club_logo.dart';
import 'package:presentation/widgets/color_picker.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<AppState> _pump(WidgetTester tester, FakeRepository repo, {Size size = const Size(1440, 2400)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await tester.pumpAndSettle();
  return state;
}

/// Taps a sidebar link (wide layout).
Future<void> _openNav(WidgetTester tester, String label) async {
  await tester.pump(); // a sign-in just before changes the links (visitors have no "Quản trị viên")
  await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

/// Opens a tab of the registration panel on "Giải đấu": form, list, signed or loans.
Future<void> _regTab(WidgetTester tester, String tab) async {
  final key = find.byKey(ValueKey('reg-tab:$tab'));
  await tester.ensureVisible(key);
  await tester.tap(key);
  await tester.pumpAndSettle();
}

/// Opens one position of the board on "Tổng quan" (its button label, upper case).
Future<void> _openBoardGroup(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Opens a board member's profile dialog, first opening [group] when the list is closed.
Future<void> _openBoardMember(WidgetTester tester, String name, {String? group}) async {
  if (group != null && find.text(name).evaluate().isEmpty) await _openBoardGroup(tester, group);
  final row = find.byKey(ValueKey('board-member:$name'));
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == name), findsOneWidget);
  expect(find.byKey(ValueKey('board-profile:$name')), findsOneWidget);
}

/// Closes the dialog on top (its × button).
Future<void> _closeDialog(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Đóng').last);
  await tester.pumpAndSettle();
}

/// On "CLB & tài khoản" (admin page open): switches to the club accounts and picks [action] from
/// the "⋯" menu of the account [userId].
Future<void> _accountAction(WidgetTester tester, String userId, String action) async {
  await tester.tap(find.byKey(const ValueKey('clubs-view:accounts')));
  await tester.pumpAndSettle();
  final menu = find.byKey(ValueKey('account-menu:$userId'));
  await tester.ensureVisible(menu);
  await tester.pumpAndSettle();
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

/// The registration form's category chips, its last field.
Finder get _categoryField => find.byKey(const ValueKey('reg-categories'));

Iterable<FilterChip> _categoryChips(WidgetTester tester) =>
    tester.widgetList<FilterChip>(find.descendant(of: _categoryField, matching: find.byType(FilterChip)));

/// The categories the chip picker offers, by label.
List<String> _categoryChoices(WidgetTester tester) => [for (final c in _categoryChips(tester)) (c.label as Text).data!];

/// The ticked categories, by label.
List<String> _tickedCategories(WidgetTester tester) => [
      for (final c in _categoryChips(tester))
        if (c.selected) (c.label as Text).data!,
    ];

/// Ticks the category chip labelled [label]; one already ticked stays so.
Future<void> _tickCategory(WidgetTester tester, String label) async {
  final chip = find.descendant(of: _categoryField, matching: find.widgetWithText(FilterChip, label));
  if (tester.widget<FilterChip>(chip).selected) return;
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// The registration form's profile picker.
Finder get _profileField => find.byType(AppDropdown<String?>).last;

/// The labels a dropdown offers.
List<String> _itemsOf<T>(WidgetTester tester, Finder field) => [for (final e in tester.widget<AppDropdown<T>>(field).items) e.$2];

/// Opens a dropdown and picks [item].
Future<void> _pick(WidgetTester tester, Finder field, String item) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home page: federation name, news, upcoming events and every sidebar link', (tester) async {
    await _pump(tester, FakeRepository());
    expect(find.text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG'), findsWidgets);
    // no built-in slogan or photo: neither shows until masters set them
    expect(find.byKey(const ValueKey('home-slogan')), findsNothing);
    expect(find.byKey(const ValueKey('home-photos')), findsNothing);
    expect(find.text('Thông báo kỳ thi thăng đai quý I'), findsOneWidget);
    expect(find.text('Tập huấn trọng tài tháng 12'), findsOneWidget);
    // News filter: "Tin tức" heading, no "Thông báo" chip.
    final news = find.byType(NewsSection);
    expect(find.descendant(of: news, matching: find.text('Tin tức')), findsOneWidget);
    expect(find.descendant(of: news, matching: find.widgetWithText(ChoiceChip, 'Thông báo')), findsNothing);
    expect(find.descendant(of: news, matching: find.widgetWithText(ChoiceChip, 'Sự kiện')), findsOneWidget);
    expect(find.text('Lịch sắp tới'), findsOneWidget);
    expect(find.text('Kỳ thi thăng đai quý I/2099'), findsOneWidget);
    for (final label in ['Trang chủ', 'Tổng quan', 'Giải đấu', 'Thi thăng đai', 'Liên hệ', 'Hồ sơ thành viên', 'Văn bản']) {
      expect(find.descendant(of: find.byType(Sidebar), matching: find.text(label)), findsOneWidget);
    }
    // staff sign in from "Đăng nhập" or at /quan-tri; visitors don't get the link
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Quản trị viên')), findsNothing);
    // nor the floating "Liên hệ nhận mã Trưởng CLB" once signed in
    expect(find.byType(ContactFederationButton), findsOneWidget);
    await AppScope.read(tester.element(find.byType(Sidebar))).signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Quản trị viên')), findsOneWidget);
    expect(find.byType(ContactFederationButton), findsNothing);
  });

  testWidgets('overview shows public numbers without signing in', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Tổng quan');
    expect(find.text('Tổng hồ sơ'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // 3 athletes
  });

  testWidgets('profiles ask for a login; a coach sees only their club', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.text('Đăng nhập để tiếp tục'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), FakeRepository.coachEmail);
    await tester.enterText(fields.at(1), 'nope');
    await tester.tap(_button('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Tên đăng nhập / email hoặc mật khẩu không đúng.'), findsOneWidget);

    // "Quên mật khẩu?": username accounts get no email, so it first says who resets the password
    await tester.tap(find.text('Quên mật khẩu?'));
    await tester.pumpAndSettle();
    expect(find.text('Trưởng CLB, tài khoản giải đấu, cán bộ liên đoàn'), findsOneWidget);
    expect(find.text('HLV và trợ giảng'), findsOneWidget);
    expect(find.byKey(const ValueKey('forgot-zalo')), findsNothing); // no Zalo filled in yet
    expect(find.widgetWithText(AppOutlineButton, 'Gọi 0263 382 2222'), findsOneWidget);
    expect(find.text('Gửi liên kết'), findsOneWidget); // a real email was typed: the reset link stays
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
    await tester.pumpAndSettle();

    await tester.enterText(fields.at(1), FakeRepository.password);
    await tester.tap(_button('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    expect(find.text('Trần Thị Bình'), findsOneWidget);
    expect(find.text('Lê Văn Cường'), findsNothing); // other club
    expect(find.text('Thêm hồ sơ'), findsOneWidget);
  });

  testWidgets('search filters profiles ignoring diacritics', (tester) async {
    final state = await _pump(tester, FakeRepository());
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Hồ sơ thành viên');
    await tester.enterText(find.byType(TextFormField).first, 'binh');
    await tester.pumpAndSettle();
    expect(find.text('Trần Thị Bình'), findsOneWidget);
    expect(find.text('Nguyễn Văn An'), findsNothing);
  });

  testWidgets('a Trưởng CLB signs up with the name and phone in the federation\'s list and lands on the profile page',
      (tester) async {
    final repo = FakeRepository()..requireProfiles = true;
    repo.headInviteList
      ..add(HeadInvite(id: 'i1', fullName: 'Lê Thị Mới', phone: '0909123456', code: 'TRMOI2026'))
      ..add(HeadInvite(id: 'i0', fullName: 'Người Cũ', phone: '0909111222', code: 'TRCU2025', usedBy: 'u-x', usedAt: DateTime(2026)));
    final state = await _pump(tester, repo);
    await tester.tap(find.widgetWithText(AppButton, 'Đăng ký tài khoản').first);
    await tester.pumpAndSettle();
    expect(find.text('Đăng ký tài khoản Trưởng CLB'), findsOneWidget);
    expect(find.text('Chức vụ trong câu lạc bộ *'), findsNothing); // HLV and trợ giảng accounts come from the Trưởng CLB

    // Name and phone come first (request of 2026-12-14): no code, nothing else until they are found.
    final fields = find.descendant(of: find.byType(Dialog), matching: find.byType(TextFormField));
    expect(fields, findsNWidgets(2));
    expect(find.text('Tên tài khoản * (dùng để đăng nhập)'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('signup-check-head')));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập họ và tên Trưởng CLB.'), findsOneWidget);
    await tester.enterText(fields.at(0), 'Lê Thị Mới');
    await tester.enterText(fields.at(1), '0909 000 000');
    await tester.tap(_button('Kiểm tra'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không tìm thấy Trưởng CLB có họ tên và số điện thoại này'), findsOneWidget);
    // a record already used by an account
    await tester.enterText(fields.at(0), 'nguoi cu');
    await tester.enterText(fields.at(1), '0909111222');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Enter checks too
    await tester.pumpAndSettle();
    expect(find.textContaining('đã được dùng để tạo tài khoản Trưởng CLB'), findsOneWidget);
    expect(find.text('Tên tài khoản * (dùng để đăng nhập)'), findsNothing);

    // accents, letter case and the +84 form do not matter
    await tester.enterText(fields.at(0), ' le thi MOI ');
    await tester.enterText(fields.at(1), '+84 909 123 456');
    await tester.tap(_button('Kiểm tra'));
    await tester.pumpAndSettle();
    expect(repo.checkedHeads, [('Lê Thị Mới', '0909 000 000'), ('nguoi cu', '0909111222'), ('le thi MOI', '+84 909 123 456')]);
    expect(find.text('Có trong danh sách Trưởng CLB của liên đoàn'), findsOneWidget);
    expect(find.text('Lê Thị Mới'), findsOneWidget); // as the federation wrote it
    expect(find.text('Số điện thoại: +84 909 123 456'), findsOneWidget);

    // username, contact email, password, repeat: a login is suggested from the federation's spelling
    String typed(int i) => tester.widget<TextFormField>(fields.at(i)).controller!.text;
    expect(fields, findsNWidgets(4));
    expect(typed(0), 'le.thi.moi');
    expect(find.text('Gợi ý từ họ tên; bạn đổi được (chữ không dấu, số, dấu chấm).'), findsOneWidget);
    // making the account accepts the privacy policy, a tap away
    expect(find.textContaining('Khi bấm "Tạo tài khoản", bạn đồng ý với'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('privacy-policy-open')));
    await tester.tap(find.byKey(const ValueKey('privacy-policy-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('privacy-policy')), findsOneWidget);
    await tester.tap(_button('Đã hiểu'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), 'Có Dấu');
    await tester.pump();
    expect(find.text('Gợi ý từ họ tên; bạn đổi được (chữ không dấu, số, dấu chấm).'), findsNothing);
    await tester.enterText(fields.at(1), 'moi@example.com');
    await tester.enterText(fields.at(2), FakeRepository.password);
    await tester.enterText(fields.at(3), FakeRepository.password);
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tên tài khoản gồm 3–32 ký tự'), findsOneWidget);

    // "Sửa" goes back to name and phone; checking again keeps what was typed
    await tester.tap(find.byKey(const ValueKey('signup-change-head')));
    await tester.pumpAndSettle();
    expect(fields, findsNWidgets(2));
    expect([typed(0), typed(1)], [' le thi MOI ', '+84 909 123 456']);
    await tester.tap(_button('Kiểm tra'));
    await tester.pumpAndSettle();
    expect([typed(0), typed(2)], ['Có Dấu', FakeRepository.password]);

    await tester.enterText(fields.at(0), 'truong.moi');
    await tester.enterText(fields.at(3), 'khac-mat-khau');
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu nhập lại không khớp.'), findsOneWidget);

    await tester.enterText(fields.at(3), FakeRepository.password);
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(state.isClubless, isTrue);
    expect(state.profileGate, isTrue);
    expect(state.session.email, 'truong.moi@$kUsernameDomain');
    expect(repo.headInviteList.first.used, isTrue);
    expect(repo.headInviteList.first.usedEmail, 'truong.moi@$kUsernameDomain');
    expect(repo.users['truong.moi@$kUsernameDomain']!.$3, 'Lê Thị Mới'); // the federation's spelling
    expect(repo.contactEmails['truong.moi@$kUsernameDomain'], 'moi@example.com');

    // every page gives way to the profile page until a club is verified
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Hồ sơ của tôi')), findsOneWidget);
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Giải đấu')), findsNothing);
    expect(find.textContaining('Liên đoàn cần hồ sơ Trưởng CLB của bạn'), findsOneWidget);
    expect(find.byKey(const ValueKey('head-progress')), findsOneWidget);
    expect(find.text('Cần điền: Năm sinh'), findsOneWidget); // the required box names what is missing
    // The profile comes in steps (user review, suggestion 14); the papers are a step of their own.
    expect(find.byKey(const ValueKey('profile-step:papers')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-keep')), findsOneWidget);
    // the phone given at sign-up is already in the profile
    expect(find.widgetWithText(TextFormField, '+84 909 123 456'), findsOneWidget);
    // "Tiếp tục" checks the fields of the step first
    await tester.ensureVisible(_button('Tiếp tục'));
    await tester.tap(_button('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập năm sinh (VD: 1985).'), findsOneWidget);
    // the last step lists what is missing; "Gửi hồ sơ" goes back to the first gap
    await tester.tap(find.byKey(const ValueKey('profile-step:review')));
    await tester.pumpAndSettle();
    expect(find.text('Còn thiếu 8 mục'), findsOneWidget); // birth year, portrait, the club and its commune, the four papers
    await tester.ensureVisible(_button('Gửi hồ sơ'));
    await tester.tap(_button('Gửi hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Còn thiếu: Năm sinh, Ảnh chân dung (3×4), Tên câu lạc bộ, Phường, xã nơi CLB tập, CCCD mặt trước'), findsOneWidget);
    expect(find.text('Vui lòng nhập năm sinh (VD: 1985).'), findsOneWidget); // back on the first step
    await tester.tap(find.byKey(const ValueKey('profile-step:papers')));
    await tester.pumpAndSettle();
    expect(find.text('Giấy tờ gửi liên đoàn'), findsOneWidget);

    // The files come from the camera or the device: send them the way the form does.
    PickedFile file(String name) => PickedFile(Uint8List(4), name, 'image/jpeg');
    await state.saveMyProfile(
      const AccountProfile(userId: '', fullName: 'Lê Thị Mới', birthYear: 1980, phone: '0909123456'),
      portrait: PickedImage(Uint8List(4), 'image/jpeg'),
      papers: {for (final f in ProfileFile.values) f: file('${f.name}.jpg')},
    );
    await tester.pumpAndSettle();
    expect(state.myProfile?.status, ProfileStatus.pending);
    expect(repo.uploadedProfileFiles, hasLength(5));
    expect(find.textContaining('Hồ sơ đang chờ admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực'), findsOneWidget);
    expect(state.profileGate, isTrue); // still no club

    // Next time the account signs in with the username alone and comes back here.
    await state.signOut();
    await state.signIn('truong.moi', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubless, isTrue);
    expect(find.textContaining('Hồ sơ đang chờ admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực'), findsOneWidget);
  });

  testWidgets('"Lưu tạm" keeps the Trưởng CLB profile, files included, until it is sent', (tester) async {
    final repo = FakeRepository()..requireProfiles = true;
    repo.headInviteList.add(HeadInvite(id: 'i1', fullName: 'Lê Thị Mới', phone: '0909123456', code: 'TRMOI2026'));
    final state = await _pump(tester, repo);
    await state.registerCoach(
        username: 'truong.moi', password: FakeRepository.password, fullName: 'Lê Thị Mới', phone: '0909123456', clubCode: 'TRMOI2026');
    await tester.pumpAndSettle();
    expect(state.profileGate, isTrue);
    final id = 'u-${loginToEmail('truong.moi')}';

    // Only part of the first step, then "Lưu tạm": nothing is required and nothing is sent.
    // name, birth year, phone, ethnicity, …
    final fields = find.descendant(of: find.byType(OwnProfileForm), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(1), '1980');
    // the optional fields are folded until one is filled in
    await tester.tap(find.byKey(const ValueKey('profile-more')));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(3), 'Kinh');
    await tester.ensureVisible(find.byKey(const ValueKey('profile-keep')));
    await tester.tap(find.byKey(const ValueKey('profile-keep')));
    await tester.pumpAndSettle();
    expect(repo.profileDrafts[id]?.profile.birthYear, 1980);
    expect(repo.profileDrafts[id]?.profile.ethnicity, 'Kinh');
    expect(state.myProfile, isNull);
    expect(state.profileGate, isTrue);
    expect(find.textContaining('Đang điền tiếp bản lưu tạm lúc'), findsOneWidget);

    // Papers kept later go to the draft; one replaced since is deleted.
    PickedFile file(String name) => PickedFile(Uint8List(4), name, 'image/jpeg');
    await state.saveMyProfileDraft(state.myProfileDraft!.profile, papers: {ProfileFile.idFront: file('cccd-1.jpg')});
    final first = state.myProfileDraft!.profile.files[ProfileFile.idFront]!;
    await state.saveMyProfileDraft(state.myProfileDraft!.profile, papers: {ProfileFile.idFront: file('cccd-2.jpg')});
    final second = state.myProfileDraft!.profile.files[ProfileFile.idFront]!;
    expect(repo.removedDocumentFiles, [first]);

    // The next sign-in, on this device or another, goes on from the draft.
    await state.signOut();
    await tester.pumpAndSettle();
    await state.signIn('truong.moi', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.textContaining('Đang điền tiếp bản lưu tạm lúc'), findsOneWidget);
    expect(tester.widget<TextFormField>(fields.at(1)).controller!.text, '1980');
    await tester.tap(find.byKey(const ValueKey('profile-step:review')));
    await tester.pumpAndSettle();
    expect(find.text('Còn thiếu 6 mục'), findsOneWidget); // the portrait, the club and its commune, three papers

    // Sending it uses the draft's files and drops the draft.
    await state.saveMyProfile(
      state.myProfileDraft!.profile,
      portrait: PickedImage(Uint8List(4), 'image/jpeg'),
      papers: {for (final f in ProfileFile.values) if (f != ProfileFile.idFront) f: file('${f.name}.jpg')},
    );
    await tester.pumpAndSettle();
    expect(state.myProfile?.status, ProfileStatus.pending);
    expect(state.myProfile?.files[ProfileFile.idFront], second);
    expect(state.myProfile?.ethnicity, 'Kinh');
    expect(repo.profileDrafts, isEmpty);
    expect(state.myProfileDraft, isNull);
    expect(repo.removedDocumentFiles, [first]);

    // A draft of an edit leaves the profile sent as it is, and can be dropped.
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Sửa hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(3), 'Tày');
    await tester.ensureVisible(find.byKey(const ValueKey('profile-keep')));
    await tester.tap(find.byKey(const ValueKey('profile-keep')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
    await tester.pumpAndSettle();
    expect(state.myProfile?.ethnicity, 'Kinh');
    expect(find.textContaining('Bạn có bản sửa lưu tạm lúc'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-draft-open')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(fields.at(3)).controller!.text, 'Tày');
    await tester.tap(find.byKey(const ValueKey('profile-draft-discard')));
    await tester.pumpAndSettle();
    await tester.tap(_button('Bỏ bản lưu tạm'));
    await tester.pumpAndSettle();
    expect(repo.profileDrafts, isEmpty);
    expect(tester.widget<TextFormField>(fields.at(3)).controller!.text, 'Kinh');
    expect(repo.removedDocumentFiles, [first]); // the draft shared every file with the profile sent
  });

  testWidgets('"Sửa" in the registered list opens the form tab, and saving goes back to the list', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await state.saveRegistration(const Registration(
        tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'));
    await _openNav(tester, 'Giải đấu');
    // registrations open: the panel starts on the form
    expect(find.text('Đăng ký vận động viên'), findsOneWidget);
    await _regTab(tester, 'list');
    await tester.ensureVisible(find.widgetWithText(AppOutlineButton, 'Sửa'));
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Sửa'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách đã đăng ký'), findsNothing);
    expect(find.text('Sửa đăng ký'), findsNWidgets(2)); // the tab and the form's title
    await tester.ensureVisible(_button('Lưu thay đổi'));
    await tester.tap(_button('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách đã đăng ký'), findsOneWidget);
    expect(find.text('Đã lưu đăng ký vận động viên.'), findsOneWidget); // in the snackbar

    // "Hủy sửa" goes back to the list too
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Sửa').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(AppOutlineButton, 'Hủy sửa'));
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy sửa'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách đã đăng ký'), findsOneWidget);
    expect(find.text('Đăng ký'), findsWidgets);
  });

  testWidgets('tournaments are public; registration needs a login and locks after the deadline', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await _openNav(tester, 'Giải đấu');
    expect(find.text('Giải vô địch các CLB năm 2099'), findsOneWidget);
    expect(find.text('Quyết định số 25/QĐ-LĐ'), findsOneWidget);
    expect(find.text('Đã khóa đăng ký'), findsOneWidget);
    expect(find.text('Đăng nhập để tiếp tục'), findsOneWidget);

    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await state.saveRegistration(const Registration(
      tournamentId: 't1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
    ));
    await tester.pumpAndSettle();
    // the form, the people entered and the signed lists are tabs of one panel
    expect(find.byKey(const ValueKey('registration-tabs')), findsOneWidget);
    expect(find.text('Danh sách đã đăng ký'), findsNothing);
    expect(find.text('Đã đăng ký (1)'), findsOneWidget);
    await _regTab(tester, 'list');
    expect(find.text('Danh sách đã đăng ký'), findsOneWidget);
    // athletes and officials are two small tabs of the list
    expect(find.text('Vận động viên (1)'), findsOneWidget);
    expect(find.text('Cán bộ đơn vị (0)'), findsOneWidget);
    expect(find.text('Thẻ VĐV'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('registered-view:officials')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ VĐV'), findsNothing);
    expect(find.text('Chưa đăng ký cán bộ đơn vị.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('registered-view:athletes')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ VĐV'), findsOneWidget);
    expect(find.text('Danh sách có chữ ký HLV'), findsNothing);
    await _regTab(tester, 'signed');
    expect(find.text('Danh sách có chữ ký HLV'), findsOneWidget);
    expect(find.text('Thẻ VĐV'), findsNothing);

    await tester.tap(find.widgetWithText(AppOutlineButton, 'Xem danh sách'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trang đăng ký đã tự động khóa'), findsOneWidget);
    // Only the open tournament's card keeps its "Đăng ký" button; the locked form has no submit.
    expect(_button('Đăng ký'), findsOneWidget);
    expect(find.widgetWithIcon(AppButton, Icons.how_to_reg_outlined), findsNothing);
  });

  testWidgets('a coach builds the belt exam list from profiles', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    expect(find.text('Danh sách dự thi'), findsOneWidget);

    await tester.tap(find.text('Chọn nhanh từ hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Nguyễn Văn An'));
    await tester.pumpAndSettle();
    // "Thi lên" only offers the exam levels above the current one: from blue the red check comes
    // first, then red, brown 1, the second brown check and black belt.
    await tester.tap(find.text('Kiểm tra đai đỏ'));
    await tester.pumpAndSettle();
    expect(find.text('Thi lên: Đai nâu cấp 1'), findsWidgets);
    expect(find.text('Thi lên: Đai đen'), findsWidgets);
    expect(find.text('Thi lên: Đai vàng'), findsNothing);
    await tester.tap(find.text('Thi lên: Đai đỏ').last);
    await tester.pumpAndSettle();
    await tester.tap(_button('Thêm 1 thí sinh'));
    await tester.pumpAndSettle();

    expect(repo.entryList, hasLength(1));
    expect(repo.entryList.single.targetBelt, 'Đai đỏ');
    expect(repo.entryList.single.currentBelt, 'Đai xanh dương');
    expect(find.text('Chờ kết quả'), findsOneWidget);
    expect(find.text('Gửi đơn đã ký'), findsOneWidget);
  });

  testWidgets('federation login: master sees every admin tab, the general secretary only views', (tester) async {
    final state = await _pump(tester, FakeRepository());
    state.go(AppPage.admin); // the address /quan-tri: visitors have no link to it
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập liên đoàn'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), FakeRepository.masterEmail);
    await tester.enterText(fields.at(1), FakeRepository.password);
    await tester.tap(_button('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Admin Liên đoàn'), findsWidgets);
    for (final tab in [
      'CLB & tài khoản',
      'Ban chấp hành',
      'Giao diện & Zalo',
      'Giải đấu',
      'Thi thăng đai',
      'Tin tức',
      'Xuất dữ liệu',
      'Tài khoản quản trị',
    ]) {
      expect(find.text(tab), findsWidgets);
    }
    await tester.tap(find.byKey(const ValueKey('clubs-view:accounts')));
    await tester.pumpAndSettle();
    expect(find.text('Phạm Huấn Luyện'), findsOneWidget); // coach account list
    // News form: "Thông báo" is no longer offered; new posts start as "Sự kiện".
    final newsTab = find.descendant(of: find.byType(AdminPage), matching: find.text('Tin tức'));
    await tester.ensureVisible(newsTab);
    await tester.pumpAndSettle();
    await tester.tap(newsTab);
    await tester.pumpAndSettle();
    final category = tester.widget<AppDropdown<PostCategory>>(find.byType(AppDropdown<PostCategory>));
    expect(category.value, PostCategory.event);
    expect(category.items.map((e) => e.$1), PostCategory.choices);
    await tester.ensureVisible(find.text('Tài khoản quản trị'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tài khoản quản trị'));
    await tester.pumpAndSettle();
    expect(find.text(FakeRepository.viewerEmail), findsOneWidget);
    expect(find.text('Tổng thư ký'), findsWidgets);

    await state.signOut();
    await state.signIn(FakeRepository.viewerEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.text('Tin tức'), findsNothing);
    expect(find.text('Tài khoản quản trị'), findsNothing);
    expect(find.text('Giao diện & Zalo'), findsNothing);
    expect(find.text('Xuất dữ liệu'), findsOneWidget);

    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.text('Lê Văn Cường'), findsOneWidget); // staff sees every club
    expect(find.text('Thêm hồ sơ'), findsNothing);
    expect(find.text('Chỉ xem'), findsOneWidget);
  });

  testWidgets('phone width uses a drawer and a login button in the app bar', (tester) async {
    await _pump(tester, FakeRepository(), size: const Size(390, 844));
    expect(find.byType(Drawer), findsNothing);
    await tester.tap(find.byTooltip('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập để tiếp tục'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();
    expect(find.text('Tổng hồ sơ'), findsOneWidget);
  });

  testWidgets('contact page is public: office, club directory, area filter and search', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Liên hệ');
    expect(find.text('Nhà thi đấu tỉnh, Đà Lạt'), findsOneWidget);
    expect(find.text('Gọi văn phòng'), findsOneWidget);
    expect(find.text('Quang Trung Karate'), findsOneWidget);
    expect(find.text('Karate Center'), findsOneWidget);
    expect(find.text('CLB Đang Ẩn'), findsNothing);
    expect(find.text('0913 123 456'), findsOneWidget);
    expect(find.text('Phụ trách: HLV Phạm Huấn Luyện'), findsOneWidget);
    expect(find.text('Zalo'), findsOneWidget);
    expect(find.text('Chưa cập nhật số điện thoại'), findsOneWidget); // Karate Center
    expect(find.byTooltip('Cập nhật thông tin liên hệ'), findsNothing);
    expect(find.text('Sửa thông tin'), findsNothing);

    await tester.tap(find.text('Bảo Lộc (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Quang Trung Karate'), findsNothing);
    expect(find.text('Karate Center'), findsOneWidget);

    await tester.tap(find.text('Tất cả (2)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'quang trung');
    await tester.pumpAndSettle();
    expect(find.text('Quang Trung Karate'), findsOneWidget);
    expect(find.text('Karate Center'), findsNothing);
  });

  testWidgets('a coach updates only their own club contact; admin sees hidden clubs', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Liên hệ');
    expect(find.byTooltip('Cập nhật thông tin liên hệ'), findsOneWidget); // own club only

    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    expect(find.text('Hiện trong danh bạ công khai'), findsNothing); // admin only
    final fields = find.descendant(of: find.byType(AppDialog), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(2), 'abc');
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(find.text('Số điện thoại chưa đúng (8–12 chữ số).'), findsOneWidget);

    await tester.enterText(fields.at(2), '0987 654 321');
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    expect(repo.contactList.first.phone, '0987 654 321');
    expect(find.text('0987 654 321'), findsOneWidget);

    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.text('CLB Đang Ẩn'), findsOneWidget);
    expect(find.text('Đang ẩn khỏi danh bạ'), findsOneWidget);
    expect(find.byTooltip('Cập nhật thông tin liên hệ'), findsNWidgets(3));
    expect(find.text('Sửa thông tin'), findsOneWidget);
    expect(find.text('Xuất danh bạ:'), findsOneWidget);
  });

  testWidgets('a club sets its round logo: the card and the club bar show it, removing deletes the file', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Liên hệ');
    final own = repo.contactList.first;
    final path = 'club-logos/${own.id}/x.jpg'; // the fake upload's name
    Finder logoAt(String? p) => find.byWidgetPredicate((w) => w is ClubLogo && w.path == p);

    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    expect(find.text('Logo câu lạc bộ'), findsOneWidget);
    expect(find.text('Tải logo lên'), findsOneWidget);
    expect(find.text('Xóa logo'), findsNothing);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    // the dialog hands the round PNG to AppState (the picker itself needs a browser)
    await state.saveClubContact(own, logo: PickedImage(Uint8List(8), 'image/png'));
    await tester.pumpAndSettle();
    expect(repo.contactList.first.logoPath, path);
    expect(logoAt(path), findsOneWidget); // directory card
    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.descendant(of: find.byType(ClubBar), matching: logoAt(path)), findsOneWidget);

    // another club's logo is refused and the uploaded file is cleaned up
    final other = repo.contactList.firstWhere((c) => c.id != own.id);
    await expectLater(state.saveClubContact(other, logo: PickedImage(Uint8List(8), 'image/png')), throwsA(isA<AppException>()));
    expect(repo.contactList.firstWhere((c) => c.id == other.id).logoPath, isNull);
    expect(repo.removedPublicImages, ['club-logos/${other.id}/x.jpg']);

    // "Xóa logo" + save clears it and deletes the old file
    await _openNav(tester, 'Liên hệ');
    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    expect(find.text('Đổi logo'), findsOneWidget);
    await tester.tap(find.text('Xóa logo'));
    await tester.pumpAndSettle();
    expect(find.text('Tải logo lên'), findsOneWidget);
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(repo.contactList.first.logoPath, isNull);
    expect(repo.removedPublicImages, contains(path));
    expect(logoAt(null), findsWidgets); // initials again
  });

  testWidgets('a club puts a photo behind its contact card; a master colours the contact page', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Liên hệ');
    final own = repo.contactList.first;
    final path = 'club-backgrounds/${own.id}/x.jpg'; // the fake upload's name
    final photo = find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage && (w.image as NetworkImage).url.endsWith(path));

    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh nền thẻ liên hệ'), findsOneWidget);
    expect(find.text('Tải ảnh nền lên'), findsOneWidget);
    expect(find.text('Xóa ảnh nền'), findsNothing);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    // the dialog hands the picked photo to AppState (the picker itself needs a browser)
    await state.saveClubContact(own, background: PickedImage(Uint8List(8), 'image/jpeg'));
    await tester.pumpAndSettle();
    expect(repo.contactList.first.backgroundPath, path);
    expect(photo, findsOneWidget); // behind the directory card
    expect(repo.contactList.first.logoPath, own.logoPath); // the logo is untouched

    // another club's card is refused and the uploaded file is cleaned up
    final other = repo.contactList.firstWhere((c) => c.id != own.id);
    await expectLater(state.saveClubContact(other, background: PickedImage(Uint8List(8), 'image/jpeg')), throwsA(isA<AppException>()));
    expect(repo.removedPublicImages, ['club-backgrounds/${other.id}/x.jpg']);

    // "Xóa ảnh nền" + save clears it and deletes the file
    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa ảnh nền'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(repo.contactList.first.backgroundPath, isNull);
    expect(repo.removedPublicImages, contains(path));
    expect(photo, findsNothing);

    // only masters change the page colour
    await expectLater(state.saveFederationColor(FederationColor.contactPage, UIColor.boardBlack), throwsA(isA<AppException>()));
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final darkRed = UIColor.backgroundPresets[8];
    await state.saveFederationColor(FederationColor.contactPage, darkRed);
    await tester.pumpAndSettle();
    expect(repo.federation.contactBgColor, '#7A1712');
    await _openNav(tester, 'Liên hệ');
    final box = find.byWidgetPredicate((w) => w is ColoredBox && w.color == darkRed);
    expect(box, findsOneWidget);
    // dark background: the page title turns white
    expect(tester.widget<Text>(find.descendant(of: box, matching: find.text('Liên hệ')).first).style?.color, UIColor.onDark);
    await state.saveFederationColor(FederationColor.contactPage, null);
    await tester.pumpAndSettle();
    expect(repo.federation.contactBgColor, isNull);
    expect(state.contactPageColor, UIColor.page);
  });

  testWidgets('a master recolours the home band and the part below it with the "Đổi màu" buttons', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    expect(find.byType(FederationColorButton), findsNothing); // visitors see no buttons
    expect(find.byWidgetPredicate((w) => w is ColoredBox && w.color == UIColor.boardBlack), findsWidgets); // default band
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Trang chủ');
    expect(find.byType(FederationColorButton), findsNWidgets(2));
    expect(find.text('Đổi màu nền'), findsOneWidget);

    // the band: pick the light "rice paper" preset in the dialog and save
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đổi màu'));
    await tester.pumpAndSettle();
    expect(find.text('Màu dải đầu trang chủ'), findsOneWidget);
    final light = UIColor.backgroundPresets[1];
    await tester.tap(find.byTooltip(UIColor.toHex(light)));
    await tester.pumpAndSettle();
    await tester.tap(_button('Lưu màu'));
    await tester.pumpAndSettle();
    expect(repo.federation.homeBandColor, UIColor.toHex(light));
    expect(find.text('Màu dải đầu trang chủ'), findsNothing); // dialog closed
    final band = find.byWidgetPredicate((w) => w is ColoredBox && w.color == light);
    expect(band, findsOneWidget);
    // light band: the federation name turns dark
    expect(tester.widget<Text>(find.descendant(of: band, matching: find.text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG'))).style?.color, UIColor.boardBlack);

    // below the band: a dark colour turns the news title light
    final navy = UIColor.backgroundPresets[9];
    await state.saveFederationColor(FederationColor.homeBackground, navy);
    await tester.pumpAndSettle();
    expect(repo.federation.homeBgColor, '#14284B');
    expect(tester.widget<Text>(find.text('Tin tức')).style?.color, UIColor.onDark);
    expect(repo.federation.homeBandColor, UIColor.toHex(light)); // the other colour is kept

    // a bad code is refused
    await expectLater(repo.saveFederationColor(FederationColor.homeBand, 'red'), throwsA(isA<AppException>()));
    await state.saveFederationColor(FederationColor.homeBand, null);
    await tester.pumpAndSettle();
    expect(state.federationColor(FederationColor.homeBand), UIColor.boardBlack);
  });

  testWidgets('every page has its own background colour with a "Đổi màu nền" button for masters', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    expect(find.text('Đổi màu nền'), findsNothing); // clubs see no button
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');

    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đổi màu nền'));
    await tester.pumpAndSettle();
    expect(find.text('Màu nền trang Giải đấu'), findsOneWidget);
    final navy = UIColor.backgroundPresets[9];
    await tester.tap(find.byTooltip(UIColor.toHex(navy)));
    await tester.pumpAndSettle();
    await tester.tap(_button('Lưu màu'));
    await tester.pumpAndSettle();
    expect(repo.federation.colorOf(FederationColor.tournamentsPage), '#14284B');
    final page = find.byWidgetPredicate((w) => w is ColoredBox && w.color == navy);
    expect(page, findsOneWidget);
    // dark background: the page title turns white
    expect(tester.widget<Text>(find.descendant(of: page, matching: find.text('Giải đấu & đăng ký tham gia'))).style?.color, UIColor.onDark);

    // the other pages keep their own colour
    await _openNav(tester, 'Thi thăng đai');
    expect(find.byWidgetPredicate((w) => w is ColoredBox && w.color == navy), findsNothing);
    expect(find.text('Đổi màu nền'), findsOneWidget);
    await state.saveFederationColor(FederationColor.tournamentsPage, null);
    expect(repo.federation.colorOf(FederationColor.tournamentsPage), isNull);
  });

  testWidgets('a club picks its training weekdays and 24-hour times', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Liên hệ');
    await tester.tap(find.byTooltip('Cập nhật thông tin liên hệ'));
    await tester.pumpAndSettle();
    // c1 still has the free text typed before the picker
    expect(find.textContaining('Lịch đang ghi'), findsOneWidget);
    await tester.ensureVisible(find.text('Chọn lịch tập'));
    await tester.tap(find.text('Chọn lịch tập'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(find.text('Khung giờ: chọn ít nhất một thứ trong tuần.'), findsOneWidget);

    await tester.tap(find.text('Thứ 3'));
    await tester.tap(find.text('Thứ 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giờ bắt đầu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn')); // keeps the offered 17:30
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giờ kết thúc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn')); // 19:00
    await tester.pumpAndSettle();
    expect(find.text('17:30'), findsOneWidget);
    expect(find.text('19:00'), findsOneWidget);
    await tester.tap(_button('Lưu thông tin'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    final c1 = repo.contactList.first;
    expect(c1.scheduleSlots.single.days, [2, 4]);
    expect(c1.schedule, 'Thứ 3, 5 · 17:30–19:00');
    expect(find.text('Thứ 3, 5 · 17:30–19:00'), findsOneWidget); // directory card
  });

  testWidgets('exports contain only the requested club', (tester) async {
    final state = await _pump(tester, FakeRepository());
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final club = athletesExport(state, clubId: 'c1');
    expect(club.rows.map((r) => r[1]), ['Nguyễn Văn An', 'Trần Thị Bình']);
    expect(club.columns.map((c) => c.title), isNot(contains('Câu lạc bộ')));
    final all = athletesExport(state);
    expect(all.rows, hasLength(3));
    expect(all.columns.last.title, 'Câu lạc bộ');
    expect(exportFileName(['Danh sách võ sinh', 'Quang Trung Karate']), 'danh_sach_vo_sinh_quang_trung_karate');
    expect(all.toXlsx().length, greaterThan(1000));
  });

  testWidgets('club officials export: chosen positions only, by club then position', (tester) async {
    final repo = FakeRepository()
      ..athleteList.addAll(const [
        Athlete(id: 'o1', clubId: 'c1', fullName: 'Phạm Trưởng', birthYear: 1980, position: MemberPosition.clubHead),
        Athlete(id: 'o2', clubId: 'c1', fullName: 'Đỗ Huấn Luyện', birthYear: 1990, position: MemberPosition.coach),
        Athlete(id: 'o3', clubId: 'c2', fullName: 'Võ Trợ Giảng', birthYear: 2000, position: MemberPosition.assistant),
        Athlete(id: 'o4', clubId: 'c2', fullName: 'Hồ Thư Ký', birthYear: 1995, position: MemberPosition.other, positionOther: 'Thư ký CLB'),
      ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    const core = {MemberPosition.clubHead, MemberPosition.coach, MemberPosition.assistant};
    final all = clubOfficialsExport(state, positions: core);
    expect(all.rows.map((r) => r[1]), ['Võ Trợ Giảng', 'Phạm Trưởng', 'Đỗ Huấn Luyện']); // Karate Center first; no students
    expect(all.columns.last.title, 'Câu lạc bộ');
    expect(all.subtitle, contains('Trưởng CLB, Huấn luyện viên, Trợ giảng'));
    final coaches = clubOfficialsExport(state, clubId: 'c1', positions: {MemberPosition.coach});
    expect(coaches.rows.map((r) => r[1]), ['Đỗ Huấn Luyện']);
    expect(coaches.columns.map((c) => c.title), isNot(contains('Câu lạc bộ')));
    final others = clubOfficialsExport(state, positions: {MemberPosition.other});
    expect(others.rows.single[2], 'Thư ký CLB');
    // Chosen columns only, after STT and name; one club's list has no club column.
    final phones = clubOfficialsExport(state, positions: core, fields: {OfficialExportField.phone, OfficialExportField.club});
    expect(phones.columns.map((c) => c.title), ['STT', 'Họ và tên', 'Điện thoại', 'Câu lạc bộ']);
    expect(phones.rows.first, [1, 'Võ Trợ Giảng', '', 'Karate Center']);
    final oneClub = clubOfficialsExport(state, clubId: 'c1', positions: core, fields: {OfficialExportField.club, OfficialExportField.birthYear});
    expect(oneClub.columns.map((c) => c.title), ['STT', 'Họ và tên', 'Năm sinh']);
    expect(oneClub.rows.first, [1, 'Phạm Trưởng', 1980]);

    // The card on "Xuất dữ liệu": three core positions picked, "Khác" adds the fourth.
    await _openNav(tester, 'Quản trị viên');
    final tab = find.descendant(of: find.byType(AdminPage), matching: find.text('Xuất dữ liệu'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(find.text('Danh sách cán bộ CLB'), findsOneWidget);
    expect(find.text('3 dòng'), findsOneWidget);
    // the basic columns start picked, the officials' personal fields (brief "điều chỉnh lần 5") do not
    for (final f in OfficialExportField.values) {
      expect(tester.widget<FilterChip>(find.byKey(ValueKey('official-field:${f.name}'))).selected, f.byDefault, reason: f.name);
    }
    expect(OfficialExportField.residence.byDefault, isFalse);
    final phoneChip = find.byKey(const ValueKey('official-field:phone'));
    await tester.ensureVisible(phoneChip);
    await tester.pumpAndSettle();
    await tester.tap(phoneChip);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(phoneChip).selected, isFalse);
    final other = find.byKey(const ValueKey('official-position:khac'));
    await tester.ensureVisible(other);
    await tester.pumpAndSettle();
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(find.text('4 dòng'), findsOneWidget);
    for (final p in core) {
      await tester.tap(find.byKey(ValueKey('official-position:${p.value}')));
    }
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(find.text('Chọn ít nhất một chức vụ.'), findsOneWidget);
  });

  testWidgets('the QR link opens the certificate verification page', (tester) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://karatelamdong.pages.dev/xac-nhan/ab12cd34ef56')));
    await tester.pumpAndSettle();
    expect(find.text('XÁC NHẬN'), findsOneWidget);
    expect(find.text('Giấy chứng nhận hợp lệ'), findsOneWidget);
    expect(find.text('NGUYỄN VĂN AN'), findsOneWidget);
    expect(find.text('THÔNG TIN GIẢI ĐẤU'), findsOneWidget);
    expect(find.text('THÔNG TIN GIẤY CHỨNG NHẬN'), findsOneWidget);

    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.dev/?xac-nhan=KHONGCO')));
    await tester.pumpAndSettle();
    expect(find.text('Mã không hợp lệ'), findsOneWidget);

    expect(homeFor(Uri.parse('https://x.dev/trao-huy/t1?nd=Kata')), isA<PodiumScreen>());
    expect(homeFor(Uri.parse('https://x.dev/')), isA<AppShell>());
  });

  testWidgets('a club opens a belt exam; after the federation confirms it the result file can be sent', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    await tester.tap(_button('Mở kỳ thi thăng đai'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AppDialog), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'Kỳ thi CLB Quang Trung tháng 3');
    await tester.enterText(fields.at(1), '15/03/2099');
    await tester.tap(_button('Mở kỳ thi'));
    await tester.pumpAndSettle();

    final opened = repo.examList.singleWhere((e) => e.name == 'Kỳ thi CLB Quang Trung tháng 3');
    expect(opened.clubId, 'c1');
    expect(opened.status, ExamStatus.proposed);
    expect(find.text('Chờ xác nhận'), findsOneWidget);
    expect(find.textContaining('Nút "Gửi file kết quả" mở sau khi liên đoàn xác nhận kỳ thi.'), findsOneWidget);

    await state.saveBeltExam(opened.copyWith(status: ExamStatus.confirmed, resultsDue: DateTime(2099, 3, 31, 23, 59)));
    await tester.pumpAndSettle();
    expect(find.text('Đã xác nhận'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Gửi file kết quả'), findsOneWidget);
    expect(find.textContaining('Gửi file kết quả thi trước'), findsOneWidget);
    expect(find.textContaining('vẫn bổ sung được võ sinh của mình tới hết ngày thi'), findsOneWidget);
  });

  testWidgets('the federation names a Thủ khoa and an Á khoa; both count as passes', (tester) async {
    final repo = FakeRepository()
      ..entryList.addAll(const [
        BeltExamEntry(id: 'n1', examId: 'e1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, targetBelt: 'Đai đỏ'),
        BeltExamEntry(
            id: 'n2', examId: 'e1', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2011, targetBelt: 'Đai đỏ', result: ExamResult.runnerUp),
      ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    expect(find.textContaining('2 thí sinh · 1 đạt (1 á khoa)'), findsOneWidget);
    expect(find.text('Á khoa: 1'), findsOneWidget);

    await tester.ensureVisible(find.text('Chờ kết quả'));
    await tester.tap(find.text('Chờ kết quả'));
    await tester.pumpAndSettle();
    for (final r in ExamResult.values) {
      expect(find.widgetWithText(PopupMenuItem<ExamResult>, r.label), findsOneWidget);
    }
    await tester.tap(find.widgetWithText(PopupMenuItem<ExamResult>, 'Thủ khoa'));
    await tester.pumpAndSettle();

    expect(repo.entryList.singleWhere((e) => e.id == 'n1').result, ExamResult.top);
    expect(find.textContaining('2 thí sinh · 2 đạt (1 thủ khoa, 1 á khoa)'), findsOneWidget);
    expect(find.text('Thủ khoa'), findsOneWidget);
    expect(_button('Chấm kết quả'), findsWidgets);
    final certificates = examCertificatesExport(state, state.examById('e1')!);
    expect(certificates.rows.map((r) => r[5]), unorderedEquals(['Thủ khoa', 'Á khoa']));
  });

  testWidgets('"Chấm kết quả" marks a draft, saves it at once, then builds the recognition decision and sends the signed copy',
      (tester) async {
    final repo = FakeRepository()
      ..entryList.addAll(const [
        BeltExamEntry(id: 'n1', examId: 'e1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, currentBelt: 'Đai vàng', targetBelt: 'Đai đỏ'),
        BeltExamEntry(id: 'n2', examId: 'e1', clubId: 'c2', fullName: 'Trần Thị Bình', birthYear: 2011, targetBelt: 'Đai đỏ'),
        BeltExamEntry(id: 'n3', examId: 'e1', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2012, targetBelt: 'Đai vàng'),
      ])
      ..documentList.add(const ClubDocument(
        id: 'f1',
        clubId: 'c2',
        toFederation: true,
        kind: DocumentKind.examResult,
        examId: 'e1',
        title: 'Kết quả thi thăng đai – Karate Center',
        filePath: 'documents/ket-qua.pdf',
        fileName: 'ket-qua.pdf',
      ));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    final tab = find.descendant(of: find.byType(AdminPage), matching: find.text('Thi thăng đai'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('exam-next:e1')));
    expect(find.descendant(of: find.byKey(const ValueKey('exam-next:e1')), matching: find.text('Chấm kết quả')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('exam-next:e1')));
    await tester.pumpAndSettle();
    expect(find.text('Chấm kết quả thi đai'), findsOneWidget);
    expect(find.text('Kết quả thi thăng đai – Karate Center'), findsOneWidget);
    expect(find.byKey(const ValueKey('grade-club')), findsOneWidget); // two clubs

    // Picks stay a draft until saved; the steps after marking wait for it.
    await tester.tap(find.byKey(const ValueKey('grade:n1:top')));
    await tester.ensureVisible(find.byKey(const ValueKey('grade:n3:failed')));
    await tester.tap(find.byKey(const ValueKey('grade:n3:failed')));
    await tester.pumpAndSettle();
    expect(repo.entryList.every((e) => e.result == ExamResult.pending), isTrue);
    expect(find.text('chưa lưu'), findsNWidgets(2));
    expect(tester.widget<AppOutlineButton>(find.byKey(const ValueKey('grade-export-decision'))).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('grade-all-passed')));
    await tester.tap(find.byKey(const ValueKey('grade-all-passed')));
    await tester.pumpAndSettle();
    expect(find.text('Lưu 3 kết quả'), findsOneWidget);
    // Picking the chosen result again takes it back.
    await tester.ensureVisible(find.byKey(const ValueKey('grade:n3:failed')));
    await tester.tap(find.byKey(const ValueKey('grade:n3:failed')));
    await tester.pumpAndSettle();
    expect(find.text('Lưu 2 kết quả'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('grade-save')));
    await tester.pumpAndSettle();
    ExamResult resultOf(String id) => repo.entryList.singleWhere((e) => e.id == id).result;
    expect([resultOf('n1'), resultOf('n2'), resultOf('n3')], [ExamResult.top, ExamResult.passed, ExamResult.pending]);
    expect(find.text('chưa lưu'), findsNothing);
    expect(tester.widget<AppOutlineButton>(find.byKey(const ValueKey('grade-export-decision'))).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('grade-send-decision')), findsOneWidget);
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('grade-publish'))).onPressed, isNotNull);

    // The decision lists every candidate with a result (n3 is still pending), by level, then in the
    // order the clubs registered.
    final d = examDecision(state, state.examById('e1')!);
    expect(d.rows.map((r) => r.name), ['Nguyễn Văn An', 'Trần Thị Bình']);
    expect(d.cells(1, d.rows.last), ['2', 'Trần Thị Bình', '2011', '', 'Karate Center', 'Đai đỏ', 'Đạt', 'GCN', '']);
    expect(d.article1, 'Công nhận kết quả kỳ thi lên đai ngày 25/2/2099 tại Đà Lạt cho 2 võ sinh '
        'và cấp giấy chứng nhận lên đai cho 2 võ sinh.');
    expect(d.honors.map(ExamDecision.honorText), ['Thủ khoa đai đỏ']);
    expect(d.signerHeading, 'CHỦ TỊCH');
    expect(d.signerName, ''); // the federation's signer is not filled in: never made up
    expect(d.toDocx(), isNotEmpty);

    // The signed copy goes to every club of a federation exam, as a recognition decision.
    await state.sendDocument(
      const ClubDocument(toFederation: false, kind: DocumentKind.examDecision, examId: 'e1', title: 'Quyết định công nhận', fileName: ''),
      PickedFile(Uint8List.fromList([1, 2, 3]), 'qd-da-ky.pdf', 'application/pdf'),
    );
    await tester.pumpAndSettle();
    expect(find.text('qd-da-ky.pdf'), findsOneWidget);

    // "3. Gửi quyết định" asks which copy: the signed one (picked file) or the one the site builds.
    await tester.ensureVisible(find.byKey(const ValueKey('grade-send-decision')));
    await tester.tap(find.byKey(const ValueKey('grade-send-decision')));
    await tester.pumpAndSettle();
    expect(find.text('Gửi quyết định công nhận kết quả'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Chọn file và gửi'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('decision-copy:generated')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppButton, 'Gửi file tự tạo'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => sendGeneratedExamDecision(state, state.examById('e1')!));
    await tester.pumpAndSettle();
    final generated = repo.documentList.firstWhere((d) => d.title.contains('bản tự tạo, chưa ký'));
    expect(generated.kind, DocumentKind.examDecision);
    expect(generated.clubId, isNull);
    expect(generated.fileName, 'quyet_dinh_cong_nhan_ket_qua_ky_thi_thang_dai_quy_i_2099.pdf');
    expect(generated.mimeType, kPdfMime);
    expect(generated.sizeBytes, greaterThan(5000));
  });

  testWidgets('the exam papers come in the club order: application, decision to hold, results, recognition', (tester) async {
    final repo = FakeRepository()
      ..documentList.add(const ClubDocument(
          id: 'd1',
          clubId: 'c1',
          toFederation: false,
          kind: DocumentKind.examPlan,
          examId: 'e1',
          title: 'Quyết định tổ chức kỳ thi – Kỳ thi thăng đai quý I/2099',
          filePath: 'federation/qd.pdf',
          fileName: 'qd.pdf'));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    final steps = ['exam-application', 'exam-plan', 'exam-results', 'exam-decision'];
    final at = [for (final k in steps) tester.getTopLeft(find.byKey(ValueKey(k)))];
    for (var i = 1; i < at.length; i++) {
      // reading order: lower down, or on the same row further right
      expect(at[i].dy > at[i - 1].dy + 1 || ((at[i].dy - at[i - 1].dy).abs() <= 1 && at[i].dx > at[i - 1].dx), isTrue,
          reason: '${steps[i]} comes after ${steps[i - 1]}');
    }
    expect(find.text('2. Quyết định tổ chức kỳ thi'), findsOneWidget);
    expect(find.text('Quyết định tổ chức kỳ thi – Kỳ thi thăng đai quý I/2099'), findsOneWidget);
    expect(find.textContaining('Nhập điểm vào "Bảng chấm thi"'), findsOneWidget);
    expect(_button('Gửi quyết định tổ chức'), findsNothing);
    expect(state.canDeleteDocument(repo.documentList.single), isFalse);

    // the kế toán side (here a master) sends both decisions
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    expect(_button('Gửi quyết định tổ chức'), findsOneWidget);
    expect(_button('Gửi quyết định công nhận'), findsOneWidget);
  });

  testWidgets('clubs see exam results only once the federation publishes them; the kế toán sends the recognition decision', (tester) async {
    final repo = FakeRepository()
      ..entryList.add(const BeltExamEntry(
          id: 'n2', examId: 'e1', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2011, targetBelt: 'Đai đỏ', result: ExamResult.runnerUp));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    // the result is set but not published: the club reads "Chờ kết quả", no count of passes
    expect(find.text('Á khoa'), findsNothing);
    expect(find.text('Chờ kết quả'), findsOneWidget);
    expect(find.text('1 thí sinh'), findsWidgets); // the exam card and the list header
    expect(find.textContaining('1 đạt'), findsNothing);
    expect(find.text('4. Quyết định công nhận kết quả thi'), findsOneWidget);
    expect(_button('Gửi quyết định công nhận'), findsNothing);

    // published (the exam is completed): the federation's result shows
    final i = repo.examList.indexWhere((e) => e.id == 'e1');
    repo.examList[i] = repo.examList[i].copyWith(status: ExamStatus.completed);
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Á khoa'), findsOneWidget);
    expect(find.textContaining('1 thí sinh · 1 đạt (1 á khoa)'), findsOneWidget);

    // federation staff who manage exams send the decision
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Thi thăng đai');
    expect(_button('Gửi quyết định công nhận'), findsOneWidget);
  });

  testWidgets('the board (BCH) sees profiles and overview but no admin or documents page', (tester) async {
    final state = await _pump(tester, FakeRepository());
    await state.signIn(FakeRepository.boardLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isBoard, isTrue);
    for (final hidden in ['Quản trị viên', 'Văn bản']) {
      expect(find.descendant(of: find.byType(Sidebar), matching: find.text(hidden)), findsNothing);
    }
    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.text('Lê Văn Cường'), findsOneWidget);
    expect(find.text('Thêm hồ sơ'), findsNothing);
    await _openNav(tester, 'Thi thăng đai');
    expect(find.textContaining('Số liệu trực tiếp'), findsOneWidget);
    expect(find.text('Danh sách dự thi'), findsNothing);
  });

  testWidgets('the total registration list shows the tournament overview and exports units and officials', (tester) async {
    final repo = FakeRepository();
    Registration reg(String club, String name, String category, {bool coach = false, bool late = false, String gender = 'Nam'}) =>
        Registration(
          id: 'r-$name-$category',
          tournamentId: 't1',
          clubId: club,
          fullName: name,
          birthYear: coach ? 1985 : 2010,
          gender: gender,
          category: category,
          isCoach: coach,
          isLate: late,
        );
    repo.registrationList.addAll([
      reg('c1', 'Nguyễn Văn An', 'Kata cá nhân nam'),
      reg('c1', 'Trần Thị Bình', 'Kumite cá nhân nữ', gender: 'Nữ', late: true),
      reg('c1', 'Phạm Trưởng Đoàn', 'Trưởng đoàn', coach: true),
      reg('c1', 'Phạm Huấn Luyện', 'Huấn luyện viên', coach: true),
      reg('c1', 'Vũ Săn Sóc', 'Săn sóc viên', coach: true),
      reg('c2', 'Lê Văn Cường', 'Kata cá nhân nam'),
    ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    // the list opens on the nearest tournament not over yet that has registrations (not the
    // locked one in January, which has none)
    final overview = find.byKey(const ValueKey('tournament-overview'));
    expect(overview, findsOneWidget);
    expect(find.widgetWithText(AppDropdown<String?>, 'Giải vô địch các CLB năm 2099'), findsOneWidget);
    await _pick(tester, find.widgetWithText(AppDropdown<String?>, 'Giải vô địch các CLB năm 2099'), 'Tất cả giải đấu');
    expect(find.text('Chọn một giải để xem tổng quan và xuất danh sách'), findsOneWidget);
    expect(overview, findsNothing);
    await _pick(tester, find.widgetWithText(AppDropdown<String?>, 'Tất cả giải đấu'), 'Giải vô địch các CLB năm 2099');
    expect(overview, findsOneWidget);
    String figure(String label) {
      final box = find.ancestor(of: find.text(label), matching: find.byType(Container)).first;
      return [for (final t in tester.widgetList<Text>(find.descendant(of: box, matching: find.byType(Text)))) t.data].join(' | ');
    }

    expect(figure('Đơn vị tham gia'), 'Đơn vị tham gia | 2');
    expect(figure('Vận động viên'), 'Vận động viên | 3 | Nam 2 · Nữ 1');
    expect(figure('Cán bộ đơn vị'), 'Cán bộ đơn vị | 3');
    expect(figure('Đăng ký muộn'), 'Đăng ký muộn | 1');
    expect(figure('Danh sách có chữ ký'), 'Danh sách có chữ ký | 0/2 | đơn vị đã gửi');
    expect(find.text('Chưa đăng ký cán bộ đơn vị (1): Karate Center.'), findsOneWidget);
    // what to fix before the lists go to SET: a category with one athlete, the signed lists
    expect(find.byKey(const ValueKey('tournament-checks')), findsOneWidget);
    expect(find.byKey(const ValueKey('tournament-check:unsigned')), findsOneWidget);
    final single = find.byKey(const ValueKey('tournament-check:single'));
    await tester.ensureVisible(single);
    await tester.pumpAndSettle();
    expect(find.textContaining('Trần Thị Bình (2010)'), findsNothing);
    await tester.tap(single);
    await tester.pumpAndSettle();
    expect(find.textContaining('Trần Thị Bình (2010)'), findsOneWidget);
    // no Kumite weight category: no weigh-in sheet
    expect(find.byKey(const ValueKey('tournament-export:weigh-in')), findsNothing);
    expect(find.byKey(const ValueKey('tournament-export:weigh-in-units')), findsNothing);
    expect(find.descendant(of: overview, matching: find.text('Xuất danh sách')), findsOneWidget);

    // "Xuất danh sách" on the tournament's row offers the same lists, for all units
    final rowExports = find.byKey(const ValueKey('tournament-exports:t1'));
    await tester.ensureVisible(rowExports);
    await tester.pumpAndSettle();
    await tester.tap(rowExports);
    await tester.pumpAndSettle();
    final dialog = find.byKey(const ValueKey('tournament-exports-dialog'));
    expect(dialog, findsOneWidget);
    for (final k in ['athletes', 'units', 'officials']) {
      expect(find.descendant(of: dialog, matching: find.byKey(ValueKey('tournament-export:$k'))), findsOneWidget);
    }
    expect(find.descendant(of: dialog, matching: find.text('Tên các đơn vị tham gia')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.byKey(const ValueKey('tournament-export:fees'))), findsNothing); // no fees set
    // CSV files for Sportdata SET: categories, athletes, officials (the download itself is a no-op
    // outside a browser)
    for (final kind in ['categories', 'athletes', 'officials']) {
      final setExport = find.descendant(of: dialog, matching: find.byKey(ValueKey('set-export:$kind')));
      await tester.ensureVisible(setExport);
      await tester.tap(setExport);
      await tester.pump();
      expect(find.byKey(ValueKey('set-export-done:$kind')), findsOneWidget, reason: kind);
      ScaffoldMessenger.of(tester.element(dialog)).removeCurrentSnackBar();
      await tester.pump();
    }
    // masters seed the entries for SET's draw
    expect(find.descendant(of: dialog, matching: find.byKey(const ValueKey('set-seeds-open'))), state.canSetSeeds ? findsOneWidget : findsNothing);
    final t1 = state.tournamentById('t1')!;
    final sent = SetEntryExport.of(t1, state.registrations, unitName: (id) => state.unitName('t1', id));
    expect(sent.rows, isNotEmpty);
    expect(sent.rows.every((r) => r.length == 13 && r[2] == 'VIE'), isTrue);
    expect(SetEntryExport.categoryRows(t1).length, t1.categories.length);
    final setOfficials = SetEntryExport.officialRows(t1, state.registrations, unitName: (id) => state.unitName('t1', id));
    expect(setOfficials.length, 3); // the overview counts 3 unit officials
    expect(setOfficials.every((r) => r.length == 10 && ['coach', 'official'].contains(r[7])), isTrue);
    // one unit picked at the top: that unit's lists, without the one-copy-per-unit ones
    final unit = state.unitName('t1', tournamentUnitOrder(state, t1).first);
    expect(find.descendant(of: dialog, matching: find.byKey(const ValueKey('tournament-export:athletes-units'))), findsOneWidget);
    final unitPicker = find.byKey(const ValueKey('tournament-exports-unit'));
    await tester.ensureVisible(unitPicker);
    await tester.tap(unitPicker);
    await tester.pumpAndSettle();
    await tester.tap(find.text(unit).last);
    await tester.pumpAndSettle();
    expect(find.descendant(of: dialog, matching: find.text('Vận động viên ($unit)')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('Kết quả thi đấu ($unit)')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.byKey(const ValueKey('tournament-export:athletes-units'))), findsNothing);
    await tester.tap(find.descendant(of: dialog, matching: find.text('Đóng')));
    await tester.pumpAndSettle();

    // units, and the officials grouped by unit with its number and name merged over their rows
    final t = state.tournamentById('t1')!;
    final units = tournamentUnitsExport(state, t);
    expect([for (final r in units.rows) r.take(5).toList()], [
      [1, 'Karate Center', 'CLB thành viên', 1, 1],
      [2, 'Quang Trung Karate', 'CLB thành viên', 2, 2],
    ]);
    final officials = tournamentOfficialsExport(state, t);
    expect(officials.mergeColumns, {0, 1});
    expect([for (final r in officials.rows) r.take(4).toList()], [
      [1, 'Karate Center', 'Chưa đăng ký cán bộ', ''],
      [2, 'Quang Trung Karate', 'Phạm Trưởng Đoàn', 'Trưởng đoàn'],
      [2, 'Quang Trung Karate', 'Phạm Huấn Luyện', 'Huấn luyện viên'],
      [2, 'Quang Trung Karate', 'Vũ Săn Sóc', 'Săn sóc viên'],
    ]);
    expect([for (var r = 0; r < 4; r++) officials.spanAt(r, 1)], [1, 3, 0, 0]);
    // one club's list keeps its plain layout
    expect(tournamentOfficialsExport(state, t, clubId: 'c1').mergeColumns, isEmpty);
  });

  testWidgets('a club names its unit for one tournament; its lists use that name, other tournaments the club name', (tester) async {
    final repo = FakeRepository();
    repo.registrationList.add(const Registration(
      id: 'r1',
      tournamentId: 't1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
    ));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    Text unit() => tester.widget<Text>(find.byKey(const ValueKey('unit-name')));
    expect(unit().data, 'Quang Trung Karate');

    final edit = find.byKey(const ValueKey('unit-name-edit'));
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('unit-name-field')), '  Đội tuyển   Quang Trung ');
    await tester.tap(_button('Lưu'));
    await tester.pumpAndSettle();
    expect(state.unitName('t1', 'c1'), 'Đội tuyển Quang Trung');
    expect(unit().data, 'Đội tuyển Quang Trung');
    expect(find.text('Câu lạc bộ: Quang Trung Karate'), findsOneWidget);
    final t = state.tournamentById('t1')!;
    expect(tournamentExport(state, t, clubId: 'c1').issuer.last, 'ĐỘI TUYỂN QUANG TRUNG');
    // another tournament keeps the club's name, and a locked one can't be renamed by the club
    expect(state.unitName('t0', 'c1'), 'Quang Trung Karate');
    expect(state.canRenameUnit(state.tournamentById('t0')!, 'c1'), isFalse);
    expect(state.canRenameUnit(t, 'c2'), isFalse);

    // back to the club's name
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Dùng tên CLB'));
    await tester.pumpAndSettle();
    expect(state.unitName('t1', 'c1'), 'Quang Trung Karate');
    expect(repo.unitList, isEmpty);
  });

  testWidgets('a profile keeps the federation certificate: number, date of issue and photo', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Hồ sơ thành viên');
    await tester.tap(_button('Thêm hồ sơ'));
    await tester.pumpAndSettle();
    // the papers are folded: most new profiles have none
    expect(find.byKey(const ValueKey('federation-cert-section')), findsNothing);
    await tester.enterText(find.widgetWithText(AppTextField, 'Họ và tên *'), 'Phan Chứng Nhận');
    await tester.enterText(find.widgetWithText(AppTextField, 'Năm sinh *'), '2012');
    await _pick(tester, find.widgetWithText(AppDropdown<String>, 'Giới tính *'), 'Nam');
    await tester.ensureVisible(find.byKey(const ValueKey('athlete-papers')));
    await tester.tap(find.byKey(const ValueKey('athlete-papers')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('federation-cert-section')), findsOneWidget);
    await tester.enterText(find.widgetWithText(AppTextField, 'Số giấy chứng nhận'), 'LĐ-0123/2026');
    await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('federation-cert-section')), matching: find.widgetWithText(AppTextField, 'Ngày cấp')), '05/12/2026');
    await tester.tap(_button('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    var saved = repo.athleteList.firstWhere((a) => a.fullName == 'Phan Chứng Nhận');
    expect([saved.federationCertNo, saved.federationCertDate], ['LĐ-0123/2026', DateTime(2026, 12, 5)]);

    // the photo is uploaded with the profile's images, and removed on request
    await state.saveAthlete(saved, federationCert: PickedImage(Uint8List(4), 'image/jpeg'));
    saved = repo.athleteList.firstWhere((a) => a.id == saved.id);
    expect(saved.federationCertPath, 'c1/x.jpg');
    await state.saveAthlete(saved, removeFederationCert: true);
    saved = repo.athleteList.firstWhere((a) => a.id == saved.id);
    expect(saved.federationCertPath, isNull);
    expect(saved.federationCertNo, 'LĐ-0123/2026');

    showAthleteDetail(tester.element(find.byType(AppPageHeader).first), saved);
    await tester.pumpAndSettle();
    // number and date of issue on the title line, next to the paper
    expect(tester.widget<Text>(find.byKey(const ValueKey('federation-cert-line'))).data, 'Số LĐ-0123/2026 · Ngày cấp 05/12/2026');
  });

  testWidgets('club officials keep the board fields and files; the officials export picks those columns', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Hồ sơ thành viên');
    await tester.tap(_button('Thêm hồ sơ'));
    await tester.pumpAndSettle();
    // a võ sinh has none of them
    expect(find.byKey(const ValueKey('official-section')), findsNothing);
    await _pick(tester, find.widgetWithText(AppDropdown<MemberPosition>, 'Chức vụ *'), 'Huấn luyện viên');
    expect(find.byKey(const ValueKey('official-section')), findsOneWidget);
    await tester.enterText(find.widgetWithText(AppTextField, 'Họ và tên *'), 'Đỗ Huấn Luyện');
    await tester.enterText(find.widgetWithText(AppTextField, 'Năm sinh *'), '1990');
    await _pick(tester, find.widgetWithText(AppDropdown<String>, 'Giới tính *'), 'Nam');
    await tester.enterText(find.widgetWithText(AppTextField, 'Dân tộc'), 'Kinh');
    await tester.enterText(find.widgetWithText(AppTextField, 'Nơi công tác'), 'Trường THPT Đà Lạt');
    await tester.enterText(find.widgetWithText(AppTextField, 'Trình độ chuyên môn'), 'HLV Karate quốc gia');
    await tester.tap(_button('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    var saved = repo.athleteList.firstWhere((a) => a.fullName == 'Đỗ Huấn Luyện');
    expect([saved.ethnicity, saved.workplace, saved.qualification], ['Kinh', 'Trường THPT Đà Lạt', 'HLV Karate quốc gia']);

    // the qualification files go to documents/officials/<club>/; one dropped later is deleted
    await state.saveAthlete(saved, addFiles: [PickedFile(Uint8List(4), 'bang.pdf', 'application/pdf')]);
    saved = repo.athleteList.firstWhere((a) => a.id == saved.id);
    expect(saved.qualificationPaths, repo.officialFiles);
    expect(saved.qualificationPaths.single, startsWith('officials/c1/'));
    await state.saveAthlete(saved.copyWith(qualificationPaths: const []));
    expect(repo.removedDocumentFiles, repo.officialFiles);

    // the profile shows them
    showAthleteDetail(tester.element(find.byType(AppPageHeader).first), state.athleteById(saved.id)!);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('official-info')), findsOneWidget);
    expect(find.text('Dân tộc: Kinh', findRichText: true), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // "Xuất danh sách thành viên": the club's own members, previewed before the download
    await tester.tap(find.byKey(const ValueKey('members-export')));
    await tester.pumpAndSettle();
    expect(find.text('Xem trước: Danh sách thành viên câu lạc bộ'), findsOneWidget);
    expect(athletesExport(state, clubId: 'c1').rows.length, state.athletes.where((a) => a.clubId == 'c1').length);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
    await tester.pumpAndSettle();

    // "Xuất danh sách cán bộ": the personal columns start unpicked; "Chọn tất cả các cột" adds them
    await tester.tap(find.byKey(const ValueKey('officials-export')));
    await tester.pumpAndSettle();
    FilterChip chip(String name) => tester.widget<FilterChip>(find.byKey(ValueKey('officials-field:$name')));
    expect(chip('ethnicity').selected, isFalse);
    expect(chip('phone').selected, isTrue);
    expect(find.byKey(const ValueKey('officials-field:club')), findsNothing); // the club's own list
    expect(find.text('1 cán bộ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('officials-all-fields')));
    await tester.pumpAndSettle();
    expect(chip('ethnicity').selected, isTrue);
    final table = clubOfficialsExport(
      state,
      clubId: 'c1',
      positions: {MemberPosition.coach},
      fields: {OfficialExportField.ethnicity, OfficialExportField.workplace, OfficialExportField.qualification},
    );
    expect(table.columns.map((c) => c.title), ['STT', 'Họ và tên', 'Dân tộc', 'Nơi công tác', 'Trình độ chuyên môn']);
    expect(table.rows.firstWhere((r) => r[1] == 'Đỗ Huấn Luyện'), [table.rows.indexWhere((r) => r[1] == 'Đỗ Huấn Luyện') + 1, 'Đỗ Huấn Luyện', 'Kinh', 'Trường THPT Đà Lạt', 'HLV Karate quốc gia']);
  });

  testWidgets('tournament-only accounts are listed under their tournament: lock and remove them there', (tester) async {
    final repo = FakeRepository()
      ..tournamentAccountList.add(const Coach(
        userId: 'u-t1',
        email: 'donvi01@karatelamdong.test',
        fullName: 'Lê Đơn Vị',
        phone: '0912 000 111',
        clubId: 'c2',
        active: true,
        fullAccess: false,
        tournamentId: 't1',
      ));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    // "CLB & tài khoản" leaves it to the tab "Giải đấu"
    expect(state.coaches.map((c) => c.userId), contains('u-t1'));
    expect(state.clubAccounts.map((c) => c.userId), isNot(contains('u-t1')));

    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    // without registrations anywhere the list opens on the nearest tournament (the locked one)
    expect(find.byKey(const ValueKey('tournament-account:u-t1')), findsNothing);
    await _pick(tester, find.widgetWithText(AppDropdown<String?>, 'Giải trẻ đã khóa'), 'Giải vô địch các CLB năm 2099');
    final row = find.byKey(const ValueKey('tournament-account:u-t1'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Lê Đơn Vị')), findsOneWidget);

    final lock = find.byKey(const ValueKey('tournament-account-lock:u-t1'));
    await tester.ensureVisible(lock);
    await tester.pumpAndSettle();
    await tester.tap(lock);
    await tester.pumpAndSettle();
    expect(repo.tournamentAccountList.single.active, isFalse);
    expect(find.descendant(of: row, matching: find.text('Đã khóa')), findsOneWidget);

    final remove = find.byKey(const ValueKey('tournament-account-remove:u-t1'));
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gỡ').last);
    await tester.pumpAndSettle();
    expect(repo.tournamentAccountList, isEmpty);
    expect(state.coaches.map((c) => c.userId), isNot(contains('u-t1')));
    expect(find.text('Chưa có tài khoản nào đăng ký riêng cho giải này.'), findsOneWidget);
  });

  testWidgets('admin renames a tournament category and gives it an age group', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('Giải vô địch các CLB năm 2099'),
      matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow'),
    );
    await tester.ensureVisible(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    // the edit opens on its first step; the categories are the second
    expect(find.byKey(const ValueKey('tournament-form')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tournament-step:categories')));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(InputChip, 'Kata cá nhân nam'));
    await tester.pumpAndSettle();
    final categoryDialog = find.byType(AppDialog).last;
    await tester.enterText(find.descendant(of: categoryDialog, matching: find.byType(TextFormField)).first, 'Kata cá nhân nam U14');
    await tester.tap(find.descendant(of: categoryDialog, matching: find.text('Mọi lứa tuổi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thiếu niên (12–14 tuổi)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-category-gender')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nam').last);
    await tester.pumpAndSettle();
    await tester.tap(_button('Xong'));
    await tester.pumpAndSettle();
    expect(find.text('Kata cá nhân nam U14 · Nam · Thiếu niên (12–14 tuổi)'), findsOneWidget);
    // this tournament's regulations forbid moving up an age group
    await tester.ensureVisible(find.byKey(const ValueKey('allow-age-up')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('allow-age-up')));
    await tester.pumpAndSettle();

    // an edit saves from any step, and the form closes
    await tester.ensureVisible(_button('Lưu thay đổi'));
    await tester.tap(_button('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tournament-form')), findsNothing);
    expect(repo.lastRenames, {'Kata cá nhân nam': 'Kata cá nhân nam U14'});
    final saved = repo.tournamentList.singleWhere((t) => t.id == 't1');
    expect(saved.categories, ['Kata cá nhân nam U14', 'Kumite cá nhân nữ']);
    expect(saved.categoryAges['Kata cá nhân nam U14']?.minAge, 12);
    expect(saved.categoryGenders, {'Kata cá nhân nam U14': 'Nam'});
    expect(saved.allowAgeUp, isFalse);
    expect(saved.decisionNo, '25/QĐ-LĐ');
  });

  testWidgets('categories added in any order show and save in order: kata, kumite, men, women, light to heavy', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('Giải vô địch các CLB năm 2099'),
      matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow'),
    );
    await tester.ensureVisible(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: row, matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tournament-step:categories')));
    await tester.pumpAndSettle();

    Future<void> add(String c) async {
      await tester.enterText(find.byKey(const ValueKey('new-category-name')), c);
      await tester.tap(find.byKey(const ValueKey('new-category-add')));
      await tester.pumpAndSettle();
    }

    // a team category first: its group shares the name "Kata" with the individual one
    await tester.tap(find.text('Cá nhân').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đồng đội (tối đa 4 người)').last);
    await tester.pumpAndSettle();
    await add('Kata đồng đội nam');
    await tester.tap(find.text('Đồng đội (tối đa 4 người)').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cá nhân').last);
    await tester.pumpAndSettle();
    for (final c in ['Kumite cá nhân nam trên 45kg', 'Kumite cá nhân nam 45kg', 'Kumite cá nhân nam 40kg']) {
      await add(c);
    }
    const order = [
      'Kata cá nhân nam',
      'Kumite cá nhân nam 40kg',
      'Kumite cá nhân nam 45kg',
      'Kumite cá nhân nam trên 45kg',
      'Kumite cá nhân nữ',
      'Kata đồng đội nam',
    ];
    final chips = tester.widgetList<InputChip>(find.byType(InputChip)).map((w) => (w.key! as ValueKey<String>).value);
    expect(chips, [for (final c in order) 'category-chip:$c']);
    expect(find.byKey(const ValueKey('category-group:single:Kata')), findsOneWidget);
    expect(find.byKey(const ValueKey('category-group:team:Kata')), findsOneWidget);
    expect(find.text('Kumite (4)'), findsOneWidget);

    await tester.ensureVisible(_button('Lưu thay đổi'));
    await tester.tap(_button('Lưu thay đổi'));
    await tester.pumpAndSettle();
    final saved = repo.tournamentList.singleWhere((t) => t.id == 't1');
    // saved in the tournament's order: kata (individual, then team) before kumite
    expect(saved.categories, [order[0], order[5], ...order.sublist(1, 5)]);
    expect(saved.kindOf('Kata đồng đội nam'), CategoryKind.team4);
  });

  testWidgets('the tournament tab lists the tournaments first; "Tạo giải đấu" goes through the steps', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    // the list comes first: no form until it is asked for
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow'), findsWidgets);
    expect(find.text('Tên giải đấu *'), findsNothing);
    final create = find.byKey(const ValueKey('tournament-create'));
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    final form = find.byKey(const ValueKey('tournament-form'));
    expect(form, findsOneWidget);
    // a new tournament is saved from the last step only
    expect(find.descendant(of: form, matching: _button('Tạo giải đấu')), findsNothing);

    Future<void> next() async {
      await tester.tap(find.descendant(of: form, matching: _button('Tiếp tục')));
      await tester.pumpAndSettle();
    }

    // "Tiếp tục" holds a step back while its required items are missing, and names them
    await next();
    expect(find.text('Còn thiếu hoặc chưa đúng: Tên giải đấu; Ngày bắt đầu thi đấu.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(AppTextField, 'Tên giải đấu *'), 'Giải trẻ mùa xuân 2099');
    await tester.enterText(find.widgetWithText(DateField, 'Ngày bắt đầu thi đấu *'), '15/03/2099');
    await tester.enterText(find.widgetWithText(DateField, 'Hạn đăng ký (hết ngày)'), '01/03/2099');
    await tester.pumpAndSettle();
    await next();
    expect(find.text('Thêm nội dung: tên, cá nhân / đồng đội, giới tính, lứa tuổi'), findsOneWidget);
    await next();
    expect(find.text('Còn thiếu hoặc chưa đúng: Ít nhất một nội dung thi đấu.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('new-category-name')), 'Kata cá nhân nữ');
    await tester.tap(find.byKey(const ValueKey('new-category-add')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Kata cá nhân nữ'), findsOneWidget);
    await next();
    expect(find.text('Lệ phí thi đấu (đồng; để trống nếu không thu)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(AppTextField, 'Cá nhân – nội dung thứ 1'), '150.000');
    await tester.pumpAndSettle();
    await next();
    expect(find.text('Phôi thẻ vận động viên'), findsOneWidget);
    // the card logo: the tournament's by default, the federation's when chosen
    expect(find.text('Giải chưa có logo nên thẻ in logo liên đoàn. Tải logo giải lên để thẻ in logo giải.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('card-logo')));
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('card-logo')), matching: find.text('Logo liên đoàn')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ vận động viên và cán bộ in logo liên đoàn.'), findsOneWidget);
    // built-in pictures: the podium cover and the gold card background
    await tester.ensureVisible(find.byKey(const ValueKey('cover-art:podium')));
    await tester.tap(find.byKey(const ValueKey('cover-art:podium')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('card-art:gold')));
    await tester.tap(find.byKey(const ValueKey('card-art:gold')));
    await tester.pumpAndSettle();
    await next();

    // the review: every check passes, and the summary takes each step back
    expect(find.textContaining('bố cục thẻ mặc định · thẻ in logo liên đoàn'), findsOneWidget);
    expect(find.textContaining('ảnh nền có sẵn "Bục trao giải", nền thẻ "Vàng – xanh đậm"'), findsOneWidget);
    expect(find.text('Đã đủ để tạo giải'), findsOneWidget);
    expect(find.textContaining('15/03/2099'), findsOneWidget);
    expect(find.textContaining('đến hết 01/03/2099'), findsOneWidget);
    expect(find.text('1 cá nhân, 0 đồng đội · cho vượt 1 nhóm tuổi · bốc thăm bằng SET'), findsOneWidget);
    expect(find.textContaining('cá nhân ND 1: 150.000 đ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tournament-summary:categories:Nội dung')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Kata cá nhân nữ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tournament-step:review')));
    await tester.pumpAndSettle();

    // closing with details typed asks first; "Hủy" in that question keeps the form
    await tester.tap(find.descendant(of: form, matching: find.widgetWithText(AppOutlineButton, 'Hủy')));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ các thay đổi?'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy').last);
    await tester.pumpAndSettle();
    expect(form, findsOneWidget);
    expect(find.text('Đã đủ để tạo giải'), findsOneWidget);

    await tester.tap(find.descendant(of: form, matching: _button('Tạo giải đấu')));
    await tester.pumpAndSettle();
    expect(form, findsNothing);
    final saved = repo.tournamentList.singleWhere((t) => t.name == 'Giải trẻ mùa xuân 2099');
    expect(saved.id, isNotNull);
    expect(saved.startDate, DateTime(2099, 3, 15));
    expect(saved.categories, ['Kata cá nhân nữ']);
    expect(saved.feeIndividual1, 150000);
    expect(saved.cardLayout.logo, CardLogo.federation);
    expect(saved.cardLayout.cover, 'podium');
    expect(saved.cardLayout.background, 'gold');
    expect(find.text('Đã tạo giải đấu Giải trẻ mùa xuân 2099.'), findsOneWidget);

    // an untouched form closes at once
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng').last);
    await tester.pumpAndSettle();
    expect(form, findsNothing);
    expect(find.text('Bỏ các thay đổi?'), findsNothing);
  });

  testWidgets('masters pick the built-in picture behind the sign-in panel', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    Finder asset(String name) =>
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == name);
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    expect(asset('assets/images/gate_bg.jpg'), findsOneWidget); // the congress photo until one is picked

    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    final tab = find.byKey(const ValueKey('admin-tab:Giao diện & Zalo'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    final dojo = find.byKey(const ValueKey('gate-art:dojo'));
    await tester.ensureVisible(dojo);
    await tester.pumpAndSettle();
    await tester.tap(dojo);
    await tester.pumpAndSettle();
    expect(repo.federation.gateBackground, 'dojo');
    expect(find.text('Đã đổi nền trang đăng nhập.'), findsOneWidget);
    // the first picture is stored as no choice
    await tester.tap(find.byKey(const ValueKey('gate-art:congress')));
    await tester.pumpAndSettle();
    expect(repo.federation.gateBackground, isNull);
    await tester.tap(find.byKey(const ValueKey('gate-art:dojo')));
    await tester.pumpAndSettle();

    await state.signOut();
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập liên đoàn'), findsOneWidget);
    expect(asset('assets/images/defaults/gate_dojo.jpg'), findsOneWidget);
    expect(asset('assets/images/gate_bg.jpg'), findsNothing);
  });

  testWidgets('team categories, fees per club and the card QR page that waits for the fee confirmation', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ', 'Kata đồng đội nam'],
      categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
      feeIndividual1: 200000,
      feeIndividual2: 150000,
      feeTeam4: 400000,
    );
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    Registration reg(String name, String category, {int? team, bool coach = false}) => Registration(
          tournamentId: 't1',
          clubId: 'c1',
          fullName: name,
          birthYear: 2010,
          gender: 'Nam',
          category: category,
          teamNo: team,
          isCoach: coach,
        );
    await state.saveRegistrations([
      (reg('Nguyễn Văn An', 'Kata cá nhân nam'), null),
      (reg('Nguyễn Văn An', 'Kata đồng đội nam', team: 1), null),
      (reg('Lê Văn Bảo', 'Kata đồng đội nam', team: 1), null),
      (reg('Phạm Huấn Luyện', 'Huấn luyện viên', coach: true), null),
    ]);
    final t = state.tournamentById('t1')!;
    final fees = TournamentFees.compute(t, state.registrations);
    expect(fees.of('c1').total, 200000 + 400000);
    expect(fees.of('c1').athletes, 2);
    expect(fees.of('c1').officials, 1);
    expect(fees.of('c1').teams4, 1);

    final athletes = tournamentExport(state, t);
    expect(athletes.rows, hasLength(3)); // officials are listed separately
    expect(athletes.totalRow?.last, 600000);
    // individual entries first, then the team with its members together; its category and number
    // print once over them (columns: STT, name, year, gender, unit, category, team, fee)
    expect([for (final r in athletes.rows) [r[1], r[5], r[6]]], [
      ['Nguyễn Văn An', 'Kata cá nhân nam', ''],
      ['Lê Văn Bảo', 'Kata đồng đội nam', 'Đội 1'],
      ['Nguyễn Văn An', 'Kata đồng đội nam', 'Đội 1'],
    ]);
    expect(athletes.mergeColumns, {5, 6});
    expect([for (var r = 0; r < 3; r++) athletes.spanAt(r, 5)], [1, 2, 0]);
    expect(athletes.summary, contains('2 nội dung thi đấu (mỗi đội tính 1, trong đó 1 đội)'));
    expect(tournamentOfficialsExport(state, t).rows.single.sublist(1, 3), ['Quang Trung Karate', 'Phạm Huấn Luyện']);
    expect(tournamentFeeSummaryExport(state, t).rows.single.last, 'Chưa xác nhận');

    await _openNav(tester, 'Giải đấu');
    await _regTab(tester, 'list');
    expect(find.textContaining('Lệ phí thi đấu của đơn vị: 600.000 đ'), findsOneWidget);
    expect(find.text('Kata đồng đội nam · Đội 1'), findsNWidgets(2));
    expect(find.text('Thẻ cán bộ'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('registered-view:officials')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ cán bộ'), findsOneWidget);
    expect(find.text('Cán bộ đơn vị (1)'), findsOneWidget);

    // The QR on the card opens /the/<code>: not valid until the fee is confirmed.
    final code = state.registrations.first.cardCode!;
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://karatelamdong.pages.dev/the/$code')));
    await tester.pumpAndSettle();
    expect(find.text('XÁC NHẬN THẺ'), findsOneWidget);
    expect(find.text('Thẻ chưa hợp lệ: chưa xác nhận lệ phí'), findsOneWidget);

    await state.signOut();
    await state.signIn(FakeRepository.viewerEmail, FakeRepository.password);
    expect(state.canConfirmFeesOf('t1'), isFalse);
    expect(state.feeConfirmations, isEmpty);
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await state.confirmFee(FeeKind.tournament, 't1', 'c1', amount: 600000);
    expect(state.feeConfirmed(FeeKind.tournament, 't1', 'c1'), isTrue);
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.dev/?the=${code.toLowerCase()}')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ vận động viên hợp lệ'), findsOneWidget);
    expect(find.text('NGUYỄN VĂN AN'), findsOneWidget);
  });

  testWidgets('"CLB & tài khoản": Trưởng CLB records and clubs, club accounts, tournament accounts', (tester) async {
    final repo = FakeRepository();
    repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    final head = loginToEmail('truong.clb');
    repo.headLinks.add(HeadClub(id: 'h-pending', userId: head, clubName: 'Võ đường Sơn Trà', decisionPath: 'profiles/u-$head/qd.pdf'));
    repo.tournamentAccountList.add(const Coach(
      userId: 'u-giai',
      email: 'giai@example.com',
      fullName: 'Hoàng Văn Khách',
      clubId: 'c2',
      active: true,
      fullAccess: false,
      tournamentId: 't1',
    ));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');

    // the federation's Trưởng CLB records on top: name and phone are required, the papers are not
    expect(find.text('Hồ sơ Trưởng CLB (0 chưa đăng ký)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('head-invite-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('head-record-name')), 'Nguyễn Văn Mới');
    await tester.tap(find.byKey(const ValueKey('head-record-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trưởng CLB đăng ký bằng số này'), findsOneWidget);
    expect(repo.headInviteList, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('head-record-phone')), '0123 456 700');
    await tester.tap(find.byKey(const ValueKey('head-record-save')));
    await tester.pumpAndSettle();
    final invite = repo.headInviteList.single;
    expect((invite.fullName, invite.phone, invite.used), ('Nguyễn Văn Mới', '0123 456 700', false));
    expect(find.text('Hồ sơ Trưởng CLB (1 chưa đăng ký)'), findsOneWidget);
    expect(find.descendant(of: find.byKey(ValueKey('head-invite:${invite.id}')), matching: find.text('Chờ đăng ký')), findsOneWidget);
    expect(find.text(invite.code), findsNothing); // no code to send any more

    // a tap on a Trưởng CLB shows the details and the clubs
    expect(find.text('Trưởng CLB & câu lạc bộ (1)'), findsOneWidget);
    final tile = find.byKey(ValueKey('head-tile:u-$head'));
    await tester.ensureVisible(tile);
    await tester.tap(find.descendant(of: tile, matching: find.text('Lê Văn Trưởng')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('head-detail:u-$head')), findsOneWidget);
    expect(find.text('Câu lạc bộ (2)'), findsOneWidget);

    // a tap on a club shows its founding decision, its HLV and trợ giảng
    final club = find.byKey(ValueKey('club-tile:${repo.headLinks.first.id}'));
    await tester.ensureVisible(club);
    await tester.tap(find.descendant(of: club, matching: find.text('Quang Trung Karate')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa nộp quyết định thành lập'), findsOneWidget);
    expect(find.text('Trợ giảng: chưa có tài khoản'), findsOneWidget);
    final coach = find.byKey(const ValueKey('club-staff:u-${FakeRepository.coachEmail}'));
    await tester.ensureVisible(coach);
    await tester.tap(coach);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Phạm Huấn Luyện'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
    await tester.pumpAndSettle();

    // the club waiting for review, with the buttons of those who review
    final pending = find.byKey(const ValueKey('club-tile:h-pending'));
    await tester.ensureVisible(pending);
    await tester.tap(find.descendant(of: pending, matching: find.text('Võ đường Sơn Trà')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppOutlineButton, 'Xác thực câu lạc bộ'), findsOneWidget);

    // clubs without a Trưởng CLB, with the masters' club actions
    expect(find.text('Câu lạc bộ chưa có Trưởng CLB (1)'), findsOneWidget);
    final c2 = find.byKey(const ValueKey('club-tile:c2'));
    await tester.ensureVisible(c2);
    await tester.tap(find.descendant(of: c2, matching: find.text('Karate Center')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('club-menu:c2')));
    await tester.tap(find.byKey(const ValueKey('club-menu:c2')));
    await tester.pumpAndSettle();
    for (final item in ['Đổi tên', 'Xóa câu lạc bộ']) {
      expect(find.text(item), findsWidgets);
    }
    expect(find.text('Thu hồi mã CLB'), findsNothing); // club codes are retired
    await tester.tap(find.text('Đổi tên').last);
    await tester.pumpAndSettle();
    expect(find.text('Sửa tên câu lạc bộ'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
    await tester.pumpAndSettle();

    // overview and detailed exports with chosen columns
    await tester.ensureVisible(find.byKey(const ValueKey('heads-export')));
    await tester.tap(find.byKey(const ValueKey('heads-export')));
    await tester.pumpAndSettle();
    expect(find.text('Xuất danh sách Trưởng CLB'), findsOneWidget);
    expect(find.byKey(const ValueKey('heads-export-buttons')), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
    await tester.pumpAndSettle();
    final overview = headsOverviewExport(state, fields: {PeopleExportField.phone});
    expect(overview.columns.map((c) => c.title), ['STT', 'Họ và tên', 'Điện thoại', 'Số CLB', 'Câu lạc bộ']);
    expect(overview.rows.single[1], 'Lê Văn Trưởng');
    expect(overview.rows.single[3], 1);
    final detail = headsDetailExport(state, fields: const {});
    expect(detail.rows.map((r) => (r[0], r[2], r[3], r[4])), [
      (1, 'Quang Trung Karate · QĐ chưa xác nhận', 'Trưởng CLB', 'Lê Văn Trưởng'),
      (1, 'Quang Trung Karate · QĐ chưa xác nhận', 'Huấn luyện viên', 'Phạm Huấn Luyện'),
      (1, 'Quang Trung Karate · QĐ chưa xác nhận', 'Trợ giảng', 'Chưa có tài khoản'),
      (1, 'Võ đường Sơn Trà (chờ xác thực)', 'Trưởng CLB', 'Lê Văn Trưởng'),
      (2, 'Karate Center', '', 'Chưa có tài khoản'),
    ]);
    expect(detail.mergeColumns, {0, 1, 2});

    // the club accounts and the tournament accounts each on their own
    await tester.tap(find.byKey(const ValueKey('clubs-view:accounts')));
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản câu lạc bộ'), findsOneWidget);
    expect(find.text('Hoàng Văn Khách'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('clubs-view:tournament')));
    await tester.pumpAndSettle();
    expect(find.text('Giải vô địch các CLB năm 2099 (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('tournament-account:u-giai')), findsOneWidget);
  });

  testWidgets('"Việc cần xử lý" lists the exams and fees waiting, each opening its window', (tester) async {
    final repo = FakeRepository();
    repo.examList.add(BeltExam(id: 'e2', name: 'Kỳ thi CLB đề xuất', examDate: DateTime(2099, 4, 1), clubId: 'c1', status: ExamStatus.proposed));
    repo.entryList.add(const BeltExamEntry(
        id: 'g1', examId: 'e1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, currentBelt: 'Đai cam', targetBelt: 'Đai đỏ'));
    repo.registrationList.add(const Registration(
        id: 'r1', tournamentId: 't1', clubId: 'c1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam', category: 'Kata cá nhân nam'));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    Finder todo(String key) => find.byKey(ValueKey('admin-todo:$key'));
    expect(todo('exam-proposed:e2'), findsOneWidget);
    expect(find.textContaining('Kỳ thi CLB đề xuất ·'), findsOneWidget); // named under the line
    expect(todo('exam-fees:e1'), findsOneWidget);
    expect(todo('tournament-fees:t1'), findsOneWidget);
    expect(todo('exam-results:e1'), findsNothing); // no result file sent yet

    await tester.tap(find.byKey(const ValueKey('admin-todo-open:tournament-fees:t1')));
    await tester.pumpAndSettle();
    expect(find.byType(TournamentFeesDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(TournamentFeesDialog))).pop();
    await tester.pumpAndSettle();
    await state.confirmFee(FeeKind.tournament, 't1', 'c1', amount: 200000);
    await tester.pumpAndSettle();
    expect(todo('tournament-fees:t1'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('admin-todo-open:exam-proposed:e2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exam-confirm-save')), findsOneWidget);
    expect(find.byKey(const ValueKey('exam-confirm-summary')), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    // the president only views: nothing waits for them
    await state.signOut();
    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    expect(find.byKey(const ValueKey('admin-todo')), findsNothing);
    expect(find.byKey(const ValueKey('admin-todo-none')), findsNothing);
  });

  testWidgets('on a phone the admin tabs wrap onto more lines, all of them in sight', (tester) async {
    final state = await _pump(tester, FakeRepository(), size: const Size(390, 2400));
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.admin); // phones keep the menu in a drawer
    await tester.pumpAndSettle();
    final tabs = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('admin-tab:'));
    expect(tabs, findsNWidgets(13)); // a master has every tab
    final rows = <double>{};
    for (final rect in tabs.evaluate().map((e) => tester.getRect(find.byWidget(e.widget)))) {
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(390));
      rows.add(rect.top);
    }
    expect(rows.length, greaterThan(1));
    await tester.tap(find.byKey(const ValueKey('admin-tab:Tài khoản quản trị'))); // the last one, no sideways scroll
    await tester.pumpAndSettle();
    expect(find.byType(StaffAdmin), findsOneWidget);
  });

  testWidgets('the president views every admin tab but changes nothing', (tester) async {
    final state = await _pump(tester, FakeRepository());
    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await _openNav(tester, 'Quản trị viên');
    expect(state.isPresident, isTrue);
    expect(state.canExport, isTrue);
    expect(state.canManageTournaments, isFalse);
    for (final tab in ['CLB & tài khoản', 'Thi thăng đai', 'Xuất dữ liệu', 'Tài khoản quản trị']) {
      expect(find.descendant(of: find.byType(AdminPage), matching: find.text(tab)), findsWidgets);
    }
    // Tournaments only once a master or the thư ký giải grants one.
    expect(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')), findsNothing);
    expect(find.descendant(of: find.byType(AdminPage), matching: find.text('Tin tức')), findsNothing);
    expect(find.text('Câu lạc bộ & mã đăng ký'), findsNothing);
    expect(find.text('Gỡ'), findsNothing);
    final accountsTab = find.descendant(of: find.byType(AdminPage), matching: find.text('Tài khoản quản trị')).first;
    await tester.ensureVisible(accountsTab);
    await tester.pumpAndSettle();
    await tester.tap(accountsTab);
    await tester.pumpAndSettle();
    expect(find.text('Tạo tài khoản quản trị'), findsNothing);
    expect(find.text(FakeRepository.masterEmail), findsOneWidget);
  });

  testWidgets('member search shows visitors the name but no birth year; the profile hides the phone', (tester) async {
    await _pump(tester, FakeRepository());
    await _openNav(tester, 'Tổng quan');
    final search = find.widgetWithText(AppTextField, 'Họ tên / câu lạc bộ');
    await tester.ensureVisible(search);
    await tester.enterText(find.descendant(of: search, matching: find.byType(TextFormField)), 'an');
    await tester.tap(_button('Tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn An'), findsWidgets);
    expect(find.text('Năm sinh 2010'), findsNothing, reason: 'visitors get no birth year (public_search_test covers signed-in accounts)');
    await tester.tap(find.text('Nguyễn Văn An').first);
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ thành viên'), findsWidgets);
    expect(find.byIcon(Icons.call_outlined), findsNothing);
  });

  testWidgets('member search also finds athletes who competed in the tournaments, with their published results', (tester) async {
    final repo = FakeRepository();
    // a guest unit's athlete: no member profile, two categories, one gold medal
    repo.clubList.add(const Club(id: 'g1', name: 'Võ đường Bảo Lộc', guest: true, guestTournamentId: 't1'));
    repo.registrationList.addAll(const [
      Registration(id: 'r1', tournamentId: 't1', clubId: 'g1', fullName: 'Hoàng Khách Mời', birthYear: 2011, gender: 'Nam', category: 'Kata cá nhân nam'),
      Registration(id: 'r2', tournamentId: 't1', clubId: 'g1', fullName: 'Hoàng Khách Mời', birthYear: 2011, gender: 'Nam', category: 'Kumite cá nhân nam'),
    ]);
    repo.resultList.add(const TournamentResult(
      id: 'x1',
      tournamentId: 't1',
      category: 'Kata cá nhân nam',
      place: 1,
      registrationId: 'r1',
      clubId: 'g1',
      fullName: 'Hoàng Khách Mời',
    ));
    await _pump(tester, repo);
    await _openNav(tester, 'Tổng quan');
    final search = find.widgetWithText(AppTextField, 'Họ tên / câu lạc bộ');
    await tester.ensureVisible(search);
    await tester.enterText(find.descendant(of: search, matching: find.byType(TextFormField)), 'khach moi');
    await tester.tap(_button('Tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ thành viên: không có'), findsOneWidget);
    expect(find.text('Vận động viên đã thi đấu giải của liên đoàn: 1 kết quả'), findsOneWidget);
    expect(find.text('Võ đường Bảo Lộc'), findsOneWidget);
    expect(find.text('1 thành tích'), findsOneWidget);

    await tester.tap(find.text('Hoàng Khách Mời'));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ vận động viên'), findsOneWidget);
    expect(find.textContaining('Huy chương Vàng – Kata cá nhân nam · Giải vô địch các CLB năm 2099'), findsOneWidget);
    expect(find.byTooltip('Xem giấy chứng nhận'), findsOneWidget);
    expect(find.text('Võ đường Bảo Lộc · Kata cá nhân nam, Kumite cá nhân nam'), findsOneWidget);
  });

  testWidgets('"Tổng sắp huy chương" ranks the units of a tournament by gold, then silver, then bronze', (tester) async {
    final repo = FakeRepository();
    TournamentResult r(String id, String category, int place, String club, String name) => TournamentResult(
        id: id, tournamentId: 't1', category: category, place: place, clubId: club, fullName: name,
        clubName: repo.clubList.firstWhere((c) => c.id == club).name);
    repo.resultList.addAll([
      r('x1', 'Kata cá nhân nam', 1, 'c2', 'Lê Văn Cường'),
      r('x2', 'Kata cá nhân nam', 2, 'c1', 'Nguyễn Văn An'),
      r('x3', 'Kata cá nhân nam', 3, 'c1', 'Phạm Văn Dũng'),
      r('x4', 'Kumite cá nhân nữ', 1, 'c1', 'Trần Thị Bình'),
      r('x5', 'Kumite cá nhân nữ', 3, 'c2', 'Võ Thị Hoa'),
    ]);
    final state = await _pump(tester, repo);
    await _openNav(tester, 'Giải đấu');
    final section = find.byKey(const ValueKey('medal-tally'));
    expect(section, findsOneWidget);
    Iterable<String> rows(Finder within) => [
          for (final e in find
              .descendant(
                  of: within,
                  matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('medal-tally-row:')))
              .evaluate())
            (e.widget.key! as ValueKey<String>).value,
        ];
    // both have one gold; Quang Trung Karate also has a silver
    expect(rows(section), ['medal-tally-row:c1', 'medal-tally-row:c2']);
    expect(find.descendant(of: find.byKey(const ValueKey('medal-tally-row:c1')), matching: find.text('Quang Trung Karate')), findsOneWidget);
    expect(find.textContaining('2 nội dung đã có kết quả · 2 đơn vị đoạt huy chương'), findsOneWidget);
    expect(find.byKey(const ValueKey('medal-tally-project')), findsNothing); // visitors only look and download

    // the results dialog opens on the standings, and lists the medals of each category on demand
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Kết quả').first);
    await tester.pumpAndSettle();
    expect(rows(find.byType(Dialog)), ['medal-tally-row:c1', 'medal-tally-row:c2']);
    await tester.tap(find.byKey(const ValueKey('results-view:categories')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Phạm Văn Dũng')), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // whoever runs the tournament can show it on the podium screen
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    expect(find.byKey(const ValueKey('medal-tally-project')), findsOneWidget);
    await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.dev/trao-huy/t1?nd=$kPodiumTally')));
    await tester.pumpAndSettle();
    expect(find.text('TỔNG SẮP HUY CHƯƠNG'), findsOneWidget);
    expect(rows(find.byType(PodiumScreen)), ['medal-tally-row:c1', 'medal-tally-row:c2']);
  });

  testWidgets('the tournament staff keep the medal standings for the award ceremony', (tester) async {
    final repo = FakeRepository();
    repo.resultList.addAll([
      for (final (i, club) in ['c1', 'c2'].indexed)
        TournamentResult(
            id: 'h$i', tournamentId: 't1', category: 'Kata cá nhân nam', place: i + 1, clubId: club, fullName: 'VĐV $i',
            clubName: repo.clubList.firstWhere((c) => c.id == club).name),
    ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    final toggle = find.byKey(const ValueKey('medal-tally-toggle'));
    expect(find.text('Giữ kín kết quả với khách'), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(repo.tournamentList.firstWhere((t) => t.id == 't1').medalTallyHidden, isTrue);
    // the staff still see the table, with a warning and the button to reveal it
    expect(find.byKey(const ValueKey('medal-tally-hidden-badge')), findsOneWidget);
    expect(find.byKey(const ValueKey('medal-tally-row:c1')), findsOneWidget);
    expect(find.text('Công bố kết quả'), findsOneWidget);

    // visitors get a placeholder, and the results dialog shows no medals either
    await state.signOut();
    await state.refresh();
    await _openNav(tester, 'Giải đấu');
    expect(find.byKey(const ValueKey('medal-tally-kept')), findsOneWidget);
    expect(find.byKey(const ValueKey('medal-tally-row:c1')), findsNothing);
    expect(find.byKey(const ValueKey('medal-tally-toggle')), findsNothing);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Kết quả').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('results-tally-kept')), findsOneWidget);
    expect(find.byKey(const ValueKey('results-view:tally')), findsNothing);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('VĐV 0')), findsNothing);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // revealed: everyone sees it again
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await state.signOut();
    await state.refresh();
    await _openNav(tester, 'Giải đấu');
    expect(find.byKey(const ValueKey('medal-tally-kept')), findsNothing);
    expect(find.byKey(const ValueKey('medal-tally-row:c1')), findsOneWidget);
  });

  testWidgets('a unit outside the federation signs up for one tournament', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    await tester.tap(find.widgetWithText(AppButton, 'Đăng ký tài khoản').first);
    await tester.pumpAndSettle();
    // tournament codes are gone: only Trưởng CLB and the unit outside the federation
    expect(find.byKey(const ValueKey('signup-kind:code')), findsNothing);
    expect(find.textContaining('mã giải'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('signup-kind:guest')));
    await tester.pumpAndSettle();
    expect(find.textContaining('không cần mã'), findsNothing);
    expect(find.text('Mã câu lạc bộ / mã giải đấu *'), findsNothing);
    expect(find.text('Chức vụ trong câu lạc bộ *'), findsNothing);

    // unit, person in charge, phone, username, contact email, password, repeat
    final dialog = find.byType(Dialog);
    final fields = find.descendant(of: dialog, matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'Võ đường Bảo Lộc');
    await tester.enterText(fields.at(1), 'Hoàng Văn Khách');
    await tester.enterText(fields.at(3), 'baoloc.giai');
    await tester.enterText(fields.at(5), FakeRepository.password);
    await tester.enterText(fields.at(6), FakeRepository.password);
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    // brief "điều chỉnh lần 5": the phone number is required
    expect(find.text('Số điện thoại *'), findsOneWidget);
    expect(find.text('Vui lòng nhập số điện thoại (8–12 chữ số).'), findsOneWidget);
    await tester.enterText(fields.at(2), '0263 3822 222');
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng chọn giải đấu đang mở đăng ký.'), findsOneWidget);

    // Only tournaments open right now are offered.
    final picker = find.descendant(of: dialog, matching: find.byType(AppDropdown<String?>));
    expect(tester.widget<AppDropdown<String?>>(picker).items.map((e) => e.$2), ['Giải vô địch các CLB năm 2099']);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giải vô địch các CLB năm 2099').last);
    await tester.pumpAndSettle();
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();

    expect(state.isCoach, isTrue);
    expect(state.clubFullAccess, isFalse);
    expect(state.session.club?.clubName, 'Võ đường Bảo Lộc');
    expect(repo.guestTournaments[loginToEmail('baoloc.giai')], 't1');
    expect(repo.clubList.last.guest, isTrue);

    // The federation sees it marked as a unit outside the federation, without codes.
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.byKey(const ValueKey('clubs-view:tournament')));
    await tester.pumpAndSettle();
    expect(find.text('Giải vô địch các CLB năm 2099 (1)'), findsOneWidget);
    expect(find.text('Đơn vị ngoài LĐ'), findsOneWidget);
  });

  testWidgets('the category, chosen last, lists only what fits the athlete\'s gender and age', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ'],
      categoryAges: const {'Kata cá nhân nam': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14)},
      categoryGenders: const {'Kata cá nhân nam': 'Nam', 'Kumite cá nhân nữ': 'Nữ'},
    );
    repo.athleteList.addAll(const [
      Athlete(id: 'a4', clubId: 'c1', fullName: 'Đỗ Thiếu Niên', birthYear: 2086, gender: 'Nam'),
      Athlete(id: 'a5', clubId: 'c1', fullName: 'Vũ Trưởng Thành', birthYear: 2079, gender: 'Nam'),
    ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');

    // the category is the last field, below the portrait; every profile is offered
    expect(tester.getTopLeft(_categoryField).dy, greaterThan(tester.getTopLeft(find.text('Ảnh chân dung khổ 3×4')).dy));
    expect(_itemsOf<String?>(tester, _profileField), hasLength(5)); // "Không chọn" + the club's 4 profiles
    expect(_categoryChoices(tester), ['Kata cá nhân nam · Thiếu niên (12–14 tuổi)', 'Kumite cá nhân nữ']);

    await _pick(tester, _profileField, 'Đỗ Thiếu Niên · 2086');
    expect(_categoryChoices(tester), ['Kata cá nhân nam · Thiếu niên (12–14 tuổi)']);
    expect(find.text('Chỉ hiện 1/2 nội dung hợp với nam, sinh năm 2086 (13 tuổi).'), findsOneWidget);

    await _pick(tester, _profileField, 'Vũ Trưởng Thành · 2079');
    expect(_categoryChoices(tester), isEmpty);
    expect(find.text('Không có nội dung phù hợp.'), findsOneWidget);

    // a category already chosen is dropped when the person no longer fits it
    await _pick(tester, _profileField, 'Đỗ Thiếu Niên · 2086');
    await _tickCategory(tester, 'Kata cá nhân nam · Thiếu niên (12–14 tuổi)');
    expect(_tickedCategories(tester), ['Kata cá nhân nam · Thiếu niên (12–14 tuổi)']);
    await _pick(tester, find.ancestor(of: find.text('Giới tính *'), matching: find.byType(AppDropdown<String>)), 'Nữ');
    expect(_tickedCategories(tester), isEmpty);
    expect(_categoryChoices(tester), ['Kumite cá nhân nữ']);
  });

  testWidgets('"Đăng ký theo bảng" enters several athletes in several categories at once', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ', 'Kata cá nhân', 'Kata đồng đội nam'],
      categoryGenders: const {'Kata cá nhân nam': 'Nam', 'Kumite cá nhân nữ': 'Nữ'},
      categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
    );
    repo.athleteList.add(const Athlete(id: 'a4', clubId: 'c1', fullName: 'Hồ Chưa Ghi', birthYear: 2011));
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    // Bình is already entered in the open kata
    await state.saveRegistrations([
      (const Registration(tournamentId: 't1', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ', category: 'Kata cá nhân'), null),
    ]);
    await tester.pumpAndSettle();

    final open = find.byKey(const ValueKey('registration-grid'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Đăng ký theo bảng'), findsOneWidget);
    Finder cell(String id, String c) => find.byKey(ValueKey('grid:$id:$c'));
    // each person only gets the individual categories that fit; team categories stay with the form
    expect(cell('a1', 'Kata cá nhân nam'), findsOneWidget);
    expect(cell('a1', 'Kumite cá nhân nữ'), findsNothing);
    expect(cell('a2', 'Kumite cá nhân nữ'), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-done:a2:Kata cá nhân')), findsOneWidget); // entered before: fixed
    expect(cell('a2', 'Kata cá nhân'), findsNothing);
    expect(find.byKey(const ValueKey('grid:a1:Kata đồng đội nam')), findsNothing);
    expect(find.text('Hồ sơ chưa ghi giới tính: cập nhật hồ sơ để đăng ký.'), findsOneWidget);

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(cell('a1', 'Kata cá nhân nam'));
    await tap(cell('a2', 'Kumite cá nhân nữ'));
    // one category at a time, with "Chọn tất cả" for the ones still open in it
    await _pick(tester, find.ancestor(of: find.text('Xem theo nội dung'), matching: find.byType(AppDropdown<String?>)), 'Kata cá nhân');
    expect(find.byKey(const ValueKey('grid-row:a3')), findsNothing); // another club
    expect(find.text('Chọn tất cả 1 người'), findsOneWidget); // An; Bình is entered, the third has no gender
    await tap(find.byKey(const ValueKey('grid-all')));
    expect(find.text('Đăng ký 3 lượt'), findsOneWidget);
    await tap(find.byKey(const ValueKey('grid-save')));

    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('Đã đăng ký 3 lượt cho 2 vận động viên.'), findsOneWidget);
    final entries = {for (final r in repo.registrationList.where((r) => r.tournamentId == 't1')) '${r.fullName}|${r.category}'};
    expect(entries, {
      'Trần Thị Bình|Kata cá nhân',
      'Nguyễn Văn An|Kata cá nhân nam',
      'Nguyễn Văn An|Kata cá nhân',
      'Trần Thị Bình|Kumite cá nhân nữ',
    });
  });

  testWidgets('athletes of the next younger age group may register one group up', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata thiếu niên', 'Kata trẻ'],
      categoryAges: const {
        'Kata thiếu niên': AgeGroup('Thiếu niên', minAge: 12, maxAge: 14),
        'Kata trẻ': AgeGroup('Trẻ', minAge: 15, maxAge: 17),
      },
    );
    repo.athleteList.addAll(const [
      Athlete(id: 'a4', clubId: 'c1', fullName: 'Đỗ Thiếu Niên', birthYear: 2086, gender: 'Nam'),
      Athlete(id: 'a7', clubId: 'c1', fullName: 'Lê Văn Trẻ', birthYear: 2083, gender: 'Nam'),
    ]);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');

    await _pick(tester, _profileField, 'Đỗ Thiếu Niên · 2086');
    expect(_categoryChoices(tester),
        ['Kata thiếu niên · Thiếu niên (12–14 tuổi)', 'Kata trẻ · Trẻ (15–17 tuổi)']);
    await _pick(tester, _profileField, 'Lê Văn Trẻ · 2083');
    expect(_categoryChoices(tester), ['Kata trẻ · Trẻ (15–17 tuổi)']);

    // two groups up: nothing is offered, and the category already chosen is dropped
    await _tickCategory(tester, 'Kata trẻ · Trẻ (15–17 tuổi)');
    await tester.enterText(find.descendant(of: find.widgetWithText(AppTextField, 'Năm sinh *'), matching: find.byType(TextFormField)), '2089');
    await tester.pumpAndSettle();
    expect(_tickedCategories(tester), isEmpty);
    expect(_categoryChoices(tester), isEmpty);
    expect(find.text('Chỉ hiện 0/2 nội dung hợp với nam, sinh năm 2089 (10 tuổi).'), findsOneWidget);

    // one group up can be chosen
    await _pick(tester, _profileField, 'Đỗ Thiếu Niên · 2086');
    await _tickCategory(tester, 'Kata trẻ · Trẻ (15–17 tuổi)');
    expect(_tickedCategories(tester), ['Kata trẻ · Trẻ (15–17 tuổi)']);
  });

  testWidgets('a men\'s or women\'s category is offered only for that gender and fills in a missing one', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân', 'Kumite cá nhân nam'],
      categoryGenders: const {'Kata cá nhân': 'Nữ', 'Kumite cá nhân nam': 'Nam'},
    );
    repo.athleteList.add(const Athlete(id: 'a6', clubId: 'c1', fullName: 'Mai Chưa Rõ', birthYear: 2011)); // no gender yet
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');

    final genderField = find.ancestor(of: find.text('Giới tính *'), matching: find.byType(AppDropdown<String>));

    // the label adds the gender the name does not say; "Kumite cá nhân nam" already says it
    expect(_categoryChoices(tester), ['Kata cá nhân · Nữ', 'Kumite cá nhân nam']);
    await _pick(tester, _profileField, 'Trần Thị Bình · 2012');
    expect(_categoryChoices(tester), ['Kata cá nhân · Nữ']);
    await _pick(tester, _profileField, 'Nguyễn Văn An · 2010');
    expect(_categoryChoices(tester), ['Kumite cá nhân nam']);

    // a profile without a gender sees both, and the category fills the gender in
    await _pick(tester, _profileField, 'Mai Chưa Rõ · 2011');
    expect(_categoryChoices(tester), hasLength(2));
    await _tickCategory(tester, 'Kata cá nhân · Nữ');
    expect(tester.widget<AppDropdown<String>>(genderField).value, 'Nữ');

    // switching to a man drops the women's category
    await _pick(tester, genderField, 'Nam');
    expect(_tickedCategories(tester), isEmpty);
    expect(_categoryChoices(tester), ['Kumite cá nhân nam']);
  });

  testWidgets('an unused account sees a countdown in its last minute, then is signed out', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = DateTime.now();
    final state = AppState(FakeRepository(), idleLimit: const Duration(minutes: 30), clock: () => now);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pump();
    final warning = find.byKey(const ValueKey('idle-warning'));

    now = now.add(const Duration(minutes: 28, seconds: 59));
    await tester.pump(const Duration(seconds: 1));
    expect(warning, findsNothing);

    // the last minute counts down; "Tiếp tục làm việc" (any click or key) starts the clock again
    now = now.add(const Duration(seconds: 31));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Sắp tự đăng xuất sau 30 giây vì không sử dụng.'), findsOneWidget);
    await tester.tap(_button('Tiếp tục làm việc'));
    await tester.pump();
    expect(warning, findsNothing);
    now = now.add(const Duration(minutes: 29));
    await tester.pump(const Duration(seconds: 1));
    expect(state.session.role, SessionRole.club);

    // a full 30 minutes without use: signed out, with the reason on the page
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(state.session.role, SessionRole.none);
    expect(warning, findsNothing);
    expect(find.text('Bạn đã được đăng xuất vì không sử dụng trang trong 30 phút. Vui lòng đăng nhập lại.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // disposes the guard and its timer
  });

  testWidgets('a club borrows another club\'s athlete for one tournament once the home club agrees', (tester) async {
    final repo = FakeRepository();
    const homeEmail = 'center@example.com';
    repo.users[homeEmail] = (null, 'c2', 'Lê Huấn Luyện');
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');

    Finder field(String label) => find.descendant(of: find.widgetWithText(AppTextField, label), matching: find.byType(TextFormField));
    final genderField = find.ancestor(of: find.text('Giới tính *'), matching: find.byType(AppDropdown<String>));
    final submit = find.widgetWithIcon(AppButton, Icons.how_to_reg_outlined);
    Future<void> register() async {
      await _tickCategory(tester, 'Kata cá nhân nam');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }

    // typed in by hand (case and accents aside), a member of Karate Center is refused without a loan
    await _regTab(tester, 'loans');
    expect(find.text('Chưa có phiếu mượn nào.'), findsOneWidget);
    await _regTab(tester, 'form');
    await tester.enterText(field('Họ và tên *'), 'le van CUONG');
    await tester.enterText(field('Năm sinh *'), '2009');
    await _pick(tester, genderField, 'Nam');
    await register();
    expect(find.textContaining('có hồ sơ ở CLB Karate Center'), findsOneWidget);
    expect(repo.registrationList, isEmpty);

    // the club asks Karate Center to lend him for this tournament
    await _regTab(tester, 'loans');
    await tester.ensureVisible(find.text('Xin mượn VĐV'));
    await tester.tap(find.text('Xin mượn VĐV'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('loan-search')), matching: find.byType(TextFormField)), 'Cường');
    await tester.tap(_button('Tìm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lê Văn Cường · 2009 · Nam'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Ghi chú cho CLB gốc (không bắt buộc)'), 'Thiếu người đội Kata');
    await tester.tap(_button('Gửi phiếu mượn'));
    await tester.pumpAndSettle();
    expect(repo.loanList.single.toClubId, 'c1');
    expect(find.text('CLB mình mượn VĐV (1)'), findsOneWidget);
    expect(find.text('Chờ CLB gốc đồng ý'), findsOneWidget);
    expect(find.text('Mượn VĐV (1)'), findsOneWidget);
    // not offered before the home club agrees
    await _regTab(tester, 'form');
    expect(_itemsOf<String?>(tester, _profileField).where((s) => s.contains('Cường')), isEmpty);

    // Karate Center agrees; in this tournament he then competes only for Quang Trung
    await state.signOut();
    await state.signIn(homeEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    await _regTab(tester, 'loans');
    expect(find.text('CLB khác xin mượn VĐV của CLB mình (1)'), findsOneWidget);
    expect(find.text('Ghi chú: Thiếu người đội Kata'), findsOneWidget);
    await tester.ensureVisible(_button('Đồng ý'));
    await tester.tap(_button('Đồng ý'));
    await tester.pumpAndSettle();
    expect(repo.loanList.single.status, LoanStatus.approved);
    expect(find.text('Đã đồng ý'), findsOneWidget);
    await _regTab(tester, 'form');
    await _pick(tester, _profileField, 'Lê Văn Cường · 2009');
    await register();
    expect(find.text('Võ sinh này đã được cho CLB khác mượn trong giải này.'), findsOneWidget);
    expect(repo.registrationList, isEmpty);

    // the borrower picks him from its profile list
    await state.signOut();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    await _pick(tester, _profileField, 'Lê Văn Cường · 2009 · mượn từ Karate Center');
    expect(tester.widget<TextFormField>(field('Họ và tên *')).controller!.text, 'Lê Văn Cường');
    await register();
    expect(find.text('Đã đăng ký Lê Văn Cường – Kata cá nhân nam.'), findsOneWidget);
    final entry = repo.registrationList.single;
    expect((entry.clubId, entry.athleteId), ('c1', 'a3'));

    // a loan in use cannot be withdrawn
    await tester.pump(const Duration(seconds: 5)); // the earlier snackbars go, so the refusal shows at once
    await tester.pumpAndSettle();
    await _regTab(tester, 'loans');
    await tester.ensureVisible(find.widgetWithText(AppOutlineButton, 'Hủy phiếu'));
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy phiếu'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Hủy phiếu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CLB mượn đã đăng ký võ sinh này'), findsOneWidget);
    expect(repo.loanList, hasLength(1));
  });

  testWidgets('registration opens at its start time; staff entries after the deadline are late', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList.add(Tournament(
      id: 't2',
      name: 'Giải mùa hè 2099',
      startDate: DateTime(2099, 7, 1),
      days: 1,
      categories: const ['Kata cá nhân nam'],
      registrationOpensAt: DateTime(2099, 5, 1, 8),
      feeLate: 100000,
    ));
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    final state = await _pump(tester, repo);
    await _openNav(tester, 'Giải đấu');
    expect(find.text('Mở đăng ký từ 01/05/2099 08:00'), findsOneWidget);

    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    Future<void> open(String name) async {
      final card = find.ancestor(of: find.text(name), matching: find.byType(TournamentCard));
      await tester.tap(find.descendant(of: card, matching: find.widgetWithText(AppOutlineButton, 'Xem danh sách')));
      await tester.pumpAndSettle();
    }

    await open('Giải mùa hè 2099');
    expect(find.text('Giải mở đăng ký từ 01/05/2099 08:00.'), findsOneWidget);
    expect(find.widgetWithIcon(AppButton, Icons.how_to_reg_outlined), findsNothing);

    // The federation still enters people after the deadline: late entries when the thư ký giải does it, not
    // when a master does.
    for (final (login, isLate) in [(loginToEmail('tk.giai'), true), (FakeRepository.masterEmail, false)]) {
      await state.signOut();
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      await open('Giải trẻ đã khóa');
      expect(find.textContaining('Đã quá hạn đăng ký: người nhập bây giờ là đăng ký muộn'), isLate ? findsOneWidget : findsNothing);
      expect(find.textContaining('không tính là đăng ký muộn'), isLate ? findsNothing : findsOneWidget);
    }
    expect(find.widgetWithIcon(AppButton, Icons.how_to_reg_outlined), findsOneWidget);
  });

  testWidgets('legal documents are public; masters and the general secretary manage them', (tester) async {
    final repo = FakeRepository();
    repo.legalList.add(const LegalDocument(id: 'l1', title: 'Quyết định thành lập liên đoàn', filePath: 'legal/qd.pdf', fileName: 'qd.pdf'));
    final state = await _pump(tester, repo);
    await _openNav(tester, 'Tổng quan');
    expect(find.text('Hồ sơ pháp lý'), findsOneWidget);
    expect(find.text('Quyết định thành lập liên đoàn'), findsOneWidget);
    final add = _button('Thêm hồ sơ');
    expect(add, findsNothing);

    for (final (login, manages) in [
      (FakeRepository.coachEmail, false),
      (FakeRepository.boardLogin, false),
      (FakeRepository.viewerEmail, true),
      (FakeRepository.masterEmail, true),
    ]) {
      await state.signOut();
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      expect(add, manages ? findsOneWidget : findsNothing, reason: login);
    }
    await state.deleteLegalDocument(repo.legalList.single);
    await tester.pumpAndSettle();
    expect(find.text('Quyết định thành lập liên đoàn'), findsNothing);
    expect(repo.removedDocumentFiles, ['legal/qd.pdf']);
  });

  testWidgets('guide videos: the home button opens "Tổng quan" at the section; only masters add them', (tester) async {
    final repo = FakeRepository();
    repo.guideVideoList.add(
      GuideVideo(id: 'v1', title: 'Đăng ký tài khoản CLB', videoUrl: 'https://youtu.be/dQw4w9WgXcQ', createdAt: DateTime(2026, 12, 9)),
    );
    final state = await _pump(tester, repo, size: const Size(1440, 500));
    final header = find.text('Tài liệu hướng dẫn sử dụng website');
    // opened from the sidebar, the page starts at the top and the section is below the screen
    await _openNav(tester, 'Tổng quan');
    expect(tester.getTopLeft(header).dy, greaterThan(500));
    await _openNav(tester, 'Trang chủ');
    final button = find.byKey(const ValueKey('home-guide-videos'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(state.page, AppPage.overview);
    expect(header, findsOneWidget);
    // scrolled to the section: its title is on screen although the member search and the board come first
    final top = tester.getTopLeft(header).dy;
    expect(top, inInclusiveRange(0, 250), reason: 'section title at $top');
    expect(state.scrollTarget, isNull);

    // anyone watches: a YouTube link plays in a dialog
    await tester.tap(find.byKey(const ValueKey('guide-video:v1')));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Đăng ký tài khoản CLB'), findsOneWidget);
    expect(find.text('https://www.youtube.com/embed/dQw4w9WgXcQ'), findsOneWidget);
    await _closeDialog(tester);

    final add = find.byKey(const ValueKey('guide-video-add'));
    expect(add, findsNothing);
    for (final (login, manages) in [
      (FakeRepository.coachEmail, false),
      (FakeRepository.boardLogin, false),
      (FakeRepository.viewerEmail, false),
      (FakeRepository.presidentLogin, false),
      (FakeRepository.masterEmail, true),
    ]) {
      await state.signOut();
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      if (state.page != AppPage.overview) state.go(AppPage.overview);
      await tester.pumpAndSettle();
      expect(add, manages ? findsOneWidget : findsNothing, reason: login);
    }

    // a master adds a link: a bad one is refused, a good one is listed
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.widgetWithText(AppTextField, 'Tên tài liệu *'), matching: find.byType(TextFormField)),
      'Đăng ký thi đấu',
    );
    await tester.tap(find.byKey(const ValueKey('guide-video-source:link')));
    await tester.pumpAndSettle();
    final link = find.descendant(of: find.byKey(const ValueKey('guide-video-link')), matching: find.byType(TextFormField));
    await tester.enterText(link, 'youtu.be/abc');
    await tester.tap(find.byKey(const ValueKey('guide-video-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đường dẫn cần bắt đầu bằng https://'), findsOneWidget);
    await tester.enterText(link, 'https://www.youtube.com/watch?v=abcdefghijk');
    await tester.tap(find.byKey(const ValueKey('guide-video-save')));
    await tester.pumpAndSettle();
    expect(repo.guideVideoList.map((v) => v.title), ['Đăng ký tài khoản CLB', 'Đăng ký thi đấu']);
    expect(repo.guideVideoList.last.videoUrl, 'https://www.youtube.com/watch?v=abcdefghijk');
    expect(find.text('Đăng ký thi đấu'), findsOneWidget);

    // a new file replaces a link; a link replacing a file deletes that file
    final added = repo.guideVideoList.last;
    await state.saveGuideVideo(added, file: PickedFile(Uint8List(4), 'dang-ky.mp4', 'video/mp4'));
    final withFile = repo.guideVideoList.last;
    expect(withFile.videoUrl, isNull);
    expect(withFile.fileName, 'dang-ky.mp4');
    expect(repo.removedGuideVideoFiles, isEmpty);
    await state.saveGuideVideo(withFile, link: 'https://youtu.be/dQw4w9WgXcQ');
    expect(repo.removedGuideVideoFiles, [withFile.videoPath]);

    // a PDF document: listed with its own icon, and opened in a new tab rather than in a dialog
    await state.saveGuideVideo(
      const GuideVideo(title: 'Hướng dẫn thi thăng đai', sortOrder: 9),
      file: PickedFile(Uint8List(4), 'Huong dan thi thang dai.pdf', 'application/pdf'),
    );
    await tester.pumpAndSettle();
    final pdf = repo.guideVideoList.last;
    expect(pdf.isPdf, isTrue);
    expect(pdf.videoPath, endsWith('.pdf'));
    final pdfRow = find.byKey(ValueKey('guide-video:${pdf.id}'));
    await tester.ensureVisible(pdfRow);
    expect(find.descendant(of: pdfRow, matching: find.byIcon(Icons.picture_as_pdf_outlined)), findsOneWidget);
    expect(find.descendant(of: pdfRow, matching: find.text('Huong dan thi thang dai.pdf · 09/12/2026')), findsOneWidget);
    await tester.tap(pdfRow);
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    await state.deleteGuideVideo(repo.guideVideoList.first);
    await tester.pumpAndSettle();
    expect(find.text('Đăng ký tài khoản CLB'), findsNothing);
  });

  testWidgets('"Giải đấu" has its own guide videos for units outside the federation; masters add them there', (tester) async {
    final repo = FakeRepository();
    final state = await _pump(tester, repo);
    final button = find.byKey(const ValueKey('tournament-guest-videos'));
    // nothing uploaded yet: visitors see no button, a master does
    await _openNav(tester, 'Giải đấu');
    expect(button, findsNothing);
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Đang cập nhật'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('guest-video-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('nút "Tài liệu hướng dẫn cho đơn vị ngoài liên đoàn"'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: find.widgetWithText(AppTextField, 'Tên tài liệu *'), matching: find.byType(TextFormField)),
      'Tạo tài khoản đơn vị ngoài',
    );
    await tester.tap(find.byKey(const ValueKey('guide-video-source:link')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('guide-video-link')), matching: find.byType(TextFormField)),
      'https://youtu.be/dQw4w9WgXcQ',
    );
    await tester.tap(find.byKey(const ValueKey('guide-video-save')));
    await tester.pumpAndSettle();
    expect(repo.guideVideoList.single.placement, GuideVideoPlacement.tournamentGuest);
    expect(find.text('Tạo tài khoản đơn vị ngoài'), findsOneWidget); // listed in the open dialog
    await _closeDialog(tester);

    // "Tổng quan" keeps only its own videos
    state.go(AppPage.overview);
    await tester.pumpAndSettle();
    expect(find.text('Tạo tài khoản đơn vị ngoài'), findsNothing);

    // a visitor gets the button, and the only video plays at once
    await state.signOut();
    await tester.pumpAndSettle();
    await _openNav(tester, 'Giải đấu');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Tạo tài khoản đơn vị ngoài'), findsOneWidget);
    expect(find.text('https://www.youtube.com/embed/dQw4w9WgXcQ'), findsOneWidget);
  });

  testWidgets('one athlete is entered in several individual categories at once; a team category stands alone', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nam', 'Kata đồng đội'],
      categoryKinds: const {'Kata đồng đội': CategoryKind.team4},
    );
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await _openNav(tester, 'Giải đấu');
    final submit = find.widgetWithIcon(AppButton, Icons.how_to_reg_outlined);
    Future<void> register() async {
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }

    // nothing ticked is refused
    await _pick(tester, _profileField, 'Nguyễn Văn An · 2010');
    await register();
    expect(find.text('Vui lòng chọn ít nhất một nội dung.'), findsOneWidget);

    // two individual categories: two entries with the same details
    await _tickCategory(tester, 'Kata cá nhân nam');
    expect(find.text('Vui lòng chọn ít nhất một nội dung.'), findsNothing);
    await _tickCategory(tester, 'Kumite cá nhân nam');
    expect(find.textContaining('Đã chọn 2 nội dung'), findsOneWidget);
    await register();
    expect(find.text('Đã đăng ký Nguyễn Văn An vào 2 nội dung: Kata cá nhân nam; Kumite cá nhân nam.'), findsOneWidget);
    expect([for (final r in repo.registrationList) (r.fullName, r.athleteId, r.category)], [
      ('Nguyễn Văn An', 'a1', 'Kata cá nhân nam'),
      ('Nguyễn Văn An', 'a1', 'Kumite cá nhân nam'),
    ]);
    expect(_tickedCategories(tester), isEmpty);

    // categories he is already in are skipped, and refused when nothing new is left
    await _pick(tester, _profileField, 'Nguyễn Văn An · 2010');
    await _tickCategory(tester, 'Kata cá nhân nam');
    await register();
    expect(find.text('Nguyễn Văn An đã được đăng ký nội dung này trong giải.'), findsOneWidget);
    expect(repo.registrationList, hasLength(2));

    // a team category is picked alone and opens the team form; an individual one closes it again
    await _tickCategory(tester, 'Kata đồng đội');
    expect(_tickedCategories(tester), ['Kata đồng đội']);
    expect(find.text('Đăng ký nội dung đồng đội'), findsOneWidget);
    await _tickCategory(tester, 'Kumite cá nhân nam');
    expect(_tickedCategories(tester), ['Kumite cá nhân nam']);
    expect(find.text('Đăng ký vận động viên'), findsOneWidget);
  });

  testWidgets('board profiles: photo, birth year and workplace for all, phone from Trưởng CLB, the rest for keepers', (tester) async {
    final repo = FakeRepository();
    repo.boardList
      ..clear()
      ..addAll(const [
        BoardMember(
          id: 'b1',
          fullName: 'Nguyễn Chủ Tịch',
          title: 'Chủ tịch',
          workplace: 'Sở VHTTDL',
          birthYear: 1970,
          residence: 'Phường Lâm Viên - Đà Lạt',
          phone: '0900 000 001',
          qualification: 'Cử nhân TDTT',
        ),
        BoardMember(id: 'b2', fullName: 'Lý Kiểm Tra', title: 'Trưởng ban Kiểm tra'),
        BoardMember(id: 'b3', fullName: 'Mai Kế Toán', title: 'Kế toán'),
      ]);
    final state = await _pump(tester, repo);
    await _openNav(tester, 'Tổng quan');
    // one button per position someone holds; nobody is vice-president or general secretary yet
    for (final label in ['CHỦ TỊCH LIÊN ĐOÀN', 'KẾ TOÁN LIÊN ĐOÀN', 'BAN KIỂM TRA']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['PHÓ CHỦ TỊCH LIÊN ĐOÀN', 'TỔNG THƯ KÝ LIÊN ĐOÀN']) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('Mai Kế Toán'), findsNothing); // lists open on a click
    await _openBoardGroup(tester, 'KẾ TOÁN LIÊN ĐOÀN');
    await _openBoardGroup(tester, 'BAN KIỂM TRA');
    expect(find.text('Mai Kế Toán'), findsOneWidget);
    expect(find.text('Lý Kiểm Tra'), findsOneWidget);
    expect(find.text('Trưởng ban Kiểm tra'), findsOneWidget);
    await _openBoardGroup(tester, 'CHỦ TỊCH LIÊN ĐOÀN');
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch'); // a click on the name opens the full profile in a dialog
    expect(find.textContaining('Sở VHTTDL', findRichText: true), findsWidgets); // workplace and birth year for everyone
    expect(find.textContaining('1970', findRichText: true), findsWidgets);
    expect(find.text('0900 000 001', findRichText: true), findsNothing);
    expect(find.textContaining('Lâm Viên', findRichText: true), findsNothing);
    expect(find.textContaining('chỉ với Master'), findsNothing); // no line about who may see what
    await _closeDialog(tester);
    expect(find.byKey(const ValueKey('board-profile:Nguyễn Chủ Tịch')), findsNothing);

    await state.signIn(FakeRepository.coachEmail, FakeRepository.password); // HLV
    await tester.pumpAndSettle();
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch', group: 'CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.textContaining('0900 000 001', findRichText: true), findsNothing);
    expect(find.textContaining('Cử nhân TDTT', findRichText: true), findsNothing);
    await _closeDialog(tester);

    repo.positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
    await state.signOut();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch', group: 'CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.textContaining('0900 000 001', findRichText: true), findsOneWidget);
    // the Trưởng CLB sees the phone, not the rest
    expect(find.textContaining('Cử nhân TDTT', findRichText: true), findsNothing);
    expect(find.textContaining('Lâm Viên', findRichText: true), findsNothing);
    await _closeDialog(tester);

    // Masters, the general secretary and the accountant see everything.
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    await state.signOut();
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Tổng quan');
    // those who keep the board see every standard position, held or not
    expect(find.text('PHÓ CHỦ TỊCH LIÊN ĐOÀN'), findsOneWidget);
    expect(find.text('TỔNG THƯ KÝ LIÊN ĐOÀN'), findsOneWidget);
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch', group: 'CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.textContaining('0900 000 001', findRichText: true), findsOneWidget);
    expect(find.textContaining('Cử nhân TDTT', findRichText: true), findsOneWidget);
    expect(find.textContaining('Lâm Viên', findRichText: true), findsOneWidget);
    await _closeDialog(tester);

    // The chủ tịch sees everything too, but neither edits nor exports the board.
    await state.signOut();
    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Tổng quan');
    expect(find.text('Bấm vào chức vụ để xem danh sách, bấm vào tên để xem hồ sơ đầy đủ.'), findsOneWidget);
    expect(find.widgetWithText(AppOutlineButton, 'Quản lý BCH'), findsNothing);
    expect(find.text('Xuất danh sách'), findsNothing);
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch', group: 'CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.textContaining('0900 000 001', findRichText: true), findsOneWidget);
    expect(find.textContaining('Cử nhân TDTT', findRichText: true), findsOneWidget);
    expect(find.textContaining('Lâm Viên', findRichText: true), findsOneWidget);
    await _closeDialog(tester);

    // Other staff (BCH) see the phone only.
    await state.signOut();
    await state.signIn(FakeRepository.boardLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Tổng quan');
    await _openBoardMember(tester, 'Nguyễn Chủ Tịch', group: 'CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.textContaining('0900 000 001', findRichText: true), findsOneWidget);
    expect(find.textContaining('Cử nhân TDTT', findRichText: true), findsNothing);
    await _closeDialog(tester);
  });

  testWidgets('the general secretary keeps the board: personal details, commune picker, export', (tester) async {
    final repo = FakeRepository();
    repo.boardList.clear();
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final state = await _pump(tester, repo);
    await state.signIn(FakeRepository.viewerEmail, FakeRepository.password); // tổng thư ký
    await tester.pumpAndSettle();
    expect(state.canManageBoard, isTrue);
    await _openNav(tester, 'Tổng quan');
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý BCH'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Thêm thành viên BCH'));
    await tester.pumpAndSettle();

    final dialog = find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Thêm thành viên Ban chấp hành');
    Finder field(String label) =>
        find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(AppField)), matching: find.byType(TextFormField));
    await tester.enterText(field('Họ và tên *'), 'Trần Phó Chủ Tịch');
    await tester.enterText(field('Năm sinh'), '1972');
    await tester.enterText(field('Dân tộc'), 'Kinh');
    await tester.enterText(field('Tôn giáo'), 'Không');
    await tester.enterText(field('Trình độ văn hóa'), '12/12');
    await tester.enterText(field('Nghề nghiệp'), 'Giáo viên');
    final titleField = find.descendant(of: dialog, matching: find.byType(DropdownButtonFormField<String>));
    await tester.ensureVisible(titleField);
    await tester.pumpAndSettle();
    await tester.tap(titleField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phó Chủ tịch Liên đoàn').last);
    await tester.pumpAndSettle();
    // searchable pickers: accents are optional
    await tester.tap(find.text('Chọn tỉnh, thành phố'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'nghe an');
    await tester.pumpAndSettle();
    expect(find.text('1 kết quả'), findsOneWidget);
    await tester.tap(find.text('Tỉnh Nghệ An'));
    await tester.pumpAndSettle();
    // the residence: the province first, then its communes only
    expect(find.text('Chọn xã, phường, đặc khu'), findsNothing);
    final province = find.byKey(const ValueKey('residence-province'));
    Future<void> pickProvince(String query, String name) async {
      await tester.ensureVisible(province);
      await tester.tap(province);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, query);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, name));
      await tester.pumpAndSettle();
    }

    await pickProvince('ha noi', 'Thành phố Hà Nội');
    await tester.tap(find.text('Chọn xã, phường, đặc khu'));
    await tester.pumpAndSettle();
    expect(find.text('126 kết quả'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'ba dinh');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phường Ba Đình'));
    await tester.pumpAndSettle();
    // another province drops the commune
    await tester.tap(find.descendant(of: province, matching: find.byTooltip('Bỏ chọn')));
    await tester.pumpAndSettle();
    expect(find.text('Phường Ba Đình'), findsNothing);
    await pickProvince('lam dong', 'Tỉnh Lâm Đồng');
    await tester.ensureVisible(find.text('Chọn xã, phường, đặc khu'));
    await tester.tap(find.text('Chọn xã, phường, đặc khu'));
    await tester.pumpAndSettle();
    expect(find.text('124 kết quả'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'xuan huong');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phường Xuân Hương - Đà Lạt'));
    await tester.pumpAndSettle();
    // "Ban Thường vụ" is joined to the title, and the switch says how it will read
    final standing = find.byKey(const ValueKey('board-standing'));
    await tester.ensureVisible(standing);
    await tester.tap(standing);
    await tester.pumpAndSettle();
    expect(find.text('Cửa sổ thông tin ghi chức vụ: Phó Chủ tịch Liên đoàn – Ban Thường vụ.'), findsOneWidget);
    await tester.tap(find.descendant(of: dialog, matching: _button('Lưu')));
    await tester.pumpAndSettle();
    final saved = repo.boardList.single;
    expect(saved.standingCommittee, isTrue);
    expect(saved.birthYear, 1972);
    expect(saved.hometown, 'Tỉnh Nghệ An');
    expect(saved.residence, 'Phường Xuân Hương - Đà Lạt, Tỉnh Lâm Đồng');
    expect(saved.ethnicity, 'Kinh');
    expect(saved.group, BoardGroup.viceChairman);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // The public list shows name, birth year and workplace; the residence stays for the keepers.
    await state.signOut();
    await tester.pumpAndSettle();
    await _openNav(tester, 'Tổng quan');
    if (find.text('Trần Phó Chủ Tịch').evaluate().isEmpty) await _openBoardGroup(tester, 'PHÓ CHỦ TỊCH LIÊN ĐOÀN');
    expect(find.text('Năm sinh 1972'), findsOneWidget);
    expect(find.textContaining('Xuân Hương'), findsNothing);
    await _openBoardMember(tester, 'Trần Phó Chủ Tịch');
    expect(find.textContaining('Kinh', findRichText: true), findsNothing);
    expect(find.textContaining('Phó Chủ tịch Liên đoàn – Ban Thường vụ', findRichText: true), findsOneWidget);
    expect(find.text('Xuất danh sách'), findsNothing);
    await _closeDialog(tester);

    // The accountant keeps the board too and exports it with the chosen columns.
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Tổng quan');
    expect(state.canManageBoard, isTrue);
    expect(find.text('Quản lý BCH'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Xuất danh sách'));
    await tester.pumpAndSettle();
    expect(find.text('Xuất danh sách Ban chấp hành'), findsOneWidget);
    await tester.tap(find.text('Bỏ chọn tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quê quán'));
    await tester.tap(find.text('Năm sinh'));
    await tester.pumpAndSettle();
    final table = boardExport(state.board, {BoardExportField.hometown, BoardExportField.birthYear});
    expect([for (final c in table.columns) c.title], ['STT', 'Họ và tên', 'Năm sinh', 'Quê quán']);
    expect(table.rows.single, [1, 'Trần Phó Chủ Tịch', 1972, 'Tỉnh Nghệ An']);
  });

  testWidgets('a thư ký giải bound to one tournament manages only that tournament', (tester) async {
    final repo = FakeRepository();
    final login = loginToEmail('tk.giai');
    repo.users[login] = (StaffRole.tournamentSecretary, null, null);
    repo.staffTournaments[login] = 't1';
    final state = await _pump(tester, repo);
    await state.signIn('tk.giai', FakeRepository.password);
    expect(state.canManageTournament('t1'), isTrue);
    expect(state.canManageTournament('t0'), isFalse);
    expect(state.canCreateTournaments, isFalse);
    expect(state.canViewProfiles, isFalse);

    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
    await tester.pumpAndSettle();
    final rows = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow');
    expect(rows, findsOneWidget);
    expect(find.descendant(of: rows, matching: find.text('Giải vô địch các CLB năm 2099')), findsOneWidget);
    expect(find.descendant(of: rows, matching: find.text('Xóa')), findsNothing);
  });

  testWidgets('the thư ký giải grants view or edit per tournament; fees stay with owners', (tester) async {
    final repo = FakeRepository();
    repo.tournamentList[0] = Tournament(
      id: 't1',
      name: 'Giải vô địch các CLB năm 2099',
      startDate: DateTime(2099, 3, 12),
      days: 2,
      categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ'],
      feeIndividual1: 200000,
    );
    repo.registrationList.add(const Registration(
      id: 'r1',
      tournamentId: 't1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
    ));
    final accountant = loginToEmail('ketoan');
    repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
    repo.users[accountant] = (StaffRole.accountant, null, null);
    final state = await _pump(tester, repo);
    Finder rows() => find.byWidgetPredicate((w) => w.runtimeType.toString() == '_TournamentRow');
    Future<void> openTournamentsTab() async {
      await _openNav(tester, 'Quản trị viên');
      await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Giải đấu')).first);
      await tester.pumpAndSettle();
    }

    // Without a grant the accountant controls the fees, and nothing else of the tournament.
    await state.signIn('ketoan', FakeRepository.password);
    expect(state.hasTournamentAccess, isFalse);
    expect(state.canViewTournament('t1'), isFalse);
    expect(state.onlyFeesOf('t1'), isTrue);
    await openTournamentsTab();
    expect(find.descendant(of: rows().first, matching: find.text('Lệ phí')), findsOneWidget);
    for (final hidden in ['Quyền truy cập', 'Xuất danh sách', 'Xuất thẻ', 'Kết quả & trao huy chương', 'Chỉnh sửa', 'Xóa']) {
      expect(find.descendant(of: rows(), matching: find.text(hidden)), findsNothing);
    }
    expect(find.textContaining('Danh sách tổng đăng ký'), findsNothing);
    await state.signOut();

    // An unbound thư ký giải owns every tournament: fees and grants included.
    await state.signIn('tk.giai', FakeRepository.password);
    expect(state.canCreateTournaments, isTrue);
    expect(state.canConfirmFeesOf('t1'), isTrue);
    await openTournamentsTab();
    final first = rows().first;
    expect(find.descendant(of: first, matching: find.text('Lệ phí')), findsOneWidget);
    await tester.ensureVisible(find.descendant(of: first, matching: find.text('Quyền truy cập')));
    await tester.tap(find.descendant(of: first, matching: find.text('Quyền truy cập')));
    await tester.pumpAndSettle();
    final dialog = find.byType(TournamentAccessDialog);
    expect(find.descendant(of: dialog, matching: find.text('tk.giai')), findsNothing);
    final row = find.ancestor(of: find.descendant(of: dialog, matching: find.text('ketoan')), matching: find.byType(Wrap)).first;
    await tester.tap(find.descendant(of: row, matching: find.byType(DropdownButtonFormField<TournamentAccessLevel?>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chỉ xem').last);
    await tester.pumpAndSettle();
    expect(repo.tournamentGrants[accountant], {'t1': TournamentAccessLevel.view});
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();
    await state.signOut();

    // View: the granted tournament's entries and cards, no changes; the fees stay.
    await state.signIn('ketoan', FakeRepository.password);
    expect(state.canViewTournament('t1'), isTrue);
    expect(state.canViewTournament('t0'), isFalse);
    expect(state.canManageTournament('t1'), isFalse);
    expect(state.canConfirmFeesOf('t1'), isTrue);
    expect(state.ownsTournament('t1'), isFalse);
    expect(state.registrations, hasLength(1));
    await openTournamentsTab();
    expect(find.descendant(of: rows(), matching: find.text('Quyền của bạn: Chỉ xem')), findsOneWidget);
    for (final hidden in ['Quyền truy cập', 'Chỉnh sửa', 'Xóa']) {
      expect(find.descendant(of: rows(), matching: find.text(hidden)), findsNothing);
    }
    expect(find.descendant(of: rows(), matching: find.text('Xuất thẻ')), findsOneWidget);
    await state.signOut();

    // Edit: the tournament's settings without the fee fields; the fees are kept.
    await state.signIn('tk.giai', FakeRepository.password);
    await state.setTournamentAccess('t1', 'u-$accountant', TournamentAccessLevel.edit);
    await state.signOut();
    await state.signIn('ketoan', FakeRepository.password);
    expect(state.canManageTournament('t1'), isTrue);
    expect(state.canGrantTournament('t1'), isFalse);
    await openTournamentsTab();
    await tester.tap(find.descendant(of: rows(), matching: find.text('Chỉnh sửa')));
    await tester.pumpAndSettle();
    expect(find.text('Chỉnh sửa giải đấu'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tournament-step:fees')));
    await tester.pumpAndSettle();
    expect(find.text('Giấy chứng nhận'), findsOneWidget);
    expect(find.text('Lệ phí thi đấu (đồng; để trống nếu không thu)'), findsNothing);
    expect(find.text('Lệ phí của giải do admin Liên đoàn và thư ký giải đặt.'), findsOneWidget);
    await tester.ensureVisible(_button('Lưu thay đổi'));
    await tester.tap(_button('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(repo.tournamentList.singleWhere((t) => t.id == 't1').feeIndividual1, 200000);
  });

  testWidgets('the accountant verifies a Trưởng CLB profile; the first club then opens the club pages', (tester) async {
    final repo = FakeRepository()..requireProfiles = true;
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final head = loginToEmail('truong.moi');
    repo.users[head] = (null, null, 'Lê Văn Trưởng');
    repo.positions[head] = MemberPosition.clubHead;
    final state = await _pump(tester, repo);
    await state.signIn('truong.moi', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubless, isTrue);
    PickedFile file(String name) => PickedFile(Uint8List(4), name, name.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg');
    await state.saveMyProfile(
      const AccountProfile(userId: '', fullName: 'Lê Văn Trưởng', birthYear: 1978, phone: '0912345678'),
      portrait: PickedImage(Uint8List(4), 'image/jpeg'),
      papers: {
        ProfileFile.idFront: file('truoc.jpg'),
        ProfileFile.idBack: file('sau.jpg'),
        ProfileFile.application: file('don.pdf'),
        ProfileFile.decision: file('qd.pdf'),
      },
    );
    final decision = state.myProfile!.files[ProfileFile.decision]!;

    // The accountant verifies the profile in "Xác thực Trưởng CLB".
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    // "Việc cần xử lý" names it and opens its tab
    expect(find.byKey(const ValueKey('admin-todo:head-profiles')), findsOneWidget);
    expect(find.text('1 hồ sơ Trưởng CLB chờ xác thực', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('admin-todo-open:head-profiles')));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ Trưởng CLB chờ xác thực (1)'), findsOneWidget);
    expect(find.text('Quyết định thành lập CLB'), findsWidgets); // the papers side by side
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Xác thực hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppDialog), matching: _button('Xác thực')));
    await tester.pumpAndSettle();
    // the message to send the Trưởng CLB comes up by itself
    expect(find.byKey(const ValueKey('head-message-dialog')), findsOneWidget);
    expect(find.textContaining('rồi thêm câu lạc bộ của mình'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ Trưởng CLB chờ xác thực (0)'), findsOneWidget);
    expect(repo.profiles['u-$head']!.status, ProfileStatus.approved);
    expect(find.byKey(const ValueKey('admin-todo:head-profiles')), findsNothing);

    // The Trưởng CLB adds the first club with the decision sent in the profile.
    await state.signIn('truong.moi', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.textContaining('Hồ sơ đã được liên đoàn xác thực'), findsOneWidget);
    expect(find.text('Thêm câu lạc bộ thứ nhất'), findsOneWidget);
    expect(find.text('Dùng quyết định thành lập đã gửi trong hồ sơ'), findsOneWidget);
    final name = find.descendant(of: find.widgetWithText(AppTextField, 'Tên câu lạc bộ *'), matching: find.byType(TextFormField));
    await tester.ensureVisible(name);
    await tester.enterText(name, 'CLB Karate Đà Lạt');
    await tester.ensureVisible(find.byKey(const ValueKey('head-club-commune')));
    await tester.tap(find.byKey(const ValueKey('head-club-commune')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kLamDongCommunes.first).last);
    await tester.pumpAndSettle();
    await tester.tap(_button('Gửi xác thực'));
    await tester.pumpAndSettle();
    expect(state.headClubs.single.pending, isTrue);
    expect(state.headClubs.single.decisionPath, decision);
    expect(repo.uploadedProfileFiles, hasLength(5)); // no new upload for the first club
    expect(find.text('Chờ xác thực'), findsOneWidget);

    // The accountant approves the club, which confirms its founding decision.
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Xác thực Trưởng CLB')).first);
    await tester.pumpAndSettle();
    expect(find.text('Câu lạc bộ chờ xác thực (1)'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Xác thực'));
    await tester.pumpAndSettle();
    expect(find.text('Tên câu lạc bộ mới *'), findsOneWidget); // no club with that name yet
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: _button('Xác thực')));
    await tester.pumpAndSettle();
    if (find.byKey(const ValueKey('head-message-dialog')).evaluate().isNotEmpty) {
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Câu lạc bộ chờ xác thực (0)'), findsOneWidget);
    expect(find.text('Quyết định thành lập chờ xác nhận (0)'), findsOneWidget);

    // Back as the Trưởng CLB: the account works on its first club and every club page opens.
    await state.signIn('truong.moi', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubless, isFalse);
    expect(state.isClubHead, isTrue);
    expect(state.profileGate, isFalse);
    expect(state.session.club?.clubName, 'CLB Karate Đà Lạt');
    expect(state.headClubs.single.decisionConfirmed, isTrue);
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Hồ sơ thành viên')), findsOneWidget);
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Hồ sơ của tôi')), findsOneWidget);

    // Changing the name sends the profile back for review; the club keeps working.
    await state.saveMyProfile(state.myProfile!.withFiles(
      portraitPath: state.myProfile!.portraitPath,
      files: state.myProfile!.files,
      qualificationPaths: const [],
    ));
    expect(state.myProfile!.status, ProfileStatus.approved); // nothing changed
    final renamed = AccountProfile.fromJson({...state.myProfile!.toJson(), 'user_id': 'u-$head', 'full_name': 'Lê Văn Trưởng Mới'});
    await state.saveMyProfile(renamed);
    expect(state.myProfile!.status, ProfileStatus.pending);
    expect(state.profileGate, isFalse);
  });

  testWidgets('the accountant approves a typed-in club; the Trưởng CLB switches to it', (tester) async {
    final repo = FakeRepository();
    repo.addClubHead('truong.clb', 'c2', 'Lê Văn Trưởng');
    repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
    final state = await _pump(tester, repo);

    // A coach (HLV) has a single club: no club switch.
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubHead, isFalse);
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Câu lạc bộ của tôi')), findsNothing);

    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.isClubHead, isTrue);
    await state.addHeadClub('CLB Karate Đà Lạt', file: PickedFile(Uint8List(4), 'qd.jpg', 'image/jpeg'));
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Câu lạc bộ của tôi')));
    await tester.pumpAndSettle();
    expect(find.text('CLB Karate Đà Lạt'), findsOneWidget);
    expect(find.text('Chờ xác thực'), findsOneWidget);
    expect(find.text('Đang làm việc'), findsOneWidget);
    expect(find.text('Chuyển sang CLB này'), findsNothing); // not approved yet
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // The accountant reviews it in "Quản trị viên"; the president only views.
    await state.signIn('ketoan', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    expect(state.canReviewHeadClubs, isTrue);
    await tester.tap(find.descendant(of: find.byType(AdminPage), matching: find.text('Xác thực Trưởng CLB')).first);
    await tester.pumpAndSettle();
    expect(find.text('Câu lạc bộ chờ xác thực (1)'), findsOneWidget);
    expect(find.text('CLB Karate Đà Lạt'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Xác thực'));
    await tester.pumpAndSettle();
    expect(find.text('Tên câu lạc bộ mới *'), findsOneWidget); // no club with that name yet
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: _button('Xác thực')));
    await tester.pumpAndSettle();
    if (find.byKey(const ValueKey('head-message-dialog')).evaluate().isNotEmpty) {
      await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Câu lạc bộ chờ xác thực (0)'), findsOneWidget);
    expect(repo.clubList.any((c) => c.name == 'CLB Karate Đà Lạt'), isTrue);

    await state.signIn(FakeRepository.presidentLogin, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canViewHeadClubs, isTrue);
    expect(state.canReviewHeadClubs, isFalse);

    // Back as the Trưởng CLB: the club name of the club bar is a dropdown of their clubs.
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Hồ sơ thành viên');
    expect(find.text('Lê Văn Cường'), findsOneWidget); // a member of c2
    await tester.tap(find.byTooltip('Chọn câu lạc bộ'));
    await tester.pumpAndSettle();
    expect(find.text('Câu lạc bộ của tôi…'), findsOneWidget);
    await tester.tap(find.text('CLB Karate Đà Lạt').last);
    await tester.pumpAndSettle();
    expect(state.session.club?.clubName, 'CLB Karate Đà Lạt');
    expect(state.headClubs.first.clubName, 'CLB Karate Đà Lạt');
    expect(find.text('Lê Văn Cường'), findsNothing); // a member of the previous club (c2)

    // "Thêm CLB mới" opens only the form for one more club.
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Thêm CLB mới'));
    await tester.pumpAndSettle();
    expect(find.text('Thêm câu lạc bộ mới'), findsOneWidget);
    expect(find.text('Đang làm việc'), findsNothing); // no club list in this dialog
    expect(find.text('Tên câu lạc bộ *'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();

    // An HLV account has neither the dropdown nor "Thêm CLB mới".
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Chọn câu lạc bộ'), findsNothing);
    expect(find.text('Thêm CLB mới'), findsNothing);
    expect(find.text('Quang Trung Karate'), findsWidgets);
  });

  testWidgets('a Trưởng CLB makes the HLV and trợ giảng accounts, who fill their profile first', (tester) async {
    final repo = FakeRepository();
    repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    final state = await _pump(tester, repo);

    // The general secretary sees only "Trưởng CLB & CLB", read-only and without the codes.
    await state.signIn(FakeRepository.viewerEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canViewClubPeople, isTrue);
    expect(state.canReviewHeadClubs, isFalse);
    await _openNav(tester, 'Quản trị viên');
    await tester.tap(find.text('CLB & tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Trưởng CLB & câu lạc bộ (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('clubs-view:accounts')), findsNothing);
    expect(find.textContaining('Mã Trưởng CLB ('), findsNothing);

    // The Trưởng CLB creates the trợ giảng account of the club.
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Câu lạc bộ của tôi')));
    await tester.pumpAndSettle();
    expect(find.text('HLV: Phạm Huấn Luyện'), findsOneWidget); // the coach account of c1
    expect(find.text('Trợ giảng: chưa có tài khoản'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Tạo tài khoản Trợ giảng'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AppDialog).last, matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'Trần Trợ Giảng');
    await tester.enterText(fields.at(1), '0911222333');
    await tester.enterText(fields.at(2), 'Có Dấu');
    await tester.enterText(fields.at(3), 'matkhau123');
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tên đăng nhập gồm 3–32 ký tự'), findsOneWidget);
    await tester.enterText(fields.at(2), 'tg.quangtrung');
    await tester.tap(_button('Tạo tài khoản'));
    await tester.pumpAndSettle();
    final tg = loginToEmail('tg.quangtrung');
    expect(repo.users[tg]?.$2, 'c1');
    expect(repo.positions[tg], MemberPosition.assistant);
    expect(find.text('Trợ giảng: Trần Trợ Giảng'), findsOneWidget);
    // one HLV and one trợ giảng per club
    await expectLater(
      state.createClubStaff(
        clubId: 'c1',
        position: MemberPosition.assistant,
        username: 'tg.hai',
        password: 'matkhau123',
        fullName: 'Người Thứ Hai',
        phone: '0911222334',
      ),
      throwsA(isA<AppException>()),
    );
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng').last);
    await tester.pumpAndSettle();

    // The trợ giảng signs in: the profile page comes first, without papers and without review.
    repo.requireProfiles = true;
    await state.signIn('tg.quangtrung', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.profileGate, isTrue);
    expect(find.text('Giấy tờ gửi liên đoàn'), findsNothing);
    final form = find.descendant(of: find.byType(OwnProfileForm), matching: find.byType(TextFormField));
    expect(tester.widget<TextFormField>(form.at(0)).controller!.text, 'Trần Trợ Giảng');
    await tester.enterText(form.at(1), '1995');
    await tester.enterText(form.at(2), '0911222333');
    // three steps without papers, and no "Lưu tạm": the profile works as soon as it is saved
    expect(find.byKey(const ValueKey('profile-step:papers')), findsNothing);
    expect(find.byKey(const ValueKey('profile-keep')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-step:review')));
    await tester.pumpAndSettle();
    expect(find.text('Đã đủ để gửi'), findsOneWidget);
    await tester.ensureVisible(_button('Lưu hồ sơ'));
    await tester.tap(_button('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    expect(state.myProfile?.status, isNull);
    expect(state.profileGate, isFalse);
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Hồ sơ thành viên')), findsOneWidget);

    // The Trưởng CLB sees that profile, gives a new password and removes the account.
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    final person = state.myClubStaff.firstWhere((p) => p.position == MemberPosition.assistant);
    expect(person.profile?.birthYear, 1995);
    await state.resetClubStaffPassword(person.userId, 'moi-mat-khau');
    expect(repo.staffPasswords[tg], 'moi-mat-khau');
    await state.removeClubStaff(person.userId);
    expect(repo.users.containsKey(tg), isFalse);
    expect(state.myClubStaff.where((p) => p.position == MemberPosition.assistant), isEmpty);

    // The board (BCH) and club accounts never get the list.
    for (final login in [FakeRepository.boardLogin, 'truong.clb']) {
      await state.signIn(login, FakeRepository.password);
      await tester.pumpAndSettle();
      expect(state.canViewClubPeople, isFalse);
      expect(state.clubPeople, isEmpty);
    }
  });

  testWidgets('a master makes a Trưởng CLB VIP: the club takes attendance, the head keeps tuition', (tester) async {
    final repo = FakeRepository();
    repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
    // training every day, so today is a session
    repo.contactList[0] = repo.contactList[0].copyWith(scheduleSlots: [TrainingSlot(days: const [1, 2, 3, 4, 5, 6, 7], start: 1050, end: 1140)]);
    final state = await _pump(tester, repo);
    final today = toSqlDate(DateTime.now());
    Future<void> tapKey(String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    // Without VIP the Trưởng CLB only learns how to get it; the HLV sees nothing.
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Hồ sơ thành viên');
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý · VIP'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vip-closed')), findsOneWidget);
    await tester.tap(_button('Đóng'));
    await tester.pumpAndSettle();
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(find.textContaining('Quản lý'), findsNothing);

    // Other staff roles have no "Quản lý" either.
    await state.signIn(FakeRepository.viewerEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canOpenManagement, isFalse);

    // A master grants one month on the Trưởng CLB account.
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    await _accountAction(tester, 'u-${loginToEmail('truong.clb')}', 'Kích hoạt VIP');
    expect(find.textContaining('119.000 đ'), findsWidgets);
    await tapKey('vip-save');
    expect(repo.vips.keys, ['u-${loginToEmail('truong.clb')}']);
    expect(find.textContaining('VIP Gói 1 đến'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('account-menu:u-${loginToEmail('truong.clb')}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gia hạn VIP'));
    await tester.pumpAndSettle();
    await tapKey('vip-months:6');
    await tapKey('vip-save');
    expect(repo.vips, hasLength(1));
    // 1 month, then 6 more
    expect(repo.vips.values.single.difference(DateTime.now()).inDays, greaterThan(200));

    // The Trưởng CLB: attendance, tap by tap, then the whole class present.
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Hồ sơ thành viên');
    // the club bar names the account by its username, not the address behind it
    expect(find.textContaining(' · truong.clb'), findsOneWidget);
    expect(find.textContaining('@$kUsernameDomain'), findsNothing);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tester.pumpAndSettle();
    expect(find.text('Quản lý câu lạc bộ'), findsOneWidget);
    expect(find.textContaining('Câu lạc bộ VIP Gói 1 đến'), findsOneWidget);
    expect(find.text('VÕ SINH (2)'), findsOneWidget);
    expect(find.text('Điểm danh'), findsWidgets); // the tab, no longer "Quản lý võ sinh"
    // the schedule is set right here, in a dialog of its own
    await tapKey('attendance-schedule');
    expect(find.byWidgetPredicate((w) => w is AppDialog && w.title == 'Lịch tập'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Hủy'));
    await tester.pumpAndSettle();
    await tapKey('attendance:a1:$today');
    expect(repo.attendanceRows.single.mark, AttendanceMark.present);
    await tapKey('attendance:a1:$today');
    expect(repo.attendanceRows.single.mark, AttendanceMark.excused);
    await tapKey('attendance-day:$today');
    await tester.tap(find.text('Cả lớp có mặt'));
    await tester.pumpAndSettle();
    expect({for (final r in repo.attendanceRows) r.athleteId: r.mark}, {'a1': AttendanceMark.excused, 'a2': AttendanceMark.present});
    final book = await state.loadClubBook('c1');
    final sheet = attendanceExport(state, book, book.currentMonth);
    expect(sheet.rows.map((r) => [r[1], r[4], r[5], r[6], r[7]]), [
      ['Nguyễn Văn An', 1, 0, 1, 0],
      ['Trần Thị Bình', 1, 1, 0, 0],
    ]);
    expect(find.descendant(of: find.byKey(ValueKey('attendance:a1:$today')), matching: find.text('x')), findsOneWidget);

    // a student's name opens their month; the ticks limit the export to the students chosen
    await tester.tap(find.byKey(const ValueKey('attendance-name:a2')));
    await tester.pumpAndSettle();
    expect(find.text('Điểm danh võ sinh'), findsOneWidget);
    expect(find.text('Có mặt: 1'), findsOneWidget);
    expect(find.descendant(of: find.byKey(ValueKey('student-day:$today')), matching: find.text('v')), findsOneWidget);
    expect(_button('Xuất ảnh'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Đóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('attendance-pick:a2')));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 1/2 võ sinh: tệp tải về chỉ gồm những võ sinh này.'), findsOneWidget);
    expect(attendanceExport(state, book, book.currentMonth, only: {'a2'}).rows.map((r) => r[1]), ['Trần Thị Bình']);
    await tester.tap(find.byKey(const ValueKey('attendance-pick-all')));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 2/2 võ sinh: tệp tải về chỉ gồm những võ sinh này.'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Bỏ chọn'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('attendance-picked')), findsNothing);

    // Tuition: a monthly rate, then a 3-month payment at a discount.
    await tester.tap(find.text('Học phí'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đặt học phí'), findsOneWidget);
    await tester.tap(_button('Đặt học phí'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'VD: 300.000'), '300000');
    await tester.tap(_button('Lưu học phí'));
    await tester.pumpAndSettle();
    expect(find.text('Học phí: 300.000 đ/tháng'), findsOneWidget);
    expect(find.text('600.000 đ'), findsNWidgets(2)); // due and unpaid: two students, this month
    await tester.ensureVisible(find.byTooltip('Ghi nhận đóng học phí').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ghi nhận đóng học phí').first);
    await tester.pumpAndSettle();
    expect(find.text('300.000'), findsWidgets); // suggested by the rate
    await tester.tap(find.text('3 tháng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Theo đơn giá: 900.000 đ'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextFormField)).first, '800000');
    await tester.tap(_button('Lưu khoản đóng'));
    await tester.pumpAndSettle();
    expect([repo.paymentRows.single.athleteId, repo.paymentRows.single.months, repo.paymentRows.single.amount], ['a1', 3, 800000]);
    expect(find.text('300.000 đ'), findsOneWidget); // only a2 still owes
    expect(find.text('1 võ sinh còn nợ'), findsOneWidget);

    // The HLV of the VIP club takes attendance but has no tuition tab.
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Hồ sơ thành viên');
    await tester.tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tester.pumpAndSettle();
    expect(find.text('VÕ SINH (2)'), findsOneWidget);
    expect(find.text('Học phí'), findsNothing);
    expect(state.canManageTuition, isFalse);

    // The master ends the VIP: the page closes for the club.
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    await _openNav(tester, 'Quản trị viên');
    await _accountAction(tester, 'u-${loginToEmail('truong.clb')}', 'Hủy VIP');
    await tester.tap(_button('Hủy VIP'));
    await tester.pumpAndSettle();
    expect(repo.vips, isEmpty);
    await state.signIn('truong.clb', FakeRepository.password);
    await tester.pumpAndSettle();
    expect(state.canOpenManagement, isFalse);
    expect(repo.paymentRows, hasLength(1)); // the data stays
  });

  test('attendance cells: v on green, x on blue, absent without leave o on red, off days grey', () {
    // 1 December 2026 is a Tuesday; sessions on Monday, Wednesday and Friday
    AttendanceEntry mark(String id, int day, AttendanceMark m) => AttendanceEntry(clubId: 'c1', athleteId: id, day: DateTime(2026, 12, day), mark: m);
    final book = ClubBook(
      clubId: 'c1',
      slots: [TrainingSlot(days: const [1, 3, 5], start: 17 * 60 + 30, end: 19 * 60)],
      marks: [mark('a1', 2, AttendanceMark.present), mark('a1', 4, AttendanceMark.excused)],
      offDays: [DateTime(2026, 12, 9)],
      today: DateTime(2026, 12, 11),
    );
    String look(String id, int day) {
      final l = attendanceLook(book, id, DateTime(2026, 12, day));
      final fill = switch (l.fill) {
        UIColor.attendPresent => 'green',
        UIColor.attendExcused => 'blue',
        UIColor.attendAbsent => 'red',
        UIColor.attendOff => 'grey',
        _ => 'plain',
      };
      return '${l.text}/$fill';
    }

    expect([look('a1', 2), look('a1', 4), look('a1', 7), look('a1', 9), look('a1', 11), look('a1', 14)],
        ['v/green', 'x/blue', 'o/red', '/grey', 'o/red', '/plain']);
    expect(look('a3', 7), '/plain'); // never marked: not started yet
  });
}
