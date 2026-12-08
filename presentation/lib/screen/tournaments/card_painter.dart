import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:ui_kit/ui_kit.dart';

/// Printed A6 tournament cards (10.5 × 14.8 cm), drawn on a canvas so the same code
/// serves the on-screen preview, the PNG download and the bulk PDF / ZIP export.
///
/// Layout follows the federation's samples: logo and tournament title in the top
/// 3.5 cm, the person's details between 3.5 cm from the top and 2.5 cm from the
/// bottom, the role (VẬN ĐỘNG VIÊN, HUẤN LUYỆN VIÊN…) in the bottom 2.5 cm.
/// All text is Paytone One in capitals.

/// Top and bottom edges (mm) of the area reserved for the person's details.
const double kCardInfoTop = 35;
const double kCardInfoBottom = kCardHeightMm - 25;

const String kDefaultCardBackground = 'assets/images/card_bg_a6.png';
const String _logoAsset = 'assets/images/logo.png';

/// Everything one card needs, images already decoded.
class CardData {
  final String title;
  final bool official;

  /// Printed in the bottom band: VẬN ĐỘNG VIÊN, TRƯỞNG ĐOÀN, HUẤN LUYỆN VIÊN…
  final String role;
  final String fullName;
  final int? birthYear;
  final String club;

  /// Category names of an athlete (bare names, without age group or team size).
  final List<String> categories;

  /// Link behind the QR code (null draws no code).
  final String? qrData;

  /// The tournament's own template (phôi) when [customTemplate], else the default background.
  final ui.Image? background;
  final bool customTemplate;
  final ui.Image? logo;
  final ui.Image? portrait;

  const CardData({
    required this.title,
    required this.official,
    required this.role,
    required this.fullName,
    required this.birthYear,
    required this.club,
    this.categories = const [],
    this.qrData,
    this.background,
    this.customTemplate = false,
    this.logo,
    this.portrait,
  });
}

/// Draws [d] scaled to [size] (any size with the A6 ratio).
void paintCard(Canvas canvas, Size size, CardData d) {
  final k = size.width / kCardWidthMm;
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  canvas.scale(k);
  const page = Rect.fromLTWH(0, 0, kCardWidthMm, kCardHeightMm);

  // background
  canvas.drawRect(page, Paint()..color = UIColor.cardSkyBottom);
  if (d.background != null) {
    paintImage(canvas: canvas, rect: page, image: d.background!, fit: BoxFit.fill, filterQuality: FilterQuality.high);
  }

  // header: a custom template already carries the logo and title
  if (!d.customTemplate) {
    const logoRect = Rect.fromLTWH(4.5, 4.5, 27, 27);
    canvas.drawOval(logoRect, Paint()..color = UIColor.white);
    if (d.logo != null) {
      paintImage(
        canvas: canvas,
        rect: logoRect.deflate(0.8),
        image: d.logo!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
    }
    _fit(d.title.toUpperCase(), UIColor.cardRed, width: 65, height: 26, maxSize: 7.4, maxLines: 3, outline: 0.2)
        .paint(canvas, const Offset(36, 5), boxHeight: 26);
  }

  if (d.official) {
    _paintOfficial(canvas, d);
  } else {
    _paintAthlete(canvas, d);
  }

  // role band: athletes' templates print "VẬN ĐỘNG VIÊN" themselves; one officials'
  // template serves three roles, so the role is always drawn there.
  if (!d.customTemplate || d.official) {
    _fit(d.role.toUpperCase(), UIColor.cardRed, width: 97, height: 16, maxSize: 11.5, minSize: 5, outline: 0.24)
        .paint(canvas, const Offset(4, kCardInfoBottom + 3.5), boxHeight: 16);
  }
  canvas.restore();
}

void _paintAthlete(Canvas canvas, CardData d) {
  const photo = Rect.fromLTWH(6, kCardInfoTop + 2.5, 30, 40);
  _portrait(canvas, photo, d.portrait);

  const x = 40.0, w = 60.0;
  var y = kCardInfoTop + 2.5;
  y = _label(canvas, 'HỌ VÀ TÊN', x, y, w, TextAlign.left);
  final name = _fit(d.fullName.toUpperCase(), UIColor.cardNavy, width: w, height: 12, maxSize: 6, maxLines: 2, align: TextAlign.left);
  name.paint(canvas, Offset(x, y));
  y += name.height + 1.6;
  y = _label(canvas, 'NĂM SINH', x, y, w, TextAlign.left);
  final year = _fit('${d.birthYear ?? ''}', UIColor.cardRed, width: w, height: 7, maxSize: 5.4, align: TextAlign.left);
  year.paint(canvas, Offset(x, y));
  y += year.height + 1.6;
  y = _label(canvas, 'ĐƠN VỊ', x, y, w, TextAlign.left);
  final club = _fit(d.club.toUpperCase(), UIColor.cardRed, width: w, height: 11, maxSize: 5.6, maxLines: 2, align: TextAlign.left);
  club.paint(canvas, Offset(x, y));
  y += club.height;

  // categories (left) and QR (right) share the lower part of the info area
  final qr = d.qrData != null;
  final listWidth = qr ? 69.0 : 93.0;
  var top = (y > photo.bottom ? y : photo.bottom) + 3;
  final heading = _fit('NỘI DUNG THI ĐẤU', UIColor.cardNavy, width: listWidth, height: 7, maxSize: 5.6);
  heading.paint(canvas, Offset(6, top));
  top += heading.height + 1;
  final lines = d.categories.map((c) => c.toUpperCase()).join('\n');
  _fit(lines, UIColor.cardBlue, width: listWidth, height: kCardInfoBottom - 1 - top, maxSize: 4.3, minSize: 1.8, maxLines: 12)
      .paint(canvas, Offset(6, top));
  if (qr) _qr(canvas, Rect.fromLTWH(77.5, kCardInfoBottom - 25, 22, 22), d.qrData!);
}

void _paintOfficial(Canvas canvas, CardData d) {
  const photo = Rect.fromLTWH(37.5, kCardInfoTop + 2, 30, 40);
  _portrait(canvas, photo, d.portrait);
  var y = photo.bottom + 2.5;
  final name = _fit(d.fullName.toUpperCase(), UIColor.cardNavy, width: 93, height: 13, maxSize: 6.6, maxLines: 2);
  name.paint(canvas, Offset(6, y));
  y += name.height + 1.2;
  y = _label(canvas, 'ĐƠN VỊ', 6, y, 93, TextAlign.center);
  final club = _fit(d.club.toUpperCase(), UIColor.cardRed, width: 93, height: 11, maxSize: 6, maxLines: 2);
  club.paint(canvas, Offset(6, y));
  y += club.height + 1.5;
  if (d.qrData != null) {
    final side = (kCardInfoBottom - 1 - y).clamp(14.0, 20.0);
    _qr(canvas, Rect.fromLTWH((kCardWidthMm - side) / 2, kCardInfoBottom - 1 - side, side, side), d.qrData!);
  }
}

/// Small navy caption ("HỌ VÀ TÊN"); returns the y below it.
double _label(Canvas canvas, String text, double x, double y, double width, TextAlign align) {
  final t = _fit(text, UIColor.cardNavy, width: width, height: 4, maxSize: 3, align: align);
  t.paint(canvas, Offset(x, y));
  return y + t.height + 0.6;
}

void _portrait(Canvas canvas, Rect rect, ui.Image? image) {
  canvas.drawRect(rect.inflate(0.8), Paint()..color = UIColor.white);
  if (image != null) {
    paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.cover, filterQuality: FilterQuality.high);
    return;
  }
  canvas.drawRect(rect, Paint()..color = UIColor.cardSkyTop);
  _fit('ẢNH 3×4', UIColor.cardNavy, width: rect.width, height: 5, maxSize: 3.4)
      .paint(canvas, Offset(rect.left, rect.center.dy - 2.2));
}

void _qr(Canvas canvas, Rect rect, String data) {
  canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1.2)), Paint()..color = UIColor.white);
  final modules = qrModules(data);
  final n = modules.length;
  final inner = rect.deflate(1.2);
  final cell = inner.width / n;
  final dark = Paint()
    ..color = UIColor.cardQr
    ..isAntiAlias = false;
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (modules[r][c]) {
        // overlap by a hair so no seams show between modules when scaled
        canvas.drawRect(Rect.fromLTWH(inner.left + c * cell, inner.top + r * cell, cell + 0.02, cell + 0.02), dark);
      }
    }
  }
}

/// A text block laid out at the largest size that fits its box.
class _Fitted {
  final TextPainter fill;
  final TextPainter? stroke;

  _Fitted(this.fill, this.stroke);

  double get height => fill.height;

  /// Paints at [at]; with [boxHeight], centres the block vertically in that height.
  void paint(Canvas canvas, Offset at, {double? boxHeight}) {
    final o = boxHeight == null ? at : at + Offset(0, (boxHeight - fill.height) / 2);
    stroke?.paint(canvas, o);
    fill.paint(canvas, o);
  }
}

_Fitted _fit(
  String text,
  Color color, {
  required double width,
  required double height,
  required double maxSize,
  double minSize = 2,
  int maxLines = 1,
  TextAlign align = TextAlign.center,
  double? outline,
}) {
  TextPainter layout(TextStyle style, {bool ellipsis = false}) => TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: align,
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: ellipsis ? '…' : null,
      )..layout(minWidth: width, maxWidth: width);

  var size = maxSize;
  late TextPainter fill;
  while (true) {
    fill = layout(AppTextStyle.cardDisplay(color, size: size, height: 1.12));
    final fits = !fill.didExceedMaxLines && fill.height <= height && _widest(fill) <= width + 0.01;
    if (fits || size <= minSize) break;
    size = (size - 0.2).clamp(minSize, maxSize);
  }
  if (fill.didExceedMaxLines) fill = layout(AppTextStyle.cardDisplay(color, size: size, height: 1.12), ellipsis: true);
  final stroke = outline == null
      ? null
      : layout(AppTextStyle.cardStroke(UIColor.cardOutline, size * outline, size: size, height: 1.12), ellipsis: fill.didExceedMaxLines);
  return _Fitted(fill, stroke);
}

/// Width of the longest line (a single long word may overflow the box width).
double _widest(TextPainter p) {
  var w = 0.0;
  for (final m in p.computeLineMetrics()) {
    if (m.width > w) w = m.width;
  }
  return w;
}

// ------------------------------------------------------------------ data

/// Registrations of one person in one tournament (several categories → one card).
List<List<Registration>> groupCards(Iterable<Registration> regs) {
  final groups = <String, List<Registration>>{};
  for (final r in regs) {
    groups.putIfAbsent(r.personKey, () => []).add(r);
  }
  final list = groups.values.toList();
  for (final g in list) {
    g.sort((a, b) => (a.createdAt ?? DateTime(2000)).compareTo(b.createdAt ?? DateTime(2000)));
  }
  return list;
}

/// Decoded images shared by every card of one export, released with [dispose].
class CardImages {
  final Map<String, Future<ui.Image?>> _cache = {};
  final List<ui.Image> _owned = [];

  Future<ui.Image?> asset(String name) => _cache.putIfAbsent('asset:$name', () => _resolve(AssetImage(name)));

  Future<ui.Image?> network(String url) => _cache.putIfAbsent(url, () => _resolve(NetworkImage(url)));

  Future<ui.Image?> _resolve(ImageProvider provider) {
    final done = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) {
          final image = info.image.clone();
          _owned.add(image);
          done.complete(image);
        }
        stream.removeListener(listener);
      },
      onError: (_, _) {
        if (!done.isCompleted) done.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return done.future.timeout(const Duration(seconds: 25), onTimeout: () => null);
  }

  void dispose() {
    for (final i in _owned) {
      i.dispose();
    }
    _owned.clear();
    _cache.clear();
  }
}

/// Role printed on an official's card ("TRƯỞNG ĐOÀN", or several joined).
String officialRole(List<Registration> group) {
  final roles = {for (final r in group) r.category.trim()}.where((r) => r.isNotEmpty).toList()
    ..sort((a, b) {
      int rank(String r) {
        final i = kCoachRoles.indexOf(r);
        return i < 0 ? kCoachRoles.length : i;
      }

      return rank(a).compareTo(rank(b));
    });
  return roles.isEmpty ? 'CÁN BỘ ĐƠN VỊ' : roles.join(' – ');
}

/// Builds the card of one person ([group] = that person's registrations).
Future<CardData> buildCardData(AppState state, List<Registration> group, CardImages images) async {
  final first = group.first;
  final official = first.isCoach;
  final tournament = state.tournamentById(first.tournamentId);
  final template = official ? tournament?.coachCardPath : tournament?.athleteCardPath;
  final portraitPath = group.map((r) => r.portraitPath).whereType<String>().firstOrNull ??
      state.athleteById(first.athleteId)?.portraitPath;
  if (portraitPath != null) await state.loadImageUrls([portraitPath]);
  final portraitUrl = portraitPath == null ? null : state.imageUrls[portraitPath];

  ui.Image? background;
  var custom = false;
  if (template != null) {
    background = await images.network(state.publicImageUrl(template));
    custom = background != null;
  }
  background ??= await images.asset(kDefaultCardBackground);
  final code = group.map((r) => r.cardCode).whereType<String>().firstOrNull;
  return CardData(
    title: tournament?.name ?? 'Giải đấu',
    official: official,
    role: official ? officialRole(group) : 'Vận động viên',
    fullName: first.fullName,
    birthYear: first.birthYear,
    club: state.clubName(first.clubId),
    categories: official
        ? const []
        : [for (final r in group) r.category], // the card prints bare category names, as in the federation's sample
    qrData: code == null ? null : cardLink(code),
    background: background,
    customTemplate: custom,
    logo: custom ? null : await images.asset(_logoAsset),
    portrait: portraitUrl == null ? null : await images.network(portraitUrl),
  );
}

/// Pixel size of a card rendered at [dpi].
Size cardPixels(double dpi) => Size(
      (kCardWidthMm / 25.4 * dpi).roundToDouble(),
      (kCardHeightMm / 25.4 * dpi).roundToDouble(),
    );

Future<ui.Image> renderCard(CardData d, {double dpi = 300}) {
  final size = cardPixels(dpi);
  final recorder = ui.PictureRecorder();
  paintCard(Canvas(recorder), size, d);
  final picture = recorder.endRecording();
  return picture.toImage(size.width.toInt(), size.height.toInt()).whenComplete(picture.dispose);
}

Future<Uint8List> renderCardPng(CardData d, {double dpi = 300}) async {
  final image = await renderCard(d, dpi: dpi);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<Uint8List> renderCardJpeg(CardData d, {double dpi = 250}) async {
  final image = await renderCard(d, dpi: dpi);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return rgbaToJpeg(data!.buffer.asUint8List(), image.width, image.height);
  } finally {
    image.dispose();
  }
}

/// On-screen preview of a card.
class CardView extends StatelessWidget {
  final CardData data;
  final double width;

  const CardView({super.key, required this.data, required this.width});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width * kCardHeightMm / kCardWidthMm,
        child: DecoratedBox(
          decoration: const BoxDecoration(boxShadow: [BoxShadow(color: UIColor.shadow, blurRadius: 10, offset: Offset(0, 3))]),
          child: CustomPaint(painter: _CardPainter(data)),
        ),
      );
}

class _CardPainter extends CustomPainter {
  final CardData data;

  _CardPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) => paintCard(canvas, size, data);

  @override
  bool shouldRepaint(_CardPainter old) => old.data != data;
}

/// File name of one card, e.g. "vdv_nguyen_van_a_2010".
String cardFileName(List<Registration> group) {
  final first = group.first;
  return exportFileName([first.isCoach ? 'can bo' : 'vdv', first.fullName, '${first.birthYear}']);
}
