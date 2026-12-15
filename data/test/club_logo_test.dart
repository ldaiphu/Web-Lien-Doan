import 'dart:math';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

final _white = img.ColorRgba8(255, 255, 255, 255);
final _red = img.ColorRgba8(200, 30, 30, 255);
final _blue = img.ColorRgba8(20, 60, 200, 255);

img.Image _canvas(int w, int h, img.Color bg) => img.Image(width: w, height: h, numChannels: 4)..clear(bg);

Uint8List _rgba(img.Image i) => i.getBytes(order: img.ChannelOrder.rgba);

img.Image _round(img.Image source) => img.decodePng(circularLogo(img.encodePng(source))!)!;

void main() {
  test('a round emblem on white is cut along its own edge', () {
    final source = _canvas(600, 400, _white);
    img.fillCircle(source, x: 400, y: 150, radius: 100, color: _red);

    final crop = logoCrop(_rgba(source), 600, 400);
    expect(crop.background, [255, 255, 255]);
    // rows with only a speck of content (the very top and bottom of the disc) are ignored
    expect(crop.side, closeTo(201 * 1.06, 4));
    expect(crop.left + crop.side / 2, closeTo(400.5, 1));
    expect(crop.top + crop.side / 2, closeTo(150.5, 1));

    final out = _round(source);
    expect(out.width, out.height);
    final c = out.width ~/ 2;
    expect(out.getPixel(c, c).r, 200); // the emblem fills the middle
    expect(out.getPixel(c, c - 90).r, 200);
    expect(out.getPixel(c, 3).g, 255); // a thin white ring inside the circle
    expect(out.getPixel(c, 3).a, 255);
    expect(out.getPixel(2, 2).a, 0); // transparent outside the circle
  });

  test('a square badge on a transparent background fits whole inside the circle', () {
    final source = _canvas(500, 500, img.ColorRgba8(0, 0, 0, 0));
    img.fillRect(source, x1: 150, y1: 150, x2: 349, y2: 349, color: _blue);

    final crop = logoCrop(_rgba(source), 500, 500);
    expect(crop.background, isNull);
    expect(crop.side, closeTo(sqrt(2) * 200 * 1.04, 1));

    final out = _round(source);
    final c = out.width ~/ 2;
    // the square's corners stay inside the circle
    for (final (x, y) in [(c - 97, c - 97), (c + 97, c - 97), (c - 97, c + 97), (c + 97, c + 97)]) {
      expect(out.getPixel(x, y).b, 200);
      expect(out.getPixel(x, y).a, 255);
    }
    expect(out.getPixel(c, 3).a, 0); // around the badge stays transparent
  });

  test('a photo without a plain background is cut to its centred square', () {
    final random = Random(7);
    final source = img.Image(width: 300, height: 500, numChannels: 4);
    for (final p in source) {
      p.setRgba(random.nextInt(256), random.nextInt(256), random.nextInt(256), 255);
    }
    final crop = logoCrop(_rgba(source), 300, 500);
    expect((crop.left, crop.top, crop.side, crop.background), (0.0, 100.0, 300.0, null));
    final out = _round(source);
    expect((out.width, out.height), (300, 300));
    expect(out.getPixel(150, 150).a, 255);
    expect(out.getPixel(1, 1).a, 0);
  });

  test('large pictures come out at most 400 px; unreadable bytes give null', () {
    final source = _canvas(1200, 1200, _white);
    img.fillCircle(source, x: 600, y: 600, radius: 500, color: _red);
    final out = _round(source);
    expect((out.width, out.height), (400, 400));
    expect(out.getPixel(200, 200).r, 200);

    expect(circularLogo(Uint8List.fromList([1, 2, 3, 4])), isNull);
  });

  test('cards find the logo on its background: its box, and whether it is round', () {
    // a tall lettering logo on white with wide margins (like a JPG tournament logo)
    final tall = _canvas(500, 500, _white);
    img.fillRect(tall, x1: 140, y1: 60, x2: 359, y2: 439, color: _red);
    final box = findLogoBox(_rgba(tall), 500, 500)!;
    expect((box.left, box.top, box.width, box.height, box.round), (140, 60, 220, 380, false));
    expect(box.background, [255, 255, 255]);

    // a round emblem on a transparent background
    final emblem = _canvas(400, 400, img.ColorRgba8(0, 0, 0, 0));
    img.fillCircle(emblem, x: 200, y: 200, radius: 150, color: _blue);
    final round = findLogoBox(_rgba(emblem), 400, 400)!;
    expect(round.round, isTrue);
    expect(round.background, isNull);
    expect(round.width, closeTo(300, 3));

    // a photo has no plain background, and a blank picture has no logo
    final random = Random(3);
    final photo = img.Image(width: 120, height: 80, numChannels: 4);
    for (final p in photo) {
      p.setRgba(random.nextInt(256), random.nextInt(256), random.nextInt(256), 255);
    }
    expect(findLogoBox(_rgba(photo), 120, 80), isNull);
    expect(findLogoBox(_rgba(_canvas(50, 50, _white)), 50, 50), isNull);
  });
}
