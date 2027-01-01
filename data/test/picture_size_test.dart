import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A photo-like picture (noise, so it does not compress to nothing).
img.Image _photo(int w, int h, {bool alpha = false}) {
  final out = img.Image(width: w, height: h, numChannels: alpha ? 4 : 3);
  var seed = 7;
  for (final p in out) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    p
      ..r = (p.x * 255 ~/ w + seed % 40) % 256
      ..g = (p.y * 255 ~/ h + seed % 50) % 256
      ..b = seed % 256;
    if (alpha) p.a = (p.x < w / 4) ? 0 : 255;
  }
  return out;
}

void main() {
  test('a large PNG portrait becomes a 1200 × 1600 JPEG', () {
    final png = Uint8List.fromList(img.encodePng(_photo(2000, 2667)));
    final fitted = fitPicture(png, PictureKind.portrait)!;
    expect(fitted.mimeType, 'image/jpeg');
    final back = img.decodeImage(fitted.bytes)!;
    expect((back.width, back.height), (1200, 1600));
    expect(fitted.bytes.length, lessThan(png.length ~/ 5));
  });

  test('an A4 paper keeps 300 dpi, upright or lying', () {
    for (final (w, h) in [(2600, 3677), (3677, 2600)]) {
      final fitted = fitPicture(Uint8List.fromList(img.encodeJpg(_photo(w, h), quality: 90)), PictureKind.document)!;
      final back = img.decodeImage(fitted.bytes)!;
      expect(back.width > back.height ? back.width : back.height, 3508);
      expect(back.width > back.height ? back.height : back.width, closeTo(2480, 2));
    }
  });

  test('a logo keeps its transparency as a PNG of at most 512 px', () {
    final png = Uint8List.fromList(img.encodePng(_photo(1200, 1000, alpha: true)));
    final fitted = fitPicture(png, PictureKind.logo)!;
    expect(fitted.mimeType, 'image/png');
    final back = img.decodeImage(fitted.bytes)!;
    expect((back.width, back.height), (512, 427));
    expect(back.getPixel(5, 200).a, 0, reason: 'the transparent left side stays transparent');
  });

  test('an opaque PNG background becomes a JPEG; a small light picture is kept as it is', () {
    final png = Uint8List.fromList(img.encodePng(_photo(3000, 1500)));
    final fitted = fitPicture(png, PictureKind.background)!;
    expect(fitted.mimeType, 'image/jpeg');
    expect(img.decodeImage(fitted.bytes)!.width, 2400);
    final small = Uint8List.fromList(img.encodeJpg(_photo(300, 400), quality: 80));
    expect(fitPicture(small, PictureKind.portrait), isNull);
    expect(fitPicture(Uint8List.fromList([1, 2, 3]), PictureKind.portrait), isNull);
  });
}
