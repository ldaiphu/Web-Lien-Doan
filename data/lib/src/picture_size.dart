/// Pictures made no larger than they are shown: a portrait at about 900 × 1200 is sharp on the screen
/// and on an A6 card (30 × 40 mm at 300 dpi needs 354 × 472) and prints up to 10 × 15 cm, a logo at 512 px, a background at
/// 2400 px. A phone photo picked as it is (often a PNG screenshot or a 4000 px JPEG) weighed up to
/// 2–3 MB on the live site; the same picture fitted here is a JPEG of a tenth of that.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The longest sides a picture of each kind keeps.
enum PictureKind {
  /// A member's or an entry's portrait (3 × 4).
  portrait(900, 1200),

  /// A logo (the federation's, a tournament's): keeps its transparency.
  logo(512, 512),

  /// A background, a cover, a news photo.
  background(2400, 2400),

  /// The small copy of a photo in a club's "Kho ảnh".
  thumbnail(480, 480),

  /// A paper (certificate, decision): kept readable.
  document(1600, 2264);

  final int maxWidth;
  final int maxHeight;

  const PictureKind(this.maxWidth, this.maxHeight);
}

/// A fitted picture: its bytes and MIME type.
typedef FittedPicture = ({Uint8List bytes, String mimeType});

/// [bytes] fitted inside [kind]'s box, as a JPEG (quality [quality]), or as a PNG when the picture
/// has transparency that shows (a logo). A picture already small enough and light enough is kept
/// as it is. Null when the bytes are not a picture this can read (the caller keeps the original).
FittedPicture? fitPicture(Uint8List bytes, PictureKind kind, {int quality = 85}) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;
  var src = decoded.frames.length > 1 ? decoded.frames.first : decoded;
  final scale = [kind.maxWidth / src.width, kind.maxHeight / src.height, 1.0].reduce((a, b) => a < b ? a : b);
  final alpha = src.hasAlpha && _showsAlpha(src);
  // already fits and is light: keep the original bytes (and their format)
  if (scale >= 1 && bytes.length <= _lightBytes(kind)) return null;
  if (scale < 1) {
    src = img.copyResize(src, width: (src.width * scale).round(), height: (src.height * scale).round(), interpolation: img.Interpolation.average);
  }
  if (alpha) {
    final png = img.encodePng(src, level: 9);
    return png.length < bytes.length || scale < 1 ? (bytes: png, mimeType: 'image/png') : null;
  }
  // a JPEG has no alpha: flatten on white, as the site shows pictures on white cards
  final flat = src.hasAlpha ? (img.Image(width: src.width, height: src.height)..clear(img.ColorRgb8(255, 255, 255))) : null;
  if (flat != null) img.compositeImage(flat, src);
  final jpg = img.encodeJpg(flat ?? src, quality: quality);
  return jpg.length < bytes.length || scale < 1 ? (bytes: jpg, mimeType: 'image/jpeg') : null;
}

/// Bytes under which a picture that already fits is left alone.
int _lightBytes(PictureKind kind) => switch (kind) {
      PictureKind.portrait => 300 * 1024,
      PictureKind.logo => 150 * 1024,
      PictureKind.background => 600 * 1024,
      PictureKind.thumbnail => 60 * 1024,
      PictureKind.document => 900 * 1024,
    };

/// True when some pixel is not fully opaque (a PNG may carry an alpha channel it never uses).
bool _showsAlpha(img.Image src) {
  // a grid of about 200 × 200 samples, the corners included
  final sx = (src.width / 200).ceil().clamp(1, src.width), sy = (src.height / 200).ceil().clamp(1, src.height);
  for (var y = 0; y < src.height; y += sy) {
    for (var x = 0; x < src.width; x += sx) {
      final p = src.getPixel(x, y);
      if (p.a < p.maxChannelValue) return true;
    }
  }
  final last = src.getPixel(src.width - 1, src.height - 1);
  return last.a < last.maxChannelValue;
}

/// How far masters' "Thu nhỏ ảnh chân dung" has gone: portraits looked at, made lighter, already
/// light, unreadable, and the bytes before and after of those made lighter.
class PortraitShrink {
  final int total;
  final int done;
  final int shrunk;
  final int light;
  final int failed;
  final int bytesBefore;
  final int bytesAfter;

  const PortraitShrink({
    required this.total,
    this.done = 0,
    this.shrunk = 0,
    this.light = 0,
    this.failed = 0,
    this.bytesBefore = 0,
    this.bytesAfter = 0,
  });

  PortraitShrink next({bool shrunk = false, bool light = false, bool failed = false, int before = 0, int after = 0}) =>
      PortraitShrink(
        total: total,
        done: done + 1,
        shrunk: this.shrunk + (shrunk ? 1 : 0),
        light: this.light + (light ? 1 : 0),
        failed: this.failed + (failed ? 1 : 0),
        bytesBefore: bytesBefore + before,
        bytesAfter: bytesAfter + after,
      );
}
