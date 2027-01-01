import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// A live camera stream (getUserMedia) shown in a <video> platform view.
class CameraSession {
  final web.MediaStream _stream;
  final bool front;
  web.HTMLVideoElement? _video;
  web.HTMLCanvasElement? _canvas;
  final _attached = Completer<void>();

  CameraSession._(this._stream, this.front);

  /// True in secure contexts (https / localhost) of browsers with mediaDevices.
  static bool get supported =>
      web.window.isSecureContext && (web.window.navigator as JSObject).has('mediaDevices');

  static Future<int> videoInputCount() async {
    try {
      final devices = (await web.window.navigator.mediaDevices.enumerateDevices().toDart).toDart;
      return devices.where((d) => d.kind == 'videoinput').length;
    } catch (_) {
      return 0;
    }
  }

  /// Asks for camera permission and starts the stream ([front] = selfie camera).
  static Future<CameraSession> open({bool front = true}) async {
    final constraints = {
      'audio': false,
      'video': {
        'facingMode': front ? 'user' : 'environment',
        'width': {'ideal': 1280},
        'height': {'ideal': 960},
      },
    }.jsify()! as web.MediaStreamConstraints;
    final stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
    return CameraSession._(stream, front);
  }

  /// The live preview, filling its parent (cropped, mirrored for the selfie camera).
  Widget preview() => HtmlElementView.fromTagName(
        tagName: 'video',
        onElementCreated: (element) {
          final video = element as web.HTMLVideoElement
            ..muted = true
            ..autoplay = true
            ..playsInline = true
            ..srcObject = _stream;
          video.setAttribute('playsinline', '');
          video.style
            ..width = '100%'
            ..height = '100%'
            ..objectFit = 'cover'
            ..transform = front ? 'scaleX(-1)' : 'none';
          video.play().toDart.catchError((_) => null);
          _video = video;
          if (!_attached.isCompleted) _attached.complete();
        },
      );

  /// Waits until the video has frames (or gives up after a few seconds).
  Future<bool> waitUntilReady() async {
    try {
      await _attached.future.timeout(const Duration(seconds: 5));
    } catch (_) {
      return false;
    }
    for (var i = 0; i < 50; i++) {
      if ((_video?.videoWidth ?? 0) > 0) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  /// Center-crops the current frame to [aspect] (width / height) and encodes it as JPEG.
  /// The saved photo is not mirrored, even when the preview is.
  Uint8List? capture({double aspect = 3 / 4, int maxWidth = 900}) {
    final video = _video;
    if (video == null || video.videoWidth == 0 || video.videoHeight == 0) return null;
    final vw = video.videoWidth.toDouble(), vh = video.videoHeight.toDouble();
    final double sw, sh;
    if (vw / vh > aspect) {
      sh = vh;
      sw = vh * aspect;
    } else {
      sw = vw;
      sh = vw / aspect;
    }
    final outW = math.min(maxWidth, sw.round());
    final outH = (outW / aspect).round();
    final canvas = web.HTMLCanvasElement()
      ..width = outW
      ..height = outH;
    final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    ctx.drawImage(video, (vw - sw) / 2, (vh - sh) / 2, sw, sh, 0, 0, outW, outH);
    final url = canvas.toDataURL('image/jpeg', 0.9.toJS);
    return base64Decode(url.substring(url.indexOf(',') + 1));
  }

  /// The middle square of the current frame as RGBA pixels, to look for a QR code in.
  ({Uint8List rgba, int width, int height})? frame({int size = 640}) {
    final video = _video;
    if (video == null || video.videoWidth == 0 || video.videoHeight == 0) return null;
    final side = math.min(video.videoWidth, video.videoHeight);
    final out = math.min(size, side);
    final canvas = _canvas ??= web.HTMLCanvasElement();
    canvas
      ..width = out
      ..height = out;
    final ctx = canvas.getContext('2d', {'willReadFrequently': true}.jsify())! as web.CanvasRenderingContext2D;
    ctx.drawImage(video, (video.videoWidth - side) / 2, (video.videoHeight - side) / 2, side, side, 0, 0, out, out);
    final data = ctx.getImageData(0, 0, out, out).data.toDart;
    return (rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), width: out, height: out);
  }

  /// Stops the camera (turns the camera light off).
  void dispose() {
    for (final track in _stream.getTracks().toDart) {
      track.stop();
    }
    _video?.srcObject = null;
  }
}
