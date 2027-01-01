// Local preview of the sharper pictures and the clubs' downloads, on made-up data: no Supabase, nothing
// leaves the browser. It starts signed in as the Trưởng CLB of a made-up club on "Hồ sơ thành viên".
//   cd presentation && flutter run --release -d web-server --web-port 5606 -t test/preview_picture_quality.dart
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/e_certificate.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password} · '
    'Trưởng CLB: ${FakeRepository.coachEmail} · Văn phòng: ketoan';

class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};

  void keep(String path, Uint8List bytes) {
    athleteImages[path] = bytes;
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg')));
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {for (final p in paths) p: ?_urls[p]};
}

Future<ui.Image> _draw(int w, int h, void Function(Canvas c) paint) {
  final r = ui.PictureRecorder();
  paint(Canvas(r));
  return r.endRecording().toImage(w, h);
}

/// A drawn figure in a karate suit, at the size the site keeps.
Future<Uint8List> _portrait(int i) async {
  final image = await _draw(1200, 1600, (c) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1200, 1600), Paint()..color = [UIColor.iconBg, UIColor.line, UIColor.page][i % 3]);
    c.drawOval(const Rect.fromLTWH(200, 1050, 800, 1000), Paint()..color = UIColor.white);
    c.drawOval(const Rect.fromLTWH(390, 380, 420, 560), Paint()..color = UIColor.boardGold);
    c.drawArc(const Rect.fromLTWH(370, 340, 460, 480), 3.14, 3.14, true, Paint()..color = UIColor.boardBlack);
    c.drawRect(const Rect.fromLTWH(260, 1500, 680, 60), Paint()..color = UIColor.boardRed);
  });
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return rgbaToJpeg(data!.buffer.asUint8List(), 1200, 1600);
}

/// A made-up blank form: a frame and a title, not the federation's.
Future<ui.Image> _form(Size size) => _draw(size.width.toInt(), size.height.toInt(), (c) {
      final k = size.width / 210;
      c.drawRect(Offset.zero & size, Paint()..color = UIColor.white);
      for (final (m, w) in const [(8.0, 1.2), (11.0, .3)]) {
        c.drawRect(Rect.fromLTWH(m * k, m * k, size.width - 2 * m * k, size.height - 2 * m * k), Paint()
          ..color = UIColor.boardGold
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * k);
      }
      (TextPainter(text: TextSpan(text: 'PHÔI MẪU', style: AppTextStyle.h1.copyWith(fontSize: 12 * k, color: UIColor.boardRed)), textDirection: TextDirection.ltr)
            ..layout())
          .paint(c, Offset(70 * k, 30 * k));
    });

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository()..positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.entryList.add(const BeltExamEntry(id: 'g1', examId: 'e1', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2010,
      currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.passed));
  for (var i = 0; i < repo.athleteList.length; i++) {
    final a = repo.athleteList[i];
    final path = '${a.clubId}/${a.id}.jpg';
    repo
      ..keep(path, await _portrait(i))
      ..athleteList[i] = a.copyWith(portraitPath: path);
  }
  final state = AppState(repo);
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  await state.publishExamResults('e1');
  await PrintFaces.loadSerif();
  for (final c in examECertificates(state, state.examById('e1')!)) {
    final d = ECertificate(
      kind: CertificateFormKind.belt,
      layout: CertificatePrintLayout.standardFor(CertificateFormKind.belt),
      row: eCertificateRow(state, c),
      form: await _form(eCertificatePixels(CertificateFormKind.belt, 200)),
      code: c.code,
      name: c.fullName,
    );
    final w = Stopwatch()..start();
    final view = await eCertificateJpeg(d, dpi: 300, watermark: true, quality: 80);
    final t300 = w.elapsedMilliseconds;
    repo.keep(eCertificateViewPath(c, CertificateFormKind.belt), view);
    if (Uri.base.queryParameters.containsKey('bench')) {
      w.reset();
      final full = await eCertificateJpeg(d, dpi: 600);
      debugPrint('BENCH view300=${view.length} ms=$t300 full600=${full.length} ms=${w.elapsedMilliseconds}');
    }
  }
  await state.signOut();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.athletes);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Column(children: [
      Expanded(child: LienDoanApp(state: state)),
      Container(width: double.infinity, color: UIColor.boardBlack, padding: const EdgeInsets.all(6),
          child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.white), textAlign: TextAlign.center)),
    ]),
  ));
}
