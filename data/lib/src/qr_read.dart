/// Reads the QR code of a tournament card from a camera picture.
library;

import 'dart:typed_data';

import 'package:zxing2/qrcode.dart';

/// The text of the QR code in an RGBA picture, or null when none is readable.
String? readQr(Uint8List rgba, int width, int height) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) return null;
  final pixels = Int32List(width * height);
  for (var i = 0, p = 0; i < pixels.length; i++, p += 4) {
    pixels[i] = 0xFF000000 | (rgba[p] << 16) | (rgba[p + 1] << 8) | rgba[p + 2];
  }
  try {
    return QRCodeReader().decode(BinaryBitmap(HybridBinarizer(RGBLuminanceSource(width, height, pixels)))).text;
  } catch (_) {
    return null; // no code in this picture, or a blurred one
  }
}

/// The code of a card, from its QR code's address (`…/the/<code>`, `…?the=<code>`) or typed alone.
String cardCodeOf(String text) {
  final t = text.trim();
  final uri = Uri.tryParse(t);
  final code = uri?.queryParameters['the'] ?? uri?.pathSegments.where((p) => p.isNotEmpty).lastOrNull ?? t;
  return code.toUpperCase();
}
