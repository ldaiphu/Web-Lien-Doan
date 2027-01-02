import 'dart:async';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/utils/camera.dart';
import 'package:presentation/widgets/camera_dialog.dart' show cameraErrorMessage;
import 'package:ui_kit/ui_kit.dart';

/// Opens the camera until it reads a QR code; returns its text, or null when cancelled.
Future<String?> scanQr(BuildContext context, {required String title, required String hint}) => QrScanDialog.scan(context, title, hint);

/// The text of the QR code in a photo, tried at several sizes, or null.
Future<String?> readQrPhoto(Uint8List bytes) async {
  for (final width in const [1400, 800, 2600]) {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: width);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData();
    final text = data == null ? null : readQr(data.buffer.asUint8List(), image.width, image.height);
    image.dispose();
    codec.dispose();
    if (text != null && text.isNotEmpty) return text;
  }
  return null;
}

class QrScanDialog extends StatefulWidget {
  final String title;
  final String hint;

  const QrScanDialog({super.key, required this.title, required this.hint});

  /// Replaced in tests.
  static Future<String?> Function(BuildContext context, String title, String hint) scan = (context, title, hint) => showDialog<String>(
        context: context,
        builder: (_) => QrScanDialog(title: title, hint: hint),
      );

  @override
  State<QrScanDialog> createState() => _QrScanDialogState();
}

class _QrScanDialogState extends State<QrScanDialog> {
  CameraSession? _session;
  Timer? _timer;
  bool _front = false;
  int _cameras = 0;
  String? _error;
  bool _half = false;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _session?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    _timer?.cancel();
    _session?.dispose();
    setState(() {
      _session = null;
      _error = null;
    });
    try {
      if (!CameraSession.supported) throw UnsupportedError('camera');
      final session = await CameraSession.open(front: _front, sharp: true);
      if (!mounted) return session.dispose();
      session.onTakenOver = () {
        _timer?.cancel();
        session.dispose();
        if (!mounted) return;
        setState(() {
          _session = null;
          _error = 'Trình duyệt này mở camera thành video toàn màn hình nên không quét trực tiếp được.\n\n'
              'Bấm "Chụp ảnh mã QR" bên dưới, hoặc mở trang bằng Safari hay Chrome để quét trực tiếp.';
        });
      };
      if (!_front) unawaited(session.zoomIn());
      final cameras = await CameraSession.videoInputCount();
      if (!mounted) return session.dispose();
      setState(() {
        _session = session;
        _cameras = cameras;
      });
      _timer = Timer.periodic(const Duration(milliseconds: 300), (_) => _read(session));
    } catch (e) {
      if (mounted) setState(() => _error = cameraErrorMessage(e));
    }
  }

  void _read(CameraSession session) {
    // the whole picture, then its middle at full sharpness, in turn
    final f = session.frame(part: (_half = !_half) ? 1 : 0.5);
    final text = f == null ? null : readQr(f.rgba, f.width, f.height);
    if (text == null || text.isEmpty || !mounted) return;
    _timer?.cancel();
    Navigator.of(context).pop(text);
  }

  /// Works in every browser: the phone's own camera app takes the picture.
  Future<void> _photo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.camera, preferredCameraDevice: CameraDevice.rear);
    if (file == null || !mounted) return;
    setState(() => _reading = true);
    String? text;
    try {
      text = await readQrPhoto(await file.readAsBytes());
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    if (text != null) return Navigator.of(context).pop(text);
    setState(() {
      _reading = false;
      _timer?.cancel();
      _session?.dispose();
      _session = null;
      _error = 'Chưa đọc được mã QR trong ảnh. Chụp lại: thẳng, đủ sáng, rõ nét, mã QR ở giữa.';
    });
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('qr-scan-dialog'),
        title: widget.title,
        subtitle: widget.hint,
        maxWidth: 480,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: UIColor.cameraStage,
                  child: _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(_error!, textAlign: TextAlign.center, style: AppTextStyle.body.copyWith(color: UIColor.cameraGuide)),
                          ),
                        )
                      : Stack(fit: StackFit.expand, children: [
                          if (_session case final s?) s.preview() else const Center(child: CircularProgressIndicator(color: UIColor.cameraGuide)),
                          Padding(
                            padding: const EdgeInsets.all(48),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(color: UIColor.cameraGuide, width: 3),
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ]),
                ),
              ),
            ),
          ),
        ),
        actions: [
          AppOutlineButton(
            key: const ValueKey('qr-scan-photo'),
            label: 'Chụp ảnh mã QR',
            icon: Icons.photo_camera_outlined,
            loading: _reading,
            onPressed: _reading ? null : _photo,
          ),
          if (_error != null) AppOutlineButton(label: 'Thử lại', icon: Icons.refresh_rounded, onPressed: _open),
          if (_error == null && _cameras > 1)
            AppOutlineButton(
              label: _front ? 'Camera sau' : 'Camera trước',
              icon: Icons.cameraswitch_outlined,
              onPressed: () {
                _front = !_front;
                _open();
              },
            ),
          AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        ],
      );
}
