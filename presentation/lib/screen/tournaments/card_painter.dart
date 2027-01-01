import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:presentation/utils/exports.dart';
import 'package:ui_kit/ui_kit.dart';

/// Printed A6 tournament cards (10.5 × 14.8 cm), drawn on a canvas so the same code
/// serves the on-screen preview, the PNG download and the bulk PDF / ZIP export.
///
/// Layout follows the federation's sample: logo top left, tournament title centred,
/// QR code top right; the photo (red frame) with name, birth year and unit beside it;
/// the categories in a framed panel right below; the role (VẬN ĐỘNG VIÊN…) in the bottom band.
/// Details are laid out from the top down, each on one line: long text gets smaller instead
/// of wrapping. Masters move the details area per tournament ([CardLayout]) so it fits their template.

/// Top and bottom edges (mm) of the details area in the default layout.
const double kCardInfoTop = 35;
const double kCardInfoBottom = kCardHeightMm - 25;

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

  /// The federation logo, and the tournament's own logo when it has one: [layout] picks which.
  final ui.Image? logo;
  final CardLogoArt? tournamentLogo;
  final ui.Image? portrait;

  /// Where the details sit (the tournament's layout).
  final CardLayout layout;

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
    this.tournamentLogo,
    this.portrait,
    this.layout = CardLayout.standard,
  });

  CardData withLayout(CardLayout layout) => CardData(
        title: title,
        official: official,
        role: role,
        fullName: fullName,
        birthYear: birthYear,
        club: club,
        categories: categories,
        qrData: qrData,
        background: background,
        customTemplate: customTemplate,
        logo: logo,
        tournamentLogo: tournamentLogo,
        portrait: portrait,
        layout: layout,
      );
}

/// Draws [d] scaled to [size] (any size with the A6 ratio).
void paintCard(Canvas canvas, Size size, CardData d) {
  final k = size.width / kCardWidthMm;
  final l = d.layout;
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  canvas.scale(k);
  const page = Rect.fromLTWH(0, 0, kCardWidthMm, kCardHeightMm);

  // background
  canvas.drawRect(page, Paint()..color = UIColor.cardSkyBottom);
  if (d.background != null) {
    paintImage(canvas: canvas, rect: page, image: d.background!, fit: BoxFit.fill, filterQuality: FilterQuality.high);
  }

  final qrTop = d.qrData != null && l.qrTopRight;
  final qrRect = Rect.fromLTWH(kCardWidthMm - 4.5 - l.qrSize, 4.5, l.qrSize, l.qrSize);

  // header: a custom template already carries the logo and title
  if (!d.customTemplate) {
    const logoRect = Rect.fromLTWH(4.5, 4.5, 24, 24);
    final own = l.logo == CardLogo.tournament ? d.tournamentLogo : null;
    if (own != null) {
      paintCardLogoArt(canvas, logoRect, own);
    } else {
      canvas.drawOval(logoRect, Paint()..color = UIColor.white);
    }
    if (own == null && d.logo != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(logoRect.deflate(0.7)));
      paintImage(
        canvas: canvas,
        rect: logoRect.deflate(0.7),
        image: d.logo!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
      canvas.restore();
    }
    // title between the logo and the QR code (centred on the card when there is no code), at most
    // 3 lines; its first line starts at the middle of the logo and of the code, never higher
    final left = logoRect.right + 2;
    final right = qrTop ? qrRect.left - 2 : kCardWidthMm - left;
    final top = qrTop && qrRect.center.dy > logoRect.center.dy ? qrRect.center.dy : logoRect.center.dy;
    final height = (l.infoTop - 2 - top).clamp(8.0, 40.0);
    _fit(d.title.toUpperCase(), UIColor.cardRed, width: right - left, height: height, maxSize: 7.4, maxLines: 3, outline: 0.2)
        .paint(canvas, Offset(left, top));
  }
  if (qrTop) _qr(canvas, qrRect, d.qrData!);

  if (d.official) {
    _paintOfficial(canvas, d, qrTop: qrTop);
  } else {
    _paintAthlete(canvas, d, qrTop: qrTop);
  }

  // role band: athletes' templates print "VẬN ĐỘNG VIÊN" themselves; one officials'
  // template serves three roles, so the role is always drawn there.
  if (!d.customTemplate || d.official) {
    final band = (kCardHeightMm - l.infoBottom - 6).clamp(7.0, 30.0);
    _fit(d.role.toUpperCase(), UIColor.cardRed, width: 97, height: band, maxSize: 11.5, minSize: 4, outline: 0.24)
        .paint(canvas, Offset(4, l.infoBottom + 3), boxHeight: band);
  }
  canvas.restore();
}

void _paintAthlete(Canvas canvas, CardData d, {required bool qrTop}) {
  final l = d.layout;
  final m = l.margin;
  final photo = Rect.fromLTWH(m, l.infoTop + 2.5, 28, 37.5);
  _portrait(canvas, photo, d.portrait);

  // name, birth year and unit beside the photo, one line each
  final x = photo.right + 4;
  final w = kCardWidthMm - m - x;
  var y = l.infoTop + 2.5;
  y = _label(canvas, 'HỌ VÀ TÊN', x, y, w, TextAlign.left);
  final name = _fit(d.fullName.trim(), UIColor.cardBlue, width: w, height: 7, maxSize: 5.8, align: TextAlign.left);
  name.paint(canvas, Offset(x, y));
  y += name.height + 1.8;
  y = _label(canvas, 'NĂM SINH', x, y, w, TextAlign.left);
  final year = _fit('${d.birthYear ?? ''}', UIColor.cardRed, width: w, height: 7, maxSize: 5.2, align: TextAlign.left);
  year.paint(canvas, Offset(x, y));
  y += year.height + 1.8;
  y = _label(canvas, 'ĐƠN VỊ', x, y, w, TextAlign.left);
  final club = _fit(d.club.toUpperCase(), UIColor.cardRed, width: w, height: 8, maxSize: 6.4, align: TextAlign.left);
  club.paint(canvas, Offset(x, y));
  y += club.height;

  // categories panel right below the photo, across the card, one line per category; without
  // the top-right QR the code comes below the panel
  const pad = 1.6;
  const qrMin = 12.0;
  final qrBelow = d.qrData != null && !qrTop;
  final top = (y > photo.bottom ? y : photo.bottom) + 3;
  final bottom = l.infoBottom - 1;
  final right = kCardWidthMm - m;
  final innerWidth = right - m - 2 * pad;
  final heading = _fit('NỘI DUNG THI ĐẤU', UIColor.cardNavy, width: innerWidth, height: 7, maxSize: 5.4);
  final categories = d.categories.map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
  final room = bottom - top - 2 * pad - heading.height - 0.8 - (qrBelow ? qrMin + 2 : 0);
  final list = categories.isEmpty || room < 2
      ? null
      : _fit(categories.join('\n'), UIColor.cardRed,
          width: innerWidth, height: room, maxSize: 4.2, minSize: 1.8, maxLines: categories.length);
  final content = 2 * pad + heading.height + (list == null ? 0 : 0.8 + list.height);
  final panelTop = top;
  final panelBottom = top + content < bottom ? top + content : bottom;
  final panel = RRect.fromRectAndRadius(Rect.fromLTRB(m, panelTop, right, panelBottom), const Radius.circular(2.2));
  canvas.drawRRect(panel, Paint()..color = UIColor.cardPanel);
  canvas.drawRRect(
    panel,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.35
      ..color = UIColor.cardPanelLine,
  );
  heading.paint(canvas, Offset(m + pad, panelTop + pad));
  list?.paint(canvas, Offset(m + pad, panelTop + pad + heading.height + 0.8));
  if (qrBelow) {
    final side = (bottom - panelBottom - 2).clamp(qrMin, l.qrSize);
    _qr(canvas, Rect.fromLTWH((kCardWidthMm - side) / 2, panelBottom + 2, side, side), d.qrData!);
  }
}

void _paintOfficial(Canvas canvas, CardData d, {required bool qrTop}) {
  final l = d.layout;
  final m = l.margin;
  final photo = Rect.fromLTWH((kCardWidthMm - 30) / 2, l.infoTop + 2, 30, 40);
  _portrait(canvas, photo, d.portrait);
  final w = kCardWidthMm - 2 * m;
  var y = photo.bottom + 2.5;
  // name and unit centred below the photo, one line each
  final name = _fit(d.fullName.trim(), UIColor.cardBlue, width: w, height: 8, maxSize: 6.4);
  name.paint(canvas, Offset(m, y));
  y += name.height + 1.2;
  y = _label(canvas, 'ĐƠN VỊ', m, y, w, TextAlign.center);
  final club = _fit(d.club.toUpperCase(), UIColor.cardRed, width: w, height: 8, maxSize: 6);
  club.paint(canvas, Offset(m, y));
  y += club.height + 1.5;
  if (d.qrData != null && !qrTop) {
    final side = (l.infoBottom - 1 - y).clamp(12.0, l.qrSize);
    _qr(canvas, Rect.fromLTWH((kCardWidthMm - side) / 2, l.infoBottom - 1 - side, side, side), d.qrData!);
  }
}

/// Small navy caption ("HỌ VÀ TÊN"); returns the y below it.
double _label(Canvas canvas, String text, double x, double y, double width, TextAlign align) {
  final t = _fit(text, UIColor.cardNavy, width: width, height: 4, maxSize: 3, align: align);
  t.paint(canvas, Offset(x, y));
  return y + t.height + 0.6;
}

/// Photo in a thin red frame (as in the federation's sample).
void _portrait(Canvas canvas, Rect rect, ui.Image? image) {
  canvas.drawRect(rect.inflate(0.9), Paint()..color = UIColor.white);
  if (image != null) {
    paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.cover, filterQuality: FilterQuality.high);
  } else {
    canvas.drawRect(rect, Paint()..color = UIColor.cardSkyTop);
    _fit('ẢNH 3×4', UIColor.cardNavy, width: rect.width, height: 5, maxSize: 3.4)
        .paint(canvas, Offset(rect.left, rect.center.dy - 2.2));
  }
  canvas.drawRect(
    rect.inflate(0.45),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = UIColor.cardRed,
  );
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
  background ??= await images.asset(pickArt(kCardArt, tournament?.cardLayout.background).asset);
  final code = group.map((r) => r.cardCode).whereType<String>().firstOrNull;
  return CardData(
    title: tournament?.name ?? 'Giải đấu',
    official: official,
    role: official ? officialRole(group) : 'Vận động viên',
    fullName: first.fullName,
    birthYear: first.birthYear,
    club: state.unitName(first.tournamentId, first.clubId),
    // the card prints bare category names, as in the federation's sample, in the tournament's order
    categories: official
        ? const []
        : (tournament?.inCategoryOrder([for (final r in group) r.category]) ?? sortCategories([for (final r in group) r.category])),
    qrData: code == null ? null : cardLink(code),
    background: background,
    customTemplate: custom,
    logo: custom ? null : await cardLogo(state, images),
    tournamentLogo: custom ? null : await tournamentCardLogo(state, images, tournament),
    portrait: portraitUrl == null ? null : await images.network(portraitUrl),
    layout: tournament?.cardLayout ?? CardLayout.standard,
  );
}

/// The tournament's own logo when its cards print it (null: they print the federation's).
Future<CardLogoArt?> tournamentCardLogo(AppState state, CardImages images, Tournament? tournament) async {
  final path = tournament?.logoPath;
  if (path == null || tournament!.cardLayout.logo != CardLogo.tournament) return null;
  final image = await images.network(state.publicImageUrl(path));
  return image == null ? null : cardLogoArt(image);
}

/// A tournament logo ready for the card: the part of [image] that holds the logo, without the
/// plain background around it, and whether the logo is round.
class CardLogoArt {
  final ui.Image image;
  final Rect source;
  final bool round;

  const CardLogoArt(this.image, this.source, {this.round = false});
}

/// Side of the copy [cardLogoArt] looks at: enough to find the logo, quick on any upload.
const _logoScanSide = 256;

/// Finds the logo on [image] (see `findLogoBox`). A picture without a plain background, or one
/// whose pixels cannot be read, is used whole as a rectangle.
Future<CardLogoArt> cardLogoArt(ui.Image image) async {
  final whole = CardLogoArt(image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()));
  try {
    final k = (_logoScanSide / (image.width > image.height ? image.width : image.height)).clamp(0.0, 1.0);
    final w = (image.width * k).round().clamp(1, _logoScanSide);
    final h = (image.height * k).round().clamp(1, _logoScanSide);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      whole.source,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final small = await recorder.endRecording().toImage(w, h);
    final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    small.dispose();
    if (data == null) return whole;
    final box = findLogoBox(data.buffer.asUint8List(), w, h);
    if (box == null) return whole;
    // back to the picture's own pixels, one scan pixel wider on each side
    final sx = image.width / w;
    final sy = image.height / h;
    final source = Rect.fromLTRB((box.left - 1) * sx, (box.top - 1) * sy, (box.left + box.width + 1) * sx, (box.top + box.height + 1) * sy)
        .intersect(whole.source);
    return CardLogoArt(image, source, round: box.round);
  } catch (_) {
    return whole;
  }
}

/// Draws a tournament logo in the card's logo square [slot]: a round emblem in a white circle,
/// as the federation logo, any other shape whole in a white rounded box that hugs it.
void paintCardLogoArt(Canvas canvas, Rect slot, CardLogoArt art) {
  final src = art.source;
  final white = Paint()..color = UIColor.white;
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (art.round) {
    canvas.drawOval(slot, white);
    final inner = slot.deflate(0.7);
    final scale = inner.width / ((src.width > src.height ? src.width : src.height) * 1.04);
    final dst = Rect.fromCenter(center: inner.center, width: src.width * scale, height: src.height * scale);
    canvas.save();
    canvas.clipPath(Path()..addOval(inner));
    canvas.drawImageRect(art.image, src, dst, paint);
    canvas.restore();
    return;
  }
  const pad = 1.4;
  final room = slot.width - 2 * pad;
  final scale = room / (src.width > src.height ? src.width : src.height);
  final w = src.width * scale;
  final h = src.height * scale;
  final box = Rect.fromCenter(center: slot.center, width: w + 2 * pad, height: h + 2 * pad);
  final radius = (box.shortestSide / 4).clamp(1.5, 4.0);
  canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(radius)), white);
  canvas.drawImageRect(art.image, src, Rect.fromCenter(center: slot.center, width: w, height: h), paint);
}

/// The federation logo chosen by masters, else the bundled one.
Future<ui.Image?> cardLogo(AppState state, CardImages images) async {
  final url = state.logoUrl;
  return (url == null ? null : await images.network(url)) ?? await images.asset(_logoAsset);
}

/// Resolution of every card the site exports: the federation prints at 600 dpi.
const double kCardDpi = 600;

/// Most cards in one exported file: a card weighs about 1.6 MB at 600 dpi, so a whole tournament in
/// one file could run the browser out of memory.
const int kCardsPerFile = 100;

/// Name (without extension) of the file holding card number [index] out of [total].
String cardBatchName(String base, int index, int total) =>
    total <= kCardsPerFile ? base : '${base}_phan_${index ~/ kCardsPerFile + 1}';

/// Pixel size of a card rendered at [dpi].
Size cardPixels(double dpi) => Size(
      (kCardWidthMm / 25.4 * dpi).roundToDouble(),
      (kCardHeightMm / 25.4 * dpi).roundToDouble(),
    );

Future<ui.Image> renderCard(CardData d, {double dpi = kCardDpi}) {
  final size = cardPixels(dpi);
  final recorder = ui.PictureRecorder();
  paintCard(Canvas(recorder), size, d);
  final picture = recorder.endRecording();
  return picture.toImage(size.width.toInt(), size.height.toInt()).whenComplete(picture.dispose);
}

Future<Uint8List> renderCardPng(CardData d, {double dpi = kCardDpi}) async {
  final image = await renderCard(d, dpi: dpi);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<Uint8List> renderCardJpeg(CardData d, {double dpi = kCardDpi}) async {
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
