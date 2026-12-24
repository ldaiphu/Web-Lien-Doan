import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// The strokes drawn on a [SignaturePad], and the PNG made from them.
class SignaturePadController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];

  List<List<Offset>> get strokes => _strokes;

  /// Nothing worth keeping drawn yet (a tap or two is not a signature).
  bool get isEmpty => _strokes.fold<int>(0, (n, s) => n + s.length) < 6;

  void _start(Offset p) {
    _strokes.add([p]);
    notifyListeners();
  }

  void _extend(Offset p) {
    if (_strokes.isEmpty) return;
    _strokes.last.add(p);
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  /// The signature as a PNG, cut close around the strokes, transparent elsewhere, at [scale]
  /// times the drawn size (null when nothing is drawn).
  Future<Uint8List?> toPng({double scale = 2}) async {
    if (isEmpty) return null;
    final points = [for (final s in _strokes) ...s];
    var bounds = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
    }
    bounds = bounds.inflate(_stroke * 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-bounds.left, -bounds.top);
    _paintStrokes(canvas, _strokes);
    final image = await recorder.endRecording().toImage((bounds.width * scale).ceil(), (bounds.height * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }
}

const _stroke = 2.4;

void _paintStrokes(Canvas canvas, List<List<Offset>> strokes) {
  final pen = Paint()
    ..color = UIColor.ink
    ..strokeWidth = _stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final s in strokes) {
    if (s.length == 1) {
      canvas.drawCircle(s.first, _stroke / 2, pen..style = PaintingStyle.fill);
      pen.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (final p in s.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, pen);
  }
}

/// A box to sign in with a finger, a pen or the mouse; [height] null fills the space it is given.
class SignaturePad extends StatelessWidget {
  final SignaturePadController controller;
  final double? height;

  const SignaturePad({super.key, required this.controller, this.height = 180});

  @override
  Widget build(BuildContext context) {
    if (height == null) {
      return LayoutBuilder(builder: (_, c) => _box(c.maxHeight.isFinite ? c.maxHeight : 300));
    }
    return _box(height!);
  }

  Widget _box(double height) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: UIColor.white,
        border: Border.all(color: UIColor.fieldLine),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned(
          left: 24,
          right: 24,
          bottom: height * 0.28,
          child: Container(height: 1, color: UIColor.dashed),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => controller._start(d.localPosition),
            onPanUpdate: (d) => controller._extend(d.localPosition),
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => CustomPaint(painter: _PadPainter(controller.strokes, controller.strokes.fold(0, (n, s) => n + s.length))),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The pad over the whole screen, sharing [controller] with the small one: easier with a finger
/// or a pen on a phone. Closes with "Xong" (or back), keeping what was drawn.
Future<void> showFullScreenSignature(BuildContext context, SignaturePadController controller, {String? signer}) => showDialog<void>(
      context: context,
      builder: (context) {
        final portrait = MediaQuery.sizeOf(context).height > MediaQuery.sizeOf(context).width;
        return Dialog.fullscreen(
          key: const ValueKey('signature-full'),
          backgroundColor: UIColor.page,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(signer == null || signer.isEmpty ? 'Ký vào khung bên dưới' : '$signer ký vào khung bên dưới',
                          style: AppTextStyle.h3),
                      if (portrait)
                        Text('Xoay ngang điện thoại để khung ký rộng hơn.', style: AppTextStyle.small),
                    ]),
                  ),
                  TextButton.icon(
                    key: const ValueKey('signature-full-clear'),
                    onPressed: controller.clear,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Ký lại'),
                  ),
                  const SizedBox(width: 6),
                  AppButton(
                    key: const ValueKey('signature-full-done'),
                    label: 'Xong',
                    icon: Icons.check_rounded,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ]),
                const SizedBox(height: 10),
                Expanded(child: SignaturePad(key: const ValueKey('signature-full-pad'), controller: controller, height: null)),
              ]),
            ),
          ),
        );
      },
    );

class _PadPainter extends CustomPainter {
  final List<List<Offset>> strokes;

  /// Changes with every point, so the pad repaints as it is drawn on.
  final int points;

  _PadPainter(this.strokes, this.points);

  @override
  void paint(Canvas canvas, Size size) => _paintStrokes(canvas, strokes);

  @override
  bool shouldRepaint(_PadPainter old) => old.points != points || old.strokes.length != strokes.length;
}
