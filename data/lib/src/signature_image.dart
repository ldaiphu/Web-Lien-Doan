import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A Trưởng CLB's signature, made from a photo or a scan of it signed on white paper: the paper
/// becomes transparent, the ink keeps its colour (blue or black pen) with its strength as the
/// alpha, and the picture is cut close around the ink. PNG of at most [maxWidth] px wide.
///
/// Returns null when the picture cannot be read or holds no ink on a light background (a photo
/// of something else, or a dark page).
Uint8List? signatureFromPicture(Uint8List bytes, {int maxWidth = 800}) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null || decoded.width < 8 || decoded.height < 8) return null;
  var src = decoded.convert(numChannels: 4);
  // a phone photo is large: work on at most 1600 px, which keeps the strokes smooth
  if (src.width > 1600) src = img.copyResize(src, width: 1600, interpolation: img.Interpolation.average);

  double lum(img.Pixel p) {
    // a transparent pixel counts as paper
    final a = p.a / p.maxChannelValue;
    final l = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b) / p.maxChannelValue;
    return 1 - a * (1 - l);
  }

  // The paper: a bright percentile of the picture (shadows and the ink stay below it). The ink:
  // a dark one. A page without a clear gap between them has no signature to cut.
  final samples = <double>[];
  final step = max(1, (src.width * src.height / 40000).floor());
  var i = 0;
  for (final p in src) {
    if (i++ % step == 0) samples.add(lum(p));
  }
  samples.sort();
  final paper = samples[(samples.length * 0.9).floor().clamp(0, samples.length - 1)];
  final ink = samples[(samples.length * 0.002).floor()];
  if (paper < 0.45 || paper - ink < 0.25) return null;

  // Everything lighter than this is paper; darker, ink with its strength as alpha. The band
  // between them keeps the strokes' edges soft.
  final clear = paper - (paper - ink) * 0.25;
  final solid = paper - (paper - ink) * 0.7;
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  var minX = src.width, minY = src.height, maxX = -1, maxY = -1;
  for (final p in src) {
    final l = lum(p);
    if (l >= clear) continue;
    final a = l <= solid ? 1.0 : (clear - l) / (clear - solid);
    out.setPixelRgba(p.x, p.y, p.r, p.g, p.b, (a * 255).round());
    if (a > 0.5) {
      minX = min(minX, p.x);
      minY = min(minY, p.y);
      maxX = max(maxX, p.x);
      maxY = max(maxY, p.y);
    }
  }
  if (maxX < 0) return null;

  // a little room around the strokes
  final pad = max(4, ((maxX - minX + maxY - minY) * 0.02).round());
  final x = max(0, minX - pad), y = max(0, minY - pad);
  final w = min(out.width, maxX + pad + 1) - x, h = min(out.height, maxY + pad + 1) - y;
  var cut = img.copyCrop(out, x: x, y: y, width: w, height: h);
  if (cut.width > maxWidth) cut = img.copyResize(cut, width: maxWidth, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodePng(cut));
}

/// Width over height of a PNG made by [signatureFromPicture] (1 when it cannot be read).
double signatureAspect(Uint8List png) {
  final d = img.decodePng(png);
  return d == null || d.height == 0 ? 1 : d.width / d.height;
}
