import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/app.dart';
import 'package:presentation/screen/profile/own_profile.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/signature_section.dart';

import 'fake_repository.dart';

/// Made-up club, exam and candidates; the demo coach is the club's Trưởng CLB unless [head] is false.
FakeRepository _repo({bool head = true}) {
  final repo = FakeRepository();
  if (head) repo.positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB mẫu',
    examDate: DateTime(2099, 3, 15),
    examTime: '07:30',
    commune: 'Phường Xuân Hương - Đà Lạt',
    location: 'Nhà tập mẫu',
    clubId: 'c1',
  ));
  for (final (i, name) in ['Võ Sinh Một', 'Võ Sinh Hai'].indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: 'c1',
      fullName: name,
      birthYear: 2012 + i,
      gender: 'Nam',
      currentBelt: 'Đai trắng',
      targetBelt: 'Đai vàng',
      createdAt: DateTime(2099, 3, 1, 8, i),
    ));
  }
  return repo;
}

/// A signature on white paper, as a phone would photograph it.
Uint8List _photo() {
  final page = img.Image(width: 400, height: 200)..clear(img.ColorRgb8(240, 238, 232));
  for (var x = 80; x < 320; x++) {
    img.fillCircle(page, x: x, y: 100 + (x % 40) - 20, radius: 2, color: img.ColorRgb8(15, 30, 120));
  }
  return Uint8List.fromList(img.encodeJpg(page));
}

Future<AppState> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(repo);
  await tester.pumpWidget(LienDoanApp(state: state));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  await tester.pumpAndSettle();
  return state;
}

Future<void> _openRequest(WidgetTester tester, AppState state) async {
  state.openExam('e2');
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const ValueKey('exam-request-open')), 300, scrollable: find.byType(Scrollable).first);
  await tester.tap(find.byKey(const ValueKey('exam-request-open')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a Trưởng CLB keeps a signature and may put it on the exam request they send', (tester) async {
    final repo = _repo();
    final state = await _pump(tester, repo);
    expect(state.isClubHead, isTrue);

    // without a signature the request says where to add one
    await _openRequest(tester, state);
    expect(find.byKey(const ValueKey('exam-request-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('exam-request-toggle-hint')), findsOneWidget);
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();

    // "Hồ sơ của tôi" → "Chữ ký": the photo's paper is dropped before it is kept
    showOwnProfileDialog(tester.element(find.byType(Scaffold).first));
    await tester.pumpAndSettle();
    expect(find.byType(OwnProfileView), findsOneWidget);
    expect(find.text('Chưa có chữ ký'), findsOneWidget);
    SignatureSection.debugPick = () async => PickedFile(_photo(), 'chu-ky.jpg', 'image/jpeg');
    addTearDown(() => SignatureSection.debugPick = null);
    await tester.ensureVisible(find.byKey(const ValueKey('signature-upload')));
    await tester.tap(find.byKey(const ValueKey('signature-upload')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('signature-image')), findsOneWidget);
    final kept = img.decodePng(repo.signatures['u-${FakeRepository.coachEmail}']!)!;
    expect(kept.getPixel(0, 0).a, 0, reason: 'the paper is transparent');
    await tester.tap(find.text('Đóng').last);
    await tester.pumpAndSettle();

    // the request offers it, off at first; sending with it says so in the title
    await _openRequest(tester, state);
    final toggle = find.byKey(const ValueKey('exam-request-toggle'));
    expect(toggle, findsOneWidget);
    expect(tester.widget<CheckboxListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(toggle).value, isTrue);
    await tester.tap(find.byKey(const ValueKey('exam-request-send')));
    await tester.pumpAndSettle();
    final sent = repo.documentList.last;
    expect(sent.title, startsWith('Tờ trình tổ chức thi lên đai (bản tự tạo, chữ ký điện tử, 2 võ sinh)'));
  });

  testWidgets('an HLV account sends the request without a signature, and is not offered one', (tester) async {
    final repo = _repo(head: false);
    final state = await _pump(tester, repo);
    expect(state.isClubHead, isFalse);
    await _openRequest(tester, state);
    expect(find.byKey(const ValueKey('exam-request-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('exam-request-toggle-hint')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('exam-request-send')));
    await tester.pumpAndSettle();
    expect(repo.documentList.last.title, startsWith('Tờ trình tổ chức thi lên đai (bản tự tạo, 2 võ sinh)'));
  });
}
