// Local preview of the tournament logo on A6 cards, on made-up demo data: no Supabase, nothing leaves
// the browser. It starts signed in as the master on "Giải đấu", club "Quang Trung Karate" picked.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_card_logo.dart
// The demo tournament's logo is drawn here (a made-up emblem). Pictures picked in the preview live in
// this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Master đang xem "Giải đấu": bấm "Thẻ VĐV" / "Thẻ cán bộ". Giải 2099 có logo dọc nền trắng, "Giải mẫu có logo tròn" có huy hiệu tròn.\n'
    'Đổi lựa chọn: Quản trị viên → Giải đấu → Chỉnh sửa → "Ảnh & phôi thẻ" → "Logo góc trái trên thẻ".\n'
    'Thử "Tải logo lên" với logo khác. HLV: ${FakeRepository.coachEmail}';

/// The test repository, plus public pictures kept as blob URLs so logos picked in the form show.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  String keep(String folder, Uint8List bytes, String mime) {
    final path = '$folder/demo${++_n}.${mime == 'image/png' ? 'png' : 'jpg'}';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
    return path;
  }

  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) async => keep(folder, bytes, mimeType);

  @override
  String publicImageUrl(String path) => _urls[path] ?? super.publicImageUrl(path);
}

/// A made-up round emblem: gold ring, red field, white star. No real tournament's logo.
Future<Uint8List> _demoLogo() async {
  const size = 400.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const c = Offset(size / 2, size / 2);
  canvas.drawCircle(c, size / 2, Paint()..color = UIColor.boardGold);
  canvas.drawCircle(c, size / 2 - 22, Paint()..color = UIColor.boardRed);
  canvas.drawCircle(c, size / 2 - 40, Paint()
    ..color = UIColor.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6);
  final star = Path();
  for (var i = 0; i < 10; i++) {
    final r = i.isEven ? 120.0 : 50.0;
    final a = -math.pi / 2 + i * math.pi / 5;
    final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
    i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
  }
  canvas.drawPath(star..close(), Paint()..color = UIColor.white);
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// A made-up tall logo on a white background, as a JPG logo often is: wide white margins.
Future<Uint8List> _tallLogo() async {
  const size = 500.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = UIColor.white);
  final black = Paint()..color = UIColor.boardBlack;
  final gold = Paint()..color = UIColor.boardGold;
  canvas.drawRect(const Rect.fromLTWH(160, 120, 44, 250), black);
  canvas.drawRect(const Rect.fromLTWH(160, 326, 150, 44), black);
  canvas.drawRect(const Rect.fromLTWH(250, 120, 44, 170), gold);
  for (var i = 0; i < 5; i++) {
    canvas.drawOval(Rect.fromCenter(center: Offset(318 + i * 6.0, 90.0 + i * 40), width: 30, height: 56), gold);
  }
  canvas.drawRect(const Rect.fromLTWH(160, 395, 180, 18), gold);
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  repo.tournamentList[0] = Tournament(
    id: 't1',
    name: 'Giải vô địch các CLB năm 2099',
    startDate: DateTime(2099, 3, 12),
    days: 2,
    categories: const ['Kata cá nhân nam', 'Kumite cá nhân nữ'],
    location: 'Nhà thi đấu Đà Lạt',
    decisionNo: '25/QĐ-LĐ',
    logoPath: repo.keep('tournament-logos/t1', await _tallLogo(), 'image/png'),
  );
  repo.tournamentList.add(Tournament(
    id: 't2',
    name: 'Giải mẫu có logo tròn năm 2099',
    startDate: DateTime(2099, 5, 2),
    days: 1,
    categories: const ['Kata cá nhân nam'],
    location: 'Nhà thi đấu Đà Lạt',
    logoPath: repo.keep('tournament-logos/t2', await _demoLogo(), 'image/png'),
  ));
  repo.registrationList.addAll(const [
    Registration(
      id: 'r3',
      tournamentId: 't2',
      clubId: 'c1',
      athleteId: 'a1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
      cardCode: 'CARDDEMO3',
    ),
    Registration(
      id: 'r1',
      tournamentId: 't1',
      clubId: 'c1',
      athleteId: 'a1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      category: 'Kata cá nhân nam',
      cardCode: 'CARDDEMO1',
    ),
    Registration(
      id: 'r2',
      tournamentId: 't1',
      clubId: 'c1',
      fullName: 'Lê Thị Huấn',
      birthYear: 1990,
      gender: 'Nữ',
      category: 'Huấn luyện viên',
      isCoach: true,
      cardCode: 'CARDDEMO2',
    ),
  ]);

  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.selectAdminClub('c1');
  state.go(AppPage.tournaments);
}
