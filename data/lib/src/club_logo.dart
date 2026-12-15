/// Club logos: any picture the club uploads becomes a round PNG with a transparent outside.
///
/// The circle is found automatically. When the picture has a plain background (white,
/// one colour or transparent), the logo is located on it: a round emblem is cut along its
/// own edge, any other shape (square badge, wide lettering) gets a circle around all of it.
/// A photo without a plain background is cut to its centred square.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Below this alpha a pixel counts as transparent.
const _alphaCut = 24;

/// Corners within this distance (per channel) share one background colour.
const _cornerTolerance = 28;

/// A pixel differs from the background by more than this on some channel: part of the logo.
const _contentTolerance = 40;

/// Square of the source picture that becomes the round logo, in source pixels. It may reach
/// past the picture; that part is filled with [background] (r, g, b), or left transparent.
class LogoCrop {
  final double left;
  final double top;
  final double side;
  final List<int>? background;

  const LogoCrop({required this.left, required this.top, required this.side, this.background});

  @override
  String toString() => 'LogoCrop($left, $top, $side, $background)';
}

/// Where a logo sits on a picture with a plain background, in source pixels, and whether it
/// is a round emblem (the corners of its box are empty).
class LogoBox {
  final int left;
  final int top;
  final int width;
  final int height;
  final bool round;

  /// The plain background (r, g, b), or null when it is transparent.
  final List<int>? background;

  const LogoBox({required this.left, required this.top, required this.width, required this.height, required this.round, this.background});

  @override
  String toString() => 'LogoBox($left, $top, $width × $height, round: $round, $background)';
}

/// Picks the square to cut from an RGBA picture of [width] × [height] (see the library doc).
LogoCrop logoCrop(Uint8List rgba, int width, int height) {
  final box = findLogoBox(rgba, width, height);
  if (box == null) {
    return LogoCrop(
      left: (width - min(width, height)) / 2,
      top: (height - min(width, height)) / 2,
      side: min(width, height).toDouble(),
    );
  }
  final bw = box.width;
  final bh = box.height;
  final side = box.round ? max(bw, bh) * 1.06 : sqrt(bw * bw + bh * bh) * 1.04;
  return LogoCrop(left: box.left + bw / 2 - side / 2, top: box.top + bh / 2 - side / 2, side: side, background: box.background);
}

/// Finds the logo on an RGBA picture of [width] × [height] with a plain background (white,
/// one colour or transparent); null for a picture without one (a photo) or with nothing on it.
LogoBox? findLogoBox(Uint8List rgba, int width, int height) {
  int at(int x, int y) => (y * width + x) * 4;

  bool clear(int i) => rgba[i + 3] < _alphaCut;
  final corners = [at(0, 0), at(width - 1, 0), at(0, height - 1), at(width - 1, height - 1)];
  // null: transparent background
  final List<int>? background;
  if (corners.every(clear)) {
    background = null;
  } else {
    if (corners.any(clear)) return null;
    final mean = [for (var c = 0; c < 3; c++) (corners.fold<int>(0, (s, i) => s + rgba[i + c]) / 4).round()];
    bool near(int i) => [for (var c = 0; c < 3; c++) (rgba[i + c] - mean[c]).abs()].every((d) => d <= _cornerTolerance);
    if (!corners.every(near)) return null;
    background = mean;
  }

  bool content(int x, int y) {
    final i = at(x, y);
    if (clear(i)) return false;
    if (background == null) return true;
    for (var c = 0; c < 3; c++) {
      if ((rgba[i + c] - background[c]).abs() > _contentTolerance) return true;
    }
    return false;
  }

  // Box of the logo: rows and columns with more than a speck of content (JPEG noise is ignored).
  final rows = List<int>.filled(height, 0);
  final cols = List<int>.filled(width, 0);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (content(x, y)) {
        rows[y]++;
        cols[x]++;
      }
    }
  }
  final minRow = max(1, (width * 0.004).round());
  final minCol = max(1, (height * 0.004).round());
  final y0 = rows.indexWhere((n) => n >= minRow);
  final x0 = cols.indexWhere((n) => n >= minCol);
  if (y0 < 0 || x0 < 0) return null;
  final y1 = rows.lastIndexWhere((n) => n >= minRow);
  final x1 = cols.lastIndexWhere((n) => n >= minCol);
  final bw = x1 - x0 + 1;
  final bh = y1 - y0 + 1;

  // A round emblem leaves the corners of its box empty; points up to 12% in along each
  // diagonal lie outside an inscribed circle.
  bool emptyCorner(int sx, int sy) {
    for (final t in const [0.0, 0.04, 0.08, 0.12]) {
      final x = sx < 0 ? (x1 - t * bw).round() : (x0 + t * bw).round();
      final y = sy < 0 ? (y1 - t * bh).round() : (y0 + t * bh).round();
      if (content(x.clamp(0, width - 1), y.clamp(0, height - 1))) return false;
    }
    return true;
  }

  final round = emptyCorner(1, 1) && emptyCorner(-1, 1) && emptyCorner(1, -1) && emptyCorner(-1, -1);
  return LogoBox(left: x0, top: y0, width: bw, height: bh, round: round, background: background);
}

/// Round PNG (at most [size] px, never enlarged past the source) of the picture in [bytes],
/// with a transparent outside; null when the bytes are not a readable image.
Uint8List? circularLogo(Uint8List bytes, {int size = 400}) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes, frame: 0);
  } catch (_) {
    return null;
  }
  if (decoded == null || decoded.width < 8 || decoded.height < 8) return null;
  // an added alpha channel is opaque; no `alpha:` argument, which would overwrite an existing one
  final src = decoded.convert(format: img.Format.uint8, numChannels: 4);
  final w = src.width;
  final h = src.height;
  final px = src.getBytes(order: img.ChannelOrder.rgba);
  final crop = logoCrop(px, w, h);
  final bg = crop.background;

  final n = max(64, min(size, crop.side.floor()));
  final scale = crop.side / n;
  final radius = n / 2;
  final out = Uint8List(n * n * 4);
  for (var oy = 0; oy < n; oy++) {
    for (var ox = 0; ox < n; ox++) {
      final dx = ox + 0.5 - radius;
      final dy = oy + 0.5 - radius;
      // anti-aliased edge: full inside, fading over one pixel
      final cover = (radius - sqrt(dx * dx + dy * dy) + 0.5).clamp(0.0, 1.0);
      if (cover == 0) continue;
      // average the source pixels under this output pixel (alpha-weighted, no dark fringes)
      final sx0 = crop.left + ox * scale;
      final sy0 = crop.top + oy * scale;
      final ix0 = sx0.floor();
      final iy0 = sy0.floor();
      final ix1 = max(ix0 + 1, (sx0 + scale).ceil());
      final iy1 = max(iy0 + 1, (sy0 + scale).ceil());
      var r = 0, g = 0, b = 0, a = 0, count = 0;
      for (var y = iy0; y < iy1; y++) {
        for (var x = ix0; x < ix1; x++) {
          count++;
          if (x >= 0 && y >= 0 && x < w && y < h) {
            final i = (y * w + x) * 4;
            final pa = px[i + 3];
            r += px[i] * pa;
            g += px[i + 1] * pa;
            b += px[i + 2] * pa;
            a += pa;
          } else if (bg != null) {
            r += bg[0] * 255;
            g += bg[1] * 255;
            b += bg[2] * 255;
            a += 255;
          }
        }
      }
      if (a == 0) continue;
      final o = (oy * n + ox) * 4;
      out[o] = (r / a).round();
      out[o + 1] = (g / a).round();
      out[o + 2] = (b / a).round();
      out[o + 3] = (a / count * cover).round();
    }
  }
  final image = img.Image.fromBytes(width: n, height: n, bytes: out.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
  return img.encodePng(image);
}
