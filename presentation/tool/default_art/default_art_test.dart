// Draws the site's built-in pictures (2026-12-22, the user: "tạo thêm 1 số ảnh mặc định nền, ảnh
// bìa giải đấu và nền thẻ A6"): tournament covers, A6 card backgrounds and sign-in backgrounds,
// all original flat drawings. The first picture of each kind was there before and is not drawn
// here (tournament_cover.jpg, card_bg_a6.png, gate_bg.jpg).
//
//   cd presentation && flutter test tool/default_art/default_art_test.dart \
//     --dart-define=DEFAULT_ART_OUT=<absolute folder>
//
// then copy the files into assets/images/defaults/. Skipped without the define. The colours are
// plain values on purpose: this is artwork, not the app's UI.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _out = String.fromEnvironment('DEFAULT_ART_OUT');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('draws the built-in pictures', () async {
    // the podium numbers need a real face (tests use a box font)
    final face = File('../ui_kit/assets/fonts/be_vietnam_pro_extra_bold.ttf').readAsBytesSync();
    await (FontLoader('Podium')..addFont(Future.value(ByteData.sublistView(face)))).load();
    final dir = Directory(_out)..createSync(recursive: true);
    Future<void> save(String name, Size size, void Function(Canvas c, Size s) paint, {bool jpg = true}) async {
      final recorder = ui.PictureRecorder();
      paint(Canvas(recorder), size);
      final image = await recorder.endRecording().toImage(size.width.round(), size.height.round());
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final bytes = jpg ? img.encodeJpg(img.decodePng(png)!, quality: 86) : png;
      File('${dir.path}/$name').writeAsBytesSync(bytes);
    }

    const cover = Size(1400, 640);
    await save('cover_kata.jpg', cover, _coverKata);
    await save('cover_team_kata.jpg', cover, _coverTeamKata);
    await save('cover_podium.jpg', cover, _coverPodium);
    const card = Size(1240, 1748);
    await save('card_red.png', card, _cardRed, jpg: false);
    await save('card_mountain.png', card, _cardMountain, jpg: false);
    await save('card_gold.png', card, _cardGold, jpg: false);
    const gate = Size(1600, 900);
    await save('gate_pines.jpg', gate, _gatePines);
    await save('gate_dojo.jpg', gate, _gateDojo);
    await save('gate_mat.jpg', gate, _gateMat);
  }, skip: _out.isEmpty ? 'set DEFAULT_ART_OUT to draw the pictures' : false);
}

// ------------------------------------------------------------------ shared pieces

const _gi = Color(0xFFEEF2F5);
const _giShade = Color(0xFFD5DDE4);
const _skin = Color(0xFFE9B98F);
const _navy = Color(0xFF0B2A5B);
const _navyDeep = Color(0xFF07204A);
const _red = Color(0xFFD62B24);
const _gold = Color(0xFFE2B33C);

Paint _fill(Color c) => Paint()..color = c;

Paint _linear(Offset a, Offset b, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(a, b, colors, stops);

Paint _radial(Offset c, double r, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.radial(c, r, colors, stops);

/// A path through [points], closed along the bottom of the picture.
Path _ridge(List<Offset> points, double bottom) {
  final p = Path()..moveTo(points.first.dx, bottom);
  for (final o in points) {
    p.lineTo(o.dx, o.dy);
  }
  return p
    ..lineTo(points.last.dx, bottom)
    ..close();
}

/// A smooth wave from x 0 to [width] around [y] (amplitude [a], [n] crests), closed downwards.
Path _wave(double width, double y, double a, double n, double bottom, {double phase = 0}) {
  final p = Path()..moveTo(0, bottom);
  for (var x = 0.0; x <= width; x += 8) {
    p.lineTo(x, y + a * math.sin(x / width * n * 2 * math.pi + phase));
  }
  return p
    ..lineTo(width, bottom)
    ..close();
}

/// Pine tree of height [h] standing at [base], three tiers like the original card.
void _pine(Canvas c, Offset base, double h, Color color) {
  final w = h * 0.36;
  final paint = _fill(color);
  for (var i = 0; i < 3; i++) {
    final top = base.dy - h + i * h * 0.24;
    final bottom = top + h * 0.46;
    final half = w * (0.55 + i * 0.22) / 2;
    c.drawPath(
      Path()
        ..moveTo(base.dx, top)
        ..lineTo(base.dx + half, bottom)
        ..lineTo(base.dx - half, bottom)
        ..close(),
      paint,
    );
  }
  c.drawRect(Rect.fromCenter(center: Offset(base.dx, base.dy - h * 0.04), width: w * 0.12, height: h * 0.1), paint);
}

/// Joint positions of a karateka in units of the torso, hip at the origin, facing right.
class _Pose {
  final Offset neck, head, frontElbow, frontHand, backElbow, backHand, frontKnee, frontFoot, backKnee, backFoot;

  const _Pose({
    required this.neck,
    required this.head,
    required this.frontElbow,
    required this.frontHand,
    required this.backElbow,
    required this.backHand,
    required this.frontKnee,
    required this.frontFoot,
    required this.backKnee,
    required this.backFoot,
  });
}

/// Front stance with a straight punch (oi-zuki).
const _punch = _Pose(
  neck: Offset(0.06, -1.0),
  head: Offset(0.1, -1.4),
  frontElbow: Offset(0.6, -0.93),
  frontHand: Offset(1.22, -0.9),
  backElbow: Offset(-0.38, -0.64),
  backHand: Offset(-0.12, -0.36),
  frontKnee: Offset(0.6, 0.6),
  frontFoot: Offset(0.88, 1.36),
  backKnee: Offset(-0.48, 0.66),
  backFoot: Offset(-1.0, 1.34),
);

/// Front stance with a low block (gedan barai).
const _block = _Pose(
  neck: Offset(0.04, -1.0),
  head: Offset(0.06, -1.4),
  frontElbow: Offset(0.45, -0.52),
  frontHand: Offset(0.82, -0.12),
  backElbow: Offset(-0.38, -0.64),
  backHand: Offset(-0.12, -0.36),
  frontKnee: Offset(0.6, 0.6),
  frontFoot: Offset(0.88, 1.36),
  backKnee: Offset(-0.48, 0.66),
  backFoot: Offset(-1.0, 1.34),
);

/// Draws a karateka in a white gi: [hip] in pixels, [s] pixels per torso unit.
void _karateka(Canvas c, Offset hip, double s, _Pose pose, {Color belt = const Color(0xFF15181C), bool mirror = false}) {
  Offset at(Offset o) => hip + Offset(mirror ? -o.dx : o.dx, o.dy) * s;
  Paint stroke(double w, Color color) => Paint()
    ..color = color
    ..strokeWidth = w * s
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  void limb(Offset a, Offset b, Offset d, double w, Color color) =>
      c.drawPath(Path()..moveTo(at(a).dx, at(a).dy)..lineTo(at(b).dx, at(b).dy)..lineTo(at(d).dx, at(d).dy), stroke(w, color));

  // back limbs a shade darker, so the figure reads in depth
  limb(Offset.zero, pose.backKnee, pose.backFoot, 0.25, _giShade);
  limb(pose.neck, pose.backElbow, pose.backHand, 0.19, _giShade);
  c.drawCircle(at(pose.backHand), 0.1 * s, _fill(_skin));
  c.drawCircle(at(pose.backFoot) + Offset(0, 0.02 * s), 0.1 * s, _fill(_skin));
  // torso and head
  c.drawLine(at(pose.neck), at(const Offset(0, -0.1)), stroke(0.5, _gi));
  c.drawCircle(at(pose.head), 0.25 * s, _fill(_skin));
  c.drawArc(Rect.fromCircle(center: at(pose.head), radius: 0.26 * s), math.pi * 1.05, math.pi * 0.9, true,
      _fill(const Color(0xFF1B1D22)));
  // belt across the hip, two ends hanging
  final beltStroke = stroke(0.11, belt);
  c.drawLine(at(const Offset(-0.25, -0.12)), at(const Offset(0.27, -0.12)), beltStroke);
  c.drawLine(at(const Offset(0.04, -0.1)), at(const Offset(0.0, 0.18)), stroke(0.07, belt));
  c.drawLine(at(const Offset(0.08, -0.1)), at(const Offset(0.16, 0.16)), stroke(0.07, belt));
  // front limbs
  limb(Offset.zero, pose.frontKnee, pose.frontFoot, 0.25, _gi);
  limb(pose.neck, pose.frontElbow, pose.frontHand, 0.19, _gi);
  c.drawCircle(at(pose.frontHand), 0.1 * s, _fill(_skin));
  c.drawCircle(at(pose.frontFoot) + Offset(0, 0.02 * s), 0.1 * s, _fill(_skin));
}

/// A tatami area in perspective: blue inside, red safety border, thin grid.
void _mat(Canvas c, Size size, double horizon, {Color inner = const Color(0xFF2257A8), Color border = const Color(0xFFC0332B)}) {
  final w = size.width;
  final h = size.height;
  final back = Path()
    ..moveTo(w * 0.16, horizon)
    ..lineTo(w * 0.84, horizon)
    ..lineTo(w * 1.12, h)
    ..lineTo(-w * 0.12, h)
    ..close();
  c.drawPath(back, _fill(border));
  final inside = Path()
    ..moveTo(w * 0.18, horizon + 14)
    ..lineTo(w * 0.82, horizon + 14)
    ..lineTo(w * 1.06, h)
    ..lineTo(-w * 0.06, h)
    ..close();
  c.drawPath(inside, _fill(inner));
  final line = Paint()
    ..color = Colors.black.withValues(alpha: 0.12)
    ..strokeWidth = 2;
  c.save();
  c.clipPath(inside);
  for (var i = 1; i < 8; i++) {
    final t = i / 8;
    final x0 = w * 0.18 + (w * 0.64) * t;
    final x1 = -w * 0.06 + (w * 1.12) * t;
    c.drawLine(Offset(x0, horizon + 14), Offset(x1, h), line);
  }
  for (var i = 1; i < 6; i++) {
    final t = math.pow(i / 6, 1.6).toDouble();
    final y = horizon + 14 + (h - horizon - 14) * t;
    c.drawLine(Offset(0, y), Offset(w, y), line);
  }
  c.restore();
}

// ------------------------------------------------------------------ tournament covers (1400 × 640)

void _coverKata(Canvas c, Size s) {
  final w = s.width, h = s.height;
  // dawn over the highlands
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFF14254F), Color(0xFF4B3D73), Color(0xFFE98A5C)], const [0, 0.5, 0.78]));
  c.drawCircle(Offset(w * 0.5, h * 0.62), 170, _radial(Offset(w * 0.5, h * 0.62), 240, const [Color(0xFFFFD58A), Color(0x00FFD58A)]));
  c.drawCircle(Offset(w * 0.5, h * 0.62), 120, _fill(const Color(0xFFFFC56E)));
  c.drawPath(
    _ridge(const [Offset(0, 430), Offset(160, 360), Offset(300, 400), Offset(470, 330), Offset(620, 390), Offset(800, 340), Offset(980, 400), Offset(1150, 320), Offset(1400, 390)], h),
    _fill(const Color(0xFF3A3466)),
  );
  c.drawPath(
    _ridge(const [Offset(0, 480), Offset(200, 440), Offset(420, 470), Offset(640, 430), Offset(900, 470), Offset(1120, 440), Offset(1400, 470)], h),
    _fill(const Color(0xFF232A4D)),
  );
  for (final (x, ht) in const [(60.0, 190.0), (130.0, 150.0), (210.0, 210.0), (1180.0, 200.0), (1260.0, 160.0), (1340.0, 220.0)]) {
    _pine(c, Offset(x, 520), ht, const Color(0xFF141B33));
  }
  // the hilltop the karateka stands on
  c.drawPath(_wave(w, 545, 10, 1.2, h, phase: 0.6), _fill(const Color(0xFF0E1428)));
  _karateka(c, Offset(w * 0.47, 372), 118, _punch);
}

void _coverTeamKata(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFF0F2547), Color(0xFF1C3A68)]));
  for (final x in const [0.22, 0.5, 0.78]) {
    c.drawCircle(Offset(w * x, 60), 300, _radial(Offset(w * x, 60), 360, [Colors.white.withValues(alpha: 0.13), Colors.white.withValues(alpha: 0)]));
  }
  _mat(c, s, 380);
  // three members in step, the leader in front
  _karateka(c, Offset(w * 0.27, 372), 84, _block, belt: const Color(0xFF15181C));
  _karateka(c, Offset(w * 0.73, 372), 84, _block, belt: const Color(0xFF15181C));
  _karateka(c, Offset(w * 0.5, 392), 96, _block, belt: _red);
}

void _coverPodium(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFF0A1B3D), Color(0xFF16305E)]));
  c.drawCircle(Offset(w / 2, 250), 420, _radial(Offset(w / 2, 250), 480, [const Color(0xFF3C6FC4).withValues(alpha: 0.45), const Color(0x003C6FC4)]));
  // confetti
  final rnd = math.Random(7);
  const confetti = [_gold, _red, Color(0xFF4FA3F7), Colors.white, Color(0xFF59C17A)];
  for (var i = 0; i < 140; i++) {
    final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.7);
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(rnd.nextDouble() * math.pi);
    c.drawRect(const Rect.fromLTWH(-6, -3, 12, 6), _fill(confetti[i % confetti.length].withValues(alpha: 0.85)));
    c.restore();
  }
  // podium blocks: 2, 1, 3
  final ground = h - 40;
  final blocks = [(w / 2 - 330, 150.0, '2'), (w / 2 - 110, 220.0, '1'), (w / 2 + 110, 110.0, '3')];
  for (final (x, ht, n) in blocks) {
    final r = Rect.fromLTWH(x, ground - ht, 220, ht);
    c.drawRect(r, _linear(r.topLeft, r.bottomLeft, const [Colors.white, Color(0xFFC9D6E6)]));
    c.drawRect(Rect.fromLTWH(x, ground - ht, 220, 16), _fill(n == '1' ? _gold : (n == '2' ? const Color(0xFFB8C2CC) : const Color(0xFFC07A45))));
    final tp = TextPainter(
      text: TextSpan(text: n, style: const TextStyle(fontFamily: 'Podium', fontSize: 64, color: Color(0xFF16305E))),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(r.center.dx - tp.width / 2, r.top + 16 + (ht - 16 - tp.height) / 2));
  }
  c.drawRect(Rect.fromLTWH(0, ground, w, 40), _fill(const Color(0xFF0A1530)));
  // medals hanging over their blocks
  void medal(Offset at, Color face, Color rim) {
    c.drawPath(Path()..moveTo(at.dx - 34, at.dy - 150)..lineTo(at.dx, at.dy - 40)..lineTo(at.dx + 34, at.dy - 150)..lineTo(at.dx + 10, at.dy - 150)..lineTo(at.dx, at.dy - 90)..lineTo(at.dx - 10, at.dy - 150)..close(), _fill(_red));
    c.drawPath(Path()..moveTo(at.dx - 22, at.dy - 150)..lineTo(at.dx, at.dy - 70)..lineTo(at.dx + 22, at.dy - 150)..close(), _fill(const Color(0xFF2962C7)));
    c.drawCircle(at, 46, _fill(rim));
    c.drawCircle(at, 36, _fill(face));
    c.drawCircle(at, 22, Paint()..color = rim..style = PaintingStyle.stroke..strokeWidth = 4);
  }

  medal(Offset(w / 2, ground - 220 - 90), const Color(0xFFF4CB4E), const Color(0xFFC9951E));
  medal(Offset(w / 2 - 220, ground - 150 - 90), const Color(0xFFDCE3EA), const Color(0xFF9BA7B3));
  medal(Offset(w / 2 + 220, ground - 110 - 90), const Color(0xFFD9925A), const Color(0xFF9E5B2C));
}

// ------------------------------------------------------------------ A6 card backgrounds (1240 × 1748)
// The card prints its logo at the top left (a white circle), its QR code at the top right, the
// details between 35 and 123 mm (pale here) and the role in the band at the bottom; 11.81 px a mm.

void _cardRed(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFFF2F5FA), Colors.white, Color(0xFFF6F1F1)], const [0, 0.5, 1]));
  // top left: navy sweep with a red stripe and a white one
  c.drawPath(Path()..moveTo(0, 0)..lineTo(560, 0)..quadraticBezierTo(330, 360, 0, 470)..close(), _fill(_navy));
  c.drawPath(
    Path()..moveTo(560, 0)..lineTo(640, 0)..quadraticBezierTo(400, 420, 0, 545)..lineTo(0, 470)..quadraticBezierTo(330, 360, 560, 0)..close(),
    _fill(_red),
  );
  c.drawPath(
    Path()..moveTo(640, 0)..lineTo(672, 0)..quadraticBezierTo(425, 445, 0, 575)..lineTo(0, 545)..quadraticBezierTo(400, 420, 640, 0)..close(),
    _fill(Colors.white),
  );
  // a faint ring behind the details
  c.drawCircle(Offset(w * 0.62, h * 0.5), 400, Paint()..color = _navy.withValues(alpha: 0.05)..style = PaintingStyle.stroke..strokeWidth = 46);
  // bottom: red line over the navy band that carries the role
  c.drawPath(_wave(w, 1452, 16, 0.8, h, phase: 0.5), _fill(_red));
  c.drawPath(_wave(w, 1478, 16, 0.8, h, phase: 0.5), _fill(Colors.white));
  c.drawPath(_wave(w, 1500, 16, 0.8, h, phase: 0.5), _fill(_navy));
  c.drawPath(_wave(w, 1650, 18, 1.1, h, phase: 2.0), _fill(_navyDeep));
}

void _cardMountain(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFFDDF1EA), Color(0xFFF5FBF8), Color(0xFFEAF6F1)], const [0, 0.45, 1]));
  // top corners: green sweep at the left, a sun at the right behind the QR code
  c.drawPath(Path()..moveTo(0, 0)..lineTo(520, 0)..quadraticBezierTo(300, 330, 0, 430)..close(), _fill(const Color(0xFF1E6B4E)));
  c.drawPath(
    Path()..moveTo(520, 0)..lineTo(600, 0)..quadraticBezierTo(360, 390, 0, 505)..lineTo(0, 430)..quadraticBezierTo(300, 330, 520, 0)..close(),
    _fill(const Color(0xFF6CBF8E)),
  );
  c.drawCircle(Offset(w + 20, -20), 300, _fill(const Color(0xFFF2C14E).withValues(alpha: 0.85)));
  // mountains and pines along the bottom
  c.drawPath(_ridge(const [Offset(0, 1330), Offset(250, 1230), Offset(430, 1300), Offset(700, 1140), Offset(930, 1260), Offset(1240, 1180)], h), _fill(const Color(0xFFA9D8C1)));
  c.drawPath(_ridge(const [Offset(0, 1400), Offset(300, 1330), Offset(560, 1380), Offset(860, 1300), Offset(1240, 1360)], h), _fill(const Color(0xFF5FAE85)));
  for (final (x, ht) in const [(900.0, 170.0), (960.0, 220.0), (1030.0, 180.0), (1100.0, 240.0), (1170.0, 190.0)]) {
    _pine(c, Offset(x, 1420), ht, const Color(0xFF1E6B4E));
  }
  c.drawPath(_wave(w, 1480, 14, 0.9, h, phase: 1.0), _fill(Colors.white));
  c.drawPath(_wave(w, 1500, 14, 0.9, h, phase: 1.0), _fill(const Color(0xFF1E6B4E)));
  c.drawPath(_wave(w, 1655, 18, 1.2, h, phase: 2.4), _fill(const Color(0xFF134A36)));
}

void _cardGold(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFFFBF6E8), Colors.white, Color(0xFFFBF6E8)], const [0, 0.5, 1]));
  // top left: navy quarter circle with two gold rings
  c.drawCircle(Offset.zero, 470, _fill(_navy));
  final ring = Paint()
    ..color = _gold
    ..style = PaintingStyle.stroke;
  c.drawCircle(Offset.zero, 505, ring..strokeWidth = 22);
  c.drawCircle(Offset.zero, 548, Paint()..color = _gold..style = PaintingStyle.stroke..strokeWidth = 8);
  c.drawCircle(Offset(w, 0), 210, Paint()..color = _gold..style = PaintingStyle.stroke..strokeWidth = 10);
  // bottom: navy band under two gold lines
  c.drawRect(Rect.fromLTWH(0, 1470, w, 10), _fill(_gold));
  c.drawRect(Rect.fromLTWH(0, 1490, w, h - 1490), _fill(_navy));
  c.drawRect(Rect.fromLTWH(0, 1500, w, 4), _fill(_gold));
  c.drawRect(Rect.fromLTWH(0, h - 24, w, 24), _fill(_gold));
}

// ------------------------------------------------------------------ sign-in backgrounds (1600 × 900)

void _gatePines(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h * 0.62), const [Color(0xFF1D2552), Color(0xFF6A4B7E), Color(0xFFF0A066)], const [0, 0.55, 1]));
  c.drawCircle(Offset(w * 0.62, h * 0.56), 90, _fill(const Color(0xFFFFD08A)));
  c.drawPath(_ridge(const [Offset(0, 470), Offset(220, 380), Offset(420, 450), Offset(650, 360), Offset(900, 450), Offset(1150, 370), Offset(1400, 440), Offset(1600, 390)], h), _fill(const Color(0xFF4A3F72)));
  c.drawPath(_ridge(const [Offset(0, 520), Offset(300, 470), Offset(600, 520), Offset(950, 480), Offset(1300, 525), Offset(1600, 490)], h), _fill(const Color(0xFF2C2B55)));
  // lake with the sky in it
  c.drawRect(Rect.fromLTWH(0, 560, w, h - 560), _linear(const Offset(0, 560), Offset(0, h), const [Color(0xFFD98C66), Color(0xFF2A2D57)]));
  for (var i = 0; i < 9; i++) {
    c.drawRect(Rect.fromLTWH(w * 0.62 - 120 + i * 9, 580 + i * 26.0, 240 - i * 18.0, 5), _fill(const Color(0xFFFFD08A).withValues(alpha: 0.6)));
  }
  for (final (x, ht) in const [(40.0, 380.0), (130.0, 300.0), (230.0, 420.0), (320.0, 280.0), (1290.0, 300.0), (1390.0, 420.0), (1500.0, 340.0), (1580.0, 400.0)]) {
    _pine(c, Offset(x, 600), ht, const Color(0xFF111631));
  }
  // shores under the trees
  c.drawRect(const Rect.fromLTWH(0, 588, 380, 16), _fill(const Color(0xFF111631)));
  c.drawRect(Rect.fromLTWH(w - 380, 588, 380, 16), _fill(const Color(0xFF111631)));
}

void _gateDojo(Canvas c, Size s) {
  final w = s.width, h = s.height;
  const floorTop = 560.0;
  c.drawRect(Rect.fromLTWH(0, 0, w, floorTop), _linear(Offset.zero, const Offset(0, floorTop), const [Color(0xFFF1E7D2), Color(0xFFE2D3B5)]));
  // wooden beams and posts
  c.drawRect(Rect.fromLTWH(0, 70, w, 34), _fill(const Color(0xFF6B4528)));
  for (final x in const [120.0, 1440.0]) {
    c.drawRect(Rect.fromLTWH(x, 0, 40, floorTop), _fill(const Color(0xFF6B4528)));
  }
  // scroll with an ink circle in the middle
  final scroll = Rect.fromCenter(center: Offset(w / 2, 300), width: 250, height: 360);
  c.drawRect(scroll.inflate(14), _fill(const Color(0xFF7A2E22)));
  c.drawRect(scroll, _fill(const Color(0xFFFBF8F0)));
  c.drawArc(Rect.fromCircle(center: Offset(w / 2, 290), radius: 82), -1.3, 5.6, false,
      Paint()..color = const Color(0xFF1C1C1C)..style = PaintingStyle.stroke..strokeWidth = 22..strokeCap = StrokeCap.round);
  // belt rack on the right
  c.drawRect(const Rect.fromLTWH(960, 210, 420, 14), _fill(const Color(0xFF4E3220)));
  const belts = [Colors.white, Color(0xFFF2CF3A), Color(0xFFF08A2E), Color(0xFF3FA357), Color(0xFF2F6BD0), Color(0xFF7A4A2A), Color(0xFF151515), Color(0xFFD62B24)];
  for (var i = 0; i < belts.length; i++) {
    final x = 985.0 + i * 50;
    c.drawRect(Rect.fromLTWH(x, 222, 26, 230 - (i % 3) * 30), _fill(belts[i]));
    c.drawRect(Rect.fromLTWH(x, 222, 26, 230 - (i % 3) * 30), Paint()..color = Colors.black26..style = PaintingStyle.stroke..strokeWidth = 2);
  }
  // a rack of wooden staffs on the left
  for (var i = 0; i < 5; i++) {
    c.drawLine(Offset(300 + i * 34.0, 180), Offset(320 + i * 34.0, 520), Paint()..color = const Color(0xFF8A5A33)..strokeWidth = 12..strokeCap = StrokeCap.round);
  }
  c.drawRect(const Rect.fromLTWH(280, 470, 200, 16), _fill(const Color(0xFF4E3220)));
  // polished floor in perspective
  c.drawRect(Rect.fromLTWH(0, floorTop, w, h - floorTop), _linear(const Offset(0, floorTop), Offset(0, h), const [Color(0xFFC89361), Color(0xFF9C6A3E)]));
  final plank = Paint()
    ..color = const Color(0xFF7D532F).withValues(alpha: 0.55)
    ..strokeWidth = 3;
  for (var i = -12; i <= 12; i++) {
    c.drawLine(Offset(w / 2 + i * 60, floorTop), Offset(w / 2 + i * 190, h), plank);
  }
  c.drawRect(Rect.fromLTWH(0, floorTop - 10, w, 14), _fill(const Color(0xFF5A3A22)));
}

void _gateMat(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, _linear(Offset.zero, Offset(0, h), const [Color(0xFF08142E), Color(0xFF13274D)]));
  for (final x in const [0.25, 0.5, 0.75]) {
    final o = Offset(w * x, -40);
    c.drawPath(
      Path()..moveTo(o.dx - 30, 0)..lineTo(o.dx + 30, 0)..lineTo(o.dx + 260, h * 0.75)..lineTo(o.dx - 260, h * 0.75)..close(),
      _linear(o, Offset(o.dx, h * 0.75), [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0)]),
    );
  }
  _mat(c, s, 430);
  // the two starting lines
  final white = Paint()
    ..color = Colors.white.withValues(alpha: 0.85)
    ..strokeWidth = 8;
  c.drawLine(Offset(w * 0.42, 610), Offset(w * 0.47, 610), white);
  c.drawLine(Offset(w * 0.53, 610), Offset(w * 0.58, 610), white);
}
