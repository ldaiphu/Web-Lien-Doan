import 'package:data/data.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

const photosHeadLogin = 'truong.clb';
const photosCoachLogin = 'hlv.clb';

/// Trưởng CLB of club c2, whose VIP ended.
const photosExpiredLogin = 'truong.hethan';

/// A drawn picture (no real photo): a coloured ground with a circle.
PickedImage drawnPhoto(int i, {int width = 900, int height = 600}) {
  final p = img.Image(width: width, height: height);
  img.fill(p, color: img.ColorRgb8(60 + i * 37 % 180, 90 + i * 53 % 150, 120 + i * 71 % 120));
  img.fillCircle(p, x: width ~/ 2, y: height ~/ 2, radius: height ~/ 4, color: img.ColorRgb8(245, 240, 230));
  return PickedImage(img.encodeJpg(p), 'image/jpeg');
}

/// Club c1 (VIP) with [photos] pictures in "Kho ảnh", its Trưởng CLB and an HLV; club c2 with 5
/// pictures, its VIP ended.
FakeRepository clubPhotosDemo({int photos = 30}) {
  final repo = FakeRepository()..webPriceList = WebPrices.standard.copyWith(vipOpen: true, tournamentOpen: true);
  repo.addClubHead(photosHeadLogin, 'c1', 'Lê Văn Trưởng');
  // free to sign up, to see the privacy policy there
  repo.headInviteList.add(HeadInvite(id: 'i1', fullName: 'Lê Thị Mới', phone: '0909123456', code: ''));
  repo.addClubHead(photosExpiredLogin, 'c2', 'Trần Thị Mẫu');
  repo.users[loginToEmail(photosCoachLogin)] = (null, 'c1', 'Phạm Văn Huấn');
  repo.positions[loginToEmail(photosCoachLogin)] = MemberPosition.coach;
  repo.vips['u-${loginToEmail(photosHeadLogin)}'] = DateTime.now().add(const Duration(days: 30));
  repo.vipPlans['u-${loginToEmail(photosHeadLogin)}'] = VipPlan.album;
  for (var i = 0; i < photos + 5; i++) {
    final photo = drawnPhoto(i);
    final at = DateTime.now().subtract(Duration(hours: 5 * i));
    final path = i < photos ? 'c1/p$i.jpg' : 'c2/p${i - photos}.jpg';
    repo.clubPhotoFiles[path] = (photo.bytes, at, null);
    repo.clubPhotoFiles[clubPhotoThumb(path)] = (photo.fitted(PictureKind.thumbnail).bytes, at, null);
  }
  return repo;
}
