import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/sponsors.dart';

import 'fake_repository.dart';
import 'sponsor_demo.dart';

void main() {
  Finder key(String k) => find.byKey(ValueKey(k));

  test('dates: the first and last day are included', () {
    final s = Sponsor(name: 'x', startsOn: DateTime(2027, 1, 5), endsOn: DateTime(2027, 1, 7));
    expect([4, 5, 7, 8].map((d) => s.visibleAt(DateTime(2027, 1, d, 23, 59))), [false, true, true, false]);
    expect(s.statusAt(DateTime(2027, 1, 4)), 'Chưa tới ngày');
    expect(s.statusAt(DateTime(2027, 1, 8)), 'Hết hạn');
    expect(const Sponsor(name: 'x', shown: false).visibleAt(DateTime(2027)), isFalse);
  });

  _none();

  test('links', () {
    expect(Sponsor.tidyLink('vophuc.example/shop'), 'https://vophuc.example/shop');
    expect(Sponsor.tidyLink('http://a.vn'), 'http://a.vn');
    expect(Sponsor.tidyLink('javascript:alert(1)'), isNull);
    expect(Sponsor.tidyLink('không phải link'), isNull);
  });

  test('a sponsor reads back what it saves', () {
    final s = Sponsor(name: ' A ', endsOn: DateTime(2027, 2, 3), look: SponsorLook.logo);
    final back = Sponsor.fromJson(s.toJson());
    expect(back.name, 'A');
    expect(back.endsOn, DateTime(2027, 2, 3));
    expect(back.startsOn, isNull);
    expect(back.look, SponsorLook.logo);
  });

  for (final width in [390.0, 800.0, 1440.0, 2360.0]) {
    testWidgets('visitors see the banners shown today, at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository();
      repo.sponsorList.addAll([
        ...demoSponsors,
        const Sponsor(id: 'hidden', name: 'Đang chuẩn bị', shown: false, look: SponsorLook.logo),
        Sponsor(id: 'old', name: 'Đã hết hạn', endsOn: DateTime(2020), look: SponsorLook.logo),
      ]);
      final state = AppState(repo);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await tester.pumpAndSettle();
      expect(state.sponsors.map((s) => s.id), ['a', 'b', 'c', 'e']);
      expect(key('sponsors-edit'), findsNothing);
      // right of the news on wide screens, in the page's own column otherwise
      final side = tester.getRect(key('sponsors'));
      expect(side.left > width / 2, width >= 1100);
      // with a wide margin free, they leave the page's own width
      expect(side.left >= tester.getRect(find.text('Lịch sắp tới')).left + 400, width >= 2300);
      // all at once beside the news, in turn on narrower screens; the logo always
      expect(find.text('VÕ PHỤC MẪU MỘT'), findsOneWidget);
      expect(key('sponsor:e'), findsOneWidget);
      expect(find.text('THƯƠNG HIỆU MẪU HAI'), width >= 1100 ? findsOneWidget : findsNothing);
      await tester.pump(const Duration(seconds: kSponsorSeconds));
      expect(find.text('THƯƠNG HIỆU MẪU HAI'), findsOneWidget);
    });

    testWidgets('a master adds, orders and deletes a sponsor, at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository()..sponsorList.add(demoSponsors.first);
      final state = AppState(repo);
      late final Uint8List gi;
      await tester.runAsync(() async => gi = await demoGi());
      final before = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _Picker(gi);
      addTearDown(() => ImagePickerPlatform.instance = before);
      await tester.pumpWidget(LienDoanApp(state: state));
      await state.init();
      await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
      state.go(AppPage.home);
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(key('sponsors-edit'));
      await tap(key('sponsor-add'));
      await tap(key('sponsor-save'));
      expect(find.text('Nhập tên nhà tài trợ.'), findsOneWidget);
      Finder field(String k) => find.descendant(of: key(k), matching: find.byType(TextFormField));
      await tester.enterText(field('sponsor-name'), 'Hãng Mẫu');
      await tester.enterText(field('sponsor-link'), 'hang-mau.example');
      await tap(key('sponsor-save'));
      expect(find.text('Chọn ảnh banner hoặc logo của nhà tài trợ.'), findsOneWidget);
      await tester.ensureVisible(key('sponsor-picture'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(key('sponsor-picture'));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      for (final l in SponsorLook.values) {
        await tap(key('sponsor-look:${l.value}'));
      }
      await tap(key('sponsor-save'));
      final saved = repo.sponsorList.singleWhere((s) => s.name == 'Hãng Mẫu');
      expect(saved.look, SponsorLook.logo);
      expect(saved.shown, isFalse, reason: 'a new one waits for the master');
      expect(key('sponsor-draft:${saved.id}'), findsOneWidget);
      expect(saved.linkUrl, 'https://hang-mau.example');
      expect(saved.picturePath, startsWith('sponsors/'));

      await tap(find.byTooltip('Lên trước').last);
      expect(state.sponsors.first.name, 'Hãng Mẫu');
      await tap(find.byTooltip('Xóa').first);
      await tap(find.text('Xóa').last);
      expect(state.sponsors.map((s) => s.id), ['a']);
      expect(repo.removedPublicImages, [saved.picturePath]);
    });
  }
}

void _none() {
  testWidgets('without a sponsor only a master sees the place', (tester) async {
    final repo = FakeRepository()..sponsorList.add(const Sponsor(id: 'draft', name: 'Hãng Mẫu', shown: false, look: SponsorLook.light));
    final state = AppState(repo);
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await tester.pumpAndSettle();
    Finder key(String k) => find.byKey(ValueKey(k));
    expect(key('sponsors'), findsNothing);
    await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
    state.go(AppPage.home);
    await tester.pumpAndSettle();
    expect(key('sponsors'), findsNothing);
    await state.signOut();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    state.go(AppPage.home);
    await tester.pumpAndSettle();
    expect(key('sponsor-draft:draft'), findsOneWidget);
    await state.deleteSponsor(repo.sponsorList.single);
    await tester.pumpAndSettle();
    expect(key('sponsors-empty'), findsOneWidget);
  });
}

class _Picker extends ImagePickerPlatform {
  final Uint8List bytes;
  _Picker(this.bytes);

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async =>
      XFile.fromData(bytes, mimeType: 'image/png', name: 'anh.png');
}
