import 'dart:math' as math;
import 'dart:typed_data';

import 'package:data/data.dart' show PictureKind;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/camera.dart';
import 'package:ui_kit/ui_kit.dart';

/// What the camera is framing: a 3×4 portrait, an A4 paper, an ID card or a signature.
enum CameraGuide {
  portrait(3 / 4, 'Chụp ảnh chân dung', 'Đặt khuôn mặt vào khung oval, nhìn thẳng, đủ sáng.'),
  document(297 / 210, 'Chụp giấy chứng nhận', 'Đặt giấy chứng nhận (A4 ngang) vừa khung, giữ máy thẳng và đủ sáng.'),
  documentPortrait(210 / 297, 'Chụp giấy tờ khổ A4 dọc', 'Đặt giấy (A4 dọc) vừa khung, giữ máy thẳng và đủ sáng.'),
  idCard(85.6 / 54, 'Chụp căn cước công dân', 'Đặt thẻ căn cước vừa khung, giữ máy thẳng, đủ sáng và không bị lóa.'),
  signature(3, 'Chụp chữ ký', 'Ký bằng bút đậm trên giấy trắng, đặt chữ ký vừa khung, đủ sáng, không để bóng tay.');

  final double aspect;
  final String title;
  final String hint;

  const CameraGuide(this.aspect, this.title, this.hint);
}

/// Takes a photo with the camera. Returns null when cancelled.
/// Uses an in-page live preview with a framing guide when the browser allows it,
/// otherwise falls back to the device's own camera app.
Future<PickedImage?> takePhoto(BuildContext context, CameraGuide guide) async {
  final photo = CameraSession.supported
      ? await showDialog<PickedImage>(
          context: context,
          barrierDismissible: false,
          builder: (_) => CameraDialog(guide: guide),
        )
      : await pickFromDeviceCamera(guide);
  final kind = pictureKindOf(guide);
  return photo == null || kind == null ? photo : photo.fitted(kind);
}

/// How large a picture taken or picked for [guide] is kept: a portrait at 1200 × 1600, a paper at
/// 3508 px (A4 at 300 dpi); a signature is cut by `signatureFromPicture` itself.
PictureKind? pictureKindOf(CameraGuide guide) => switch (guide) {
      CameraGuide.portrait => PictureKind.portrait,
      CameraGuide.signature => null,
      _ => PictureKind.document,
    };

/// Opens the device camera through the file picker (`capture` on mobile browsers).
Future<PickedImage?> pickFromDeviceCamera(CameraGuide guide) async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.camera,
    preferredCameraDevice: guide == CameraGuide.portrait ? CameraDevice.front : CameraDevice.rear,
    maxWidth: pictureKindOf(guide)?.maxWidth.toDouble() ?? 1400,
    maxHeight: pictureKindOf(guide)?.maxHeight.toDouble() ?? 1800,
    imageQuality: 85,
  );
  if (file == null) return null;
  return PickedImage(await file.readAsBytes(), file.mimeType ?? 'image/jpeg');
}

class CameraDialog extends StatefulWidget {
  final CameraGuide guide;

  const CameraDialog({super.key, required this.guide});

  @override
  State<CameraDialog> createState() => _CameraDialogState();
}

class _CameraDialogState extends State<CameraDialog> {
  CameraSession? _session;
  late bool _front = widget.guide == CameraGuide.portrait;
  bool _opening = true;
  bool _ready = false;
  int _cameras = 0;
  String? _error;
  Uint8List? _shot;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    _session?.dispose();
    setState(() {
      _session = null;
      _opening = true;
      _ready = false;
      _error = null;
    });
    try {
      final session = await CameraSession.open(front: _front);
      if (!mounted) {
        session.dispose();
        return;
      }
      final cameras = await CameraSession.videoInputCount();
      setState(() {
        _session = session;
        _cameras = cameras;
        _opening = false;
      });
      final ready = await session.waitUntilReady();
      if (mounted && identical(_session, session)) setState(() => _ready = ready);
    } catch (e) {
      if (mounted) {
        setState(() {
          _opening = false;
          _error = _cameraErrorMessage(e);
        });
      }
    }
  }

  void _capture() {
    final bytes = _session?.capture(aspect: widget.guide.aspect, maxWidth: pictureKindOf(widget.guide)?.maxWidth ?? 900);
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Camera chưa sẵn sàng, vui lòng thử lại.')));
      return;
    }
    setState(() => _shot = bytes);
  }

  Future<void> _useDeviceCamera() async {
    final navigator = Navigator.of(context);
    final picked = await pickFromDeviceCamera(widget.guide);
    if (picked != null && mounted) navigator.pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.guide;
    final media = MediaQuery.sizeOf(context);
    return AppDialog(
      title: guide.title,
      subtitle: guide.hint,
      maxWidth: 520,
      body: LayoutBuilder(builder: (context, c) {
        final maxH = math.max(260.0, media.height * 0.56);
        final w = math.min(c.maxWidth, maxH * guide.aspect);
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: w, height: w / guide.aspect, child: _stage()),
          ),
        );
      }),
      actions: _actions(),
    );
  }

  Widget _stage() {
    if (_shot != null) return Image.memory(_shot!, fit: BoxFit.cover);
    final session = _session;
    return ColoredBox(
      color: UIColor.cameraStage,
      child: Stack(fit: StackFit.expand, children: [
        if (session != null) session.preview(),
        if (session != null) CustomPaint(painter: _GuidePainter(widget.guide)),
        if (_opening || (session != null && !_ready && _error == null))
          const Center(child: CircularProgressIndicator(color: UIColor.cameraGuide, strokeWidth: 2.5)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.no_photography_outlined, color: UIColor.cameraGuide, size: 38),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: AppTextStyle.body.copyWith(color: UIColor.cameraGuide),
              ),
            ]),
          ),
      ]),
    );
  }

  List<Widget> _actions() {
    if (_shot != null) {
      return [
        AppOutlineButton(label: 'Chụp lại', icon: Icons.refresh_rounded, onPressed: () => setState(() => _shot = null)),
        AppButton(
          label: 'Dùng ảnh này',
          icon: Icons.check_rounded,
          onPressed: () => Navigator.of(context).pop(PickedImage(_shot!, 'image/jpeg')),
        ),
      ];
    }
    if (_error != null) {
      return [
        AppOutlineButton(label: 'Thử lại', icon: Icons.refresh_rounded, onPressed: _open),
        AppButton(label: 'Dùng ứng dụng camera', icon: Icons.photo_camera_outlined, onPressed: _useDeviceCamera),
      ];
    }
    return [
      if (_cameras > 1)
        AppOutlineButton(
          label: _front ? 'Camera sau' : 'Camera trước',
          icon: Icons.cameraswitch_outlined,
          onPressed: _opening
              ? null
              : () {
                  _front = !_front;
                  _open();
                },
        ),
      AppButton(label: 'Chụp', icon: Icons.camera_alt_rounded, onPressed: _ready ? _capture : null),
    ];
  }
}

String _cameraErrorMessage(Object e) {
  final s = e.toString();
  if (s.contains('NotAllowed') || s.contains('Permission') || s.contains('Security')) {
    return 'Trình duyệt chưa được phép dùng camera. Hãy bấm biểu tượng camera trên thanh địa chỉ, chọn “Cho phép”, rồi bấm “Thử lại”.';
  }
  if (s.contains('NotFound') || s.contains('Overconstrained') || s.contains('DevicesNotFound')) {
    return 'Không tìm thấy camera trên thiết bị này.';
  }
  if (s.contains('NotReadable') || s.contains('TrackStart')) {
    return 'Camera đang được ứng dụng khác sử dụng. Hãy đóng ứng dụng đó rồi thử lại.';
  }
  return 'Không mở được camera. Bạn có thể thử lại hoặc dùng ứng dụng camera của thiết bị.';
}

/// Dims everything outside the framing shape and draws its outline + corner marks.
class _GuidePainter extends CustomPainter {
  final CameraGuide guide;

  _GuidePainter(this.guide);

  @override
  void paint(Canvas canvas, Size size) {
    final Path window;
    if (guide == CameraGuide.portrait) {
      final face = Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.42),
        width: size.width * 0.56,
        height: size.height * 0.52,
      );
      window = Path()..addOval(face);
      // Shoulder line, to help keep the head size consistent between photos.
      final shoulders = Path()
        ..moveTo(size.width * 0.08, size.height)
        ..quadraticBezierTo(size.width * 0.12, size.height * 0.74, size.width / 2, size.height * 0.72)
        ..quadraticBezierTo(size.width * 0.88, size.height * 0.74, size.width * 0.92, size.height);
      canvas.drawPath(
        shoulders,
        Paint()
          ..color = UIColor.cameraGuideSoft
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    } else {
      window = Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(size.width * 0.06, size.height * 0.05, size.width * 0.88, size.height * 0.9),
          const Radius.circular(6),
        ));
    }
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(window, Offset.zero);
    canvas.drawPath(dim, Paint()..color = UIColor.cameraDim);
    canvas.drawPath(
      window,
      Paint()
        ..color = UIColor.cameraGuide
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _corners(canvas, size);
  }

  void _corners(Canvas canvas, Size size) {
    final p = Paint()
      ..color = UIColor.cameraGuide
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const inset = 14.0, len = 22.0;
    final r = Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset);
    for (final (corner, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(corner, corner.translate(len * dx, 0), p);
      canvas.drawLine(corner, corner.translate(0, len * dy), p);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.guide != guide;
}
