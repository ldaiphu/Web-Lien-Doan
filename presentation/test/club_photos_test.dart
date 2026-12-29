import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/club_photos_sheet.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'club_photos_demo.dart';
import 'fake_repository.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  Future<(FakeRepository, AppState, Future<void> Function(Finder))> open(WidgetTester tester, double width, String login,
      {int photos = 30}) async {
    tester.view.physicalSize = Size(width, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = clubPhotosDemo(photos: photos);
    final state = AppState(repo);
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(login, FakeRepository.password);
    state.go(AppPage.athletes);
    await tester.pumpAndSettle();
    return (repo, state, tap);
  }

  int count(FakeRepository repo, String club) =>
      repo.clubPhotoFiles.keys.where((k) => k.startsWith('$club/') && !k.contains('/thumb/')).length;

  for (final width in const [390.0, 800.0, 1440.0]) {
    testWidgets('a VIP Trưởng CLB uploads, views and deletes photos (${width.toInt()} px)', (tester) async {
      final (repo, _, tap) = await open(tester, width, photosHeadLogin);
      await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
      await tap(find.text('Kho ảnh'));
      expect(find.textContaining('/ 200,0 MB · 30 ảnh'), findsOneWidget);
      expect(find.text('1–24 trong 30 ảnh'), findsOneWidget);

      debugPickPhotos = () async => [drawnPhoto(1), drawnPhoto(2), PickedImage(drawnPhoto(3).bytes, 'image/gif')];
      addTearDown(() => debugPickPhotos = null);
      await tap(_key('club-photos-upload'));
      expect(count(repo, 'c1'), 32);
      expect(find.textContaining('Đã tải lên 2/3 ảnh. 1 ảnh không dùng được'), findsOneWidget);
      // the small copy is lighter than the photo
      final path = repo.clubPhotoFiles.keys.firstWhere((k) => k.startsWith('c1/new'));
      expect(repo.clubPhotoFiles[clubPhotoThumb(path)], isNotNull);

      await tap(find.byKey(const ValueKey('club-photo:c1/p3.jpg')));
      expect(_key('club-photo-viewer'), findsOneWidget);
      await tap(_key('club-photo-next'));
      await tap(find.widgetWithText(AppButton, 'Đóng'));

      await tap(_key('club-photo-pick:c1/p3.jpg'));
      await tap(_key('club-photos-delete'));
      await tap(find.widgetWithText(AppButton, 'Xóa ảnh'));
      expect(count(repo, 'c1'), 31);
      expect(repo.clubPhotoFiles.containsKey('c1/thumb/p3.jpg'), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an HLV uploads, and deletes only its own photos', (tester) async {
    final (repo, _, tap) = await open(tester, 1440, photosCoachLogin, photos: 3);
    await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tap(find.text('Kho ảnh'));
    expect(_key('club-photos-clear'), findsNothing);
    await tap(_key('club-photo-pick:c1/p0.jpg'));
    expect(_key('club-photos-delete'), findsNothing);
    expect(_key('club-photos-download'), findsOneWidget);
    await tap(_key('club-photo-pick:c1/p0.jpg'));

    debugPickPhotos = () async => [drawnPhoto(1)];
    addTearDown(() => debugPickPhotos = null);
    await tap(_key('club-photos-upload'));
    final own = repo.clubPhotoFiles.keys.firstWhere((k) => k.startsWith('c1/new'));
    await tap(_key('club-photo-pick:$own'));
    await tap(_key('club-photos-delete'));
    await tap(find.widgetWithText(AppButton, 'Xóa ảnh'));
    expect(count(repo, 'c1'), 3);
  });

  testWidgets('a full store takes no more photos', (tester) async {
    final (repo, _, tap) = await open(tester, 1440, photosHeadLogin, photos: 2);
    repo.clubPhotoQuota = 1000;
    await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tap(find.text('Kho ảnh'));
    expect(find.textContaining('Kho ảnh đã đầy'), findsOneWidget);
    expect(tester.widget<AppButton>(_key('club-photos-upload')).onPressed, isNull);
  });

  testWidgets('once VIP ended the photos stay, to see and delete only', (tester) async {
    final (repo, state, tap) = await open(tester, 390, photosExpiredLogin);
    expect(state.canOpenManagement, isFalse);
    await tap(_key('club-photos-open'));
    expect(_key('club-photos-expired'), findsOneWidget);
    expect(find.text('Điểm danh'), findsNothing);
    expect(_key('club-photos-upload'), findsNothing);
    await tap(_key('club-photos-clear'));
    await tap(find.widgetWithText(AppButton, 'Xóa toàn bộ'));
    expect(count(repo, 'c2'), 0);
    expect(count(repo, 'c1'), 30);
  });

  testWidgets('a master sees and clears the photos of a club', (tester) async {
    final (repo, state, tap) = await open(tester, 1440, FakeRepository.masterEmail);
    state.adminClubId = 'c2';
    await tap(find.widgetWithText(AppOutlineButton, 'Quản lý'));
    await tap(find.text('Kho ảnh'));
    expect(find.textContaining('· 5 ảnh'), findsOneWidget);
    await tap(_key('club-photos-clear'));
    await tap(find.widgetWithText(AppButton, 'Xóa toàn bộ'));
    expect(count(repo, 'c2'), 0);
  });
}
