import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Non-web fallback: no live camera, callers use the image picker instead.
class CameraSession {
  CameraSession._();

  static bool get supported => false;

  static Future<int> videoInputCount() async => 0;

  static Future<CameraSession> open({bool front = true, bool sharp = false}) =>
      Future.error(UnsupportedError('Camera is only available on the web.'));

  bool get front => true;

  Widget preview() => const SizedBox.shrink();

  Future<bool> waitUntilReady() async => false;

  Uint8List? capture({double aspect = 3 / 4, int maxWidth = 900}) => null;

  ({Uint8List rgba, int width, int height})? frame({int size = 900, double part = 1}) => null;

  set onTakenOver(void Function() f) {}

  Future<void> zoomIn() async {}

  void dispose() {}
}
