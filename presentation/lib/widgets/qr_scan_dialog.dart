import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/camera.dart';
import 'package:presentation/widgets/camera_dialog.dart' show cameraErrorMessage;
import 'package:ui_kit/ui_kit.dart';

/// Opens the camera until it reads a QR code; returns its text, or null when cancelled.
Future<String?> scanQr(BuildContext context, {required String title, required String hint}) => QrScanDialog.scan(context, title, hint);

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
      final session = await CameraSession.open(front: _front);
      if (!mounted) return session.dispose();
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
    final f = session.frame();
    final text = f == null ? null : readQr(f.rgba, f.width, f.height);
    if (text == null || text.isEmpty || !mounted) return;
    _timer?.cancel();
    Navigator.of(context).pop(text);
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
