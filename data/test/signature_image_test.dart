import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A made-up signature: blue strokes on off-white paper with a shadow across it, as a phone
/// photographs a page.
Uint8List _photo({bool dark = false}) {
  final page = img.Image(width: 600, height: 300);
  for (final p in page) {
    final shade = dark ? 40 : 238 - (p.x * 30 ~/ 600); // brighter on the left
    p
      ..r = shade
      ..g = shade - (dark ? 0 : 3)
      ..b = shade - (dark ? 0 : 10);
  }
  if (!dark) {
    for (var x = 150; x < 450; x++) {
      final y = 150 + ((x - 300) * (x - 300) ~/ 400) - 30;
      img.fillCircle(page, x: x, y: y, radius: 3, color: img.ColorRgb8(20, 40, 140));
    }
  }
  return Uint8List.fromList(img.encodeJpg(page, quality: 92));
}

Map<String, List<int>> _unzip(List<int> bytes) {
  int u16(int o) => bytes[o] | (bytes[o + 1] << 8);
  int u32(int o) => u16(o) | (u16(o + 2) << 16);
  final files = <String, List<int>>{};
  var o = 0;
  while (u32(o) == 0x04034b50) {
    final size = u32(o + 18);
    final nameLen = u16(o + 26);
    final name = utf8.decode(bytes.sublist(o + 30, o + 30 + nameLen));
    final start = o + 30 + nameLen + u16(o + 28);
    files[name] = bytes.sublist(start, start + size);
    o = start + size;
  }
  return files;
}

ExamRequest _request({Uint8List? signature}) => ExamRequest(
      clubName: 'CLB Karate Mẫu Ba',
      examDate: DateTime(2027, 1, 9),
      headName: 'Nguyễn Văn Mẫu',
      signature: signature,
      createdAt: DateTime(2026, 12, 22),
      rows: const [ExamRequestRow(name: 'Võ Sinh Một', birthYear: 2014, gender: 'Nam', club: 'CLB Karate Mẫu Ba', currentBelt: 'Trắng', level: 'Đai vàng')],
    );

void main() {
  test('the paper turns transparent, the ink stays, and the picture is cut close around it', () {
    final png = signatureFromPicture(_photo())!;
    final out = img.decodePng(png)!;
    expect(out.numChannels, 4);
    // the strokes span about 300 × 60 px of the 600 × 300 page
    expect(out.width, inInclusiveRange(300, 330));
    expect(out.height, lessThan(120));
    expect(out.getPixel(0, 0).a, 0, reason: 'paper in the corner');
    // the iterator hands out one pixel object: copy the values
    final inked = [for (final p in out) if (p.a == 255) (p.r, p.b)];
    expect(inked, isNotEmpty);
    expect(inked.every((c) => c.$2 > c.$1), isTrue, reason: 'blue ink keeps its colour');
    expect(signatureAspect(png), closeTo(out.width / out.height, 0.001));
  });

  test('a dark page, a blank page or something that is not a picture gives nothing', () {
    expect(signatureFromPicture(_photo(dark: true)), isNull);
    final blank = img.Image(width: 200, height: 100)..clear(img.ColorRgb8(245, 245, 245));
    expect(signatureFromPicture(Uint8List.fromList(img.encodePng(blank))), isNull);
    expect(signatureFromPicture(Uint8List.fromList(utf8.encode('not a picture'))), isNull);
  });

  test('the request draws the signature above the head\'s name in Word; without it nothing changes', () {
    final png = signatureFromPicture(_photo())!;
    final signed = _unzip(_request(signature: png).toDocx());
    expect(signed['word/media/signature.png'], png);
    expect(utf8.decode(signed['[Content_Types].xml']!), contains('Extension="png"'));
    expect(utf8.decode(signed['word/_rels/document.xml.rels']!), contains('Target="media/signature.png"'));
    final doc = utf8.decode(signed['word/document.xml']!);
    expect(doc, contains('r:embed="rIdSig"'));
    // the picture sits between "CHỦ NHIỆM" and the name, at most 55 × 22 mm
    expect(doc.indexOf('rIdSig'), allOf(greaterThan(doc.indexOf('CHỦ NHIỆM')), lessThan(doc.indexOf('Nguyễn Văn Mẫu'))));
    final cx = int.parse(RegExp(r'<wp:extent cx="(\d+)" cy="(\d+)"').firstMatch(doc)!.group(1)!);
    final cy = int.parse(RegExp(r'<wp:extent cx="(\d+)" cy="(\d+)"').firstMatch(doc)!.group(2)!);
    expect(cx, lessThanOrEqualTo(55 * 36000));
    expect(cy, lessThanOrEqualTo(22 * 36000));

    final plain = _unzip(_request().toDocx());
    expect(plain.keys, isNot(contains('word/media/signature.png')));
    expect(utf8.decode(plain['word/document.xml']!), isNot(contains('rIdSig')));
  });

  test('the request\'s PDF carries the signature as a picture', () async {
    ByteData load(String name) => ByteData.sublistView(File('../ui_kit/assets/fonts/decision/tinos_$name.ttf').readAsBytesSync());
    final fonts = DecisionFonts(regular: load('regular'), bold: load('bold'), italic: load('italic'), boldItalic: load('bold_italic'));
    final signed = await _request(signature: signatureFromPicture(_photo())).toPdf(fonts);
    final plain = await _request().toPdf(fonts);
    // the pdf package compresses its objects: the picture shows in the size
    expect(signed.length - plain.length, greaterThan(1000));
  });
}
