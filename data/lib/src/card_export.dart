/// Helpers for printed tournament cards (A6): QR modules for a canvas painter,
/// JPEG encoding of rendered pages, and a PDF with one card per A6 page.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr/qr.dart';

/// A6 card size in millimetres.
const double kCardWidthMm = 105;
const double kCardHeightMm = 148;

/// Dark modules of the QR code of [data]: `result[row][col]` is true when dark.
List<List<bool>> qrModules(String data) {
  final qr = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
  final n = qr.moduleCount;
  return [
    for (var r = 0; r < n; r++) [for (var c = 0; c < n; c++) qr.isDark(r, c)],
  ];
}

/// JPEG of a raw RGBA frame (as returned by `Image.toByteData(format: rawRgba)`).
Uint8List rgbaToJpeg(Uint8List rgba, int width, int height, {int quality = 90}) {
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return img.encodeJpg(image, quality: quality);
}

/// PDF with one full-bleed A6 page per card image (JPEG or PNG bytes).
Future<Uint8List> cardsPdf(List<Uint8List> images, {String title = 'Thẻ giải đấu'}) =>
    imagesPdf(images, widthMm: kCardWidthMm, heightMm: kCardHeightMm, title: title);

/// PDF with one full-bleed page of [widthMm] × [heightMm] per image (JPEG or PNG bytes).
Future<Uint8List> imagesPdf(
  List<Uint8List> images, {
  required double widthMm,
  required double heightMm,
  required String title,
}) async {
  final doc = pw.Document(title: title, author: 'karatelamdong.com');
  final format = PdfPageFormat(widthMm * PdfPageFormat.mm, heightMm * PdfPageFormat.mm);
  for (final bytes in images) {
    final image = pw.MemoryImage(bytes);
    doc.addPage(pw.Page(
      pageFormat: format,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.SizedBox.expand(child: pw.Image(image, fit: pw.BoxFit.fill)),
    ));
  }
  return doc.save();
}
