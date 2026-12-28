import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// Made-up brands for the sponsor preview and pictures: no real brand, address or product.
const demoSponsors = [
  Sponsor(
    id: 'a',
    name: 'Võ phục Mẫu Một',
    tagline: 'Võ phục Karate cho tập luyện và thi đấu.',
    linkUrl: 'https://example.com',
    picturePath: 'sponsors/gi.png',
    look: SponsorLook.dark,
  ),
  Sponsor(
    id: 'b',
    name: 'Thương hiệu Mẫu Hai',
    tagline: 'Đai, võ phục và phụ kiện cho câu lạc bộ.',
    linkUrl: 'https://example.com',
    picturePath: 'sponsors/gi.png',
    look: SponsorLook.light,
    sortOrder: 1,
  ),
  Sponsor(
    id: 'c',
    name: 'Banner dọc có sẵn',
    linkUrl: 'https://example.com',
    picturePath: 'sponsors/tall.png',
    look: SponsorLook.picture,
    sortOrder: 2,
  ),
  Sponsor(
    id: 'e',
    name: 'Logo Mẫu',
    linkUrl: 'https://example.com',
    picturePath: 'sponsors/gi.png',
    look: SponsorLook.logo,
    sortOrder: 4,
  ),
];

Future<Uint8List> _png(int w, int h, void Function(Canvas canvas, Size size) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), Size(w.toDouble(), h.toDouble()));
  final image = await recorder.endRecording().toImage(w, h);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// A ready-made upright banner (1 : 2).
Future<Uint8List> demoTall() => _png(800, 1600, (c, s) {
      c.drawRect(Offset.zero & s, Paint()..color = UIColor.verifyNavy);
      c.drawRect(Rect.fromLTWH(0, s.height - 60, s.width, 60), Paint()..color = UIColor.boardGold);
      c
        ..save()
        ..translate(100, 700);
      const _GiPainter().paint(c, const Size(600, 545));
      c.restore();
      void text(String t, double size, double y, Color color) => (TextPainter(
            text: TextSpan(text: t, style: AppTextStyle.display(size, color)),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
          )..layout(minWidth: s.width, maxWidth: s.width))
              .paint(c, Offset(0, y));
      text('BANNER DỌC\nCỦA NHÃN HÀNG', 104, 150, UIColor.white);
      text('Thiết kế sẵn, 800 x 1600', 52, 480, UIColor.boardGold);
    });

/// A drawn uniform on a transparent ground, as a brand's product photo.
Future<Uint8List> demoGi() => _png(440, 400, (c, s) => const _GiPainter().paint(c, s));

/// A karate jacket with a black belt, drawn: no brand's mark on it.
class _GiPainter extends CustomPainter {
  const _GiPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 220, size.height / 200);
    final cloth = Paint()..color = UIColor.white;
    final fold = Paint()
      ..color = UIColor.iconMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    void shape(List<Offset> points) {
      final path = Path()..addPolygon(points, true);
      canvas
        ..drawPath(path, cloth)
        ..drawPath(path, fold);
    }

    shape(const [Offset(66, 18), Offset(4, 92), Offset(36, 118), Offset(74, 78)]);
    shape(const [Offset(154, 18), Offset(216, 92), Offset(184, 118), Offset(146, 78)]);
    shape(const [Offset(80, 8), Offset(60, 20), Offset(66, 120), Offset(54, 194), Offset(166, 194), Offset(154, 120), Offset(160, 20), Offset(140, 8)]);
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width;
    // the wearer's left lapel lies over the right one, never the other way round
    for (final (a, b) in const [(Offset(83, 10), Offset(132, 120)), (Offset(137, 10), Offset(88, 120))]) {
      canvas
        ..drawLine(a, b, line(UIColor.iconMuted, 12))
        ..drawLine(a, b, line(UIColor.white, 8.5));
    }
    final belt = Paint()..color = UIColor.boardBlack;
    canvas.drawRect(const Rect.fromLTRB(64, 118, 156, 133), belt);
    for (final angle in [0.42, -0.42]) {
      canvas
        ..save()
        ..translate(110, 128)
        ..rotate(angle)
        ..drawRect(const Rect.fromLTWH(-6, 0, 12, 54), belt)
        ..restore();
    }
    canvas
      ..save()
      ..translate(110, 126)
      ..rotate(math.pi / 4)
      ..drawRect(const Rect.fromLTWH(-10, -10, 20, 20), Paint()..color = UIColor.homeBlackSoft)
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_GiPainter old) => false;
}
