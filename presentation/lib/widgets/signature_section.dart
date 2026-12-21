import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart' show kPaperMaxBytes, kPictureAccept;
import 'package:ui_kit/ui_kit.dart';

/// "Chữ ký" in a Trưởng CLB's own profile: a photo of the head's signature, its paper made
/// transparent ([signatureFromPicture]), kept in the account's private profile folder. It is drawn
/// on the club's "Tờ trình tổ chức thi lên đai" only when the head sends it from this account and
/// ticks "Chèn chữ ký của tôi".
class SignatureSection extends StatefulWidget {
  /// Test hook: the picture to read instead of the browser's chooser.
  @visibleForTesting
  static Future<PickedFile?> Function()? debugPick;

  const SignatureSection({super.key});

  @override
  State<SignatureSection> createState() => _SignatureSectionState();
}

class _SignatureSectionState extends State<SignatureSection> {
  Uint8List? _png;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final png = await AppScope.read(context).repo.mySignature();
      if (mounted) setState(() => _png = png);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _use(Uint8List? bytes) async {
    if (bytes == null || !mounted) return;
    final png = signatureFromPicture(bytes);
    if (png == null) {
      setState(() => _error = 'Không thấy nét chữ ký trên nền sáng. Ký bằng bút đậm trên giấy trắng, chụp đủ sáng rồi thử lại.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await runWithFeedback(context, () => AppScope.read(context).repo.saveMySignature(png), success: 'Đã lưu chữ ký.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _png = png;
    });
  }

  Future<void> _upload() async {
    final f = await (SignatureSection.debugPick ?? () => pickFile(accept: kPictureAccept, maxBytes: kPaperMaxBytes))();
    await _use(f?.bytes);
  }

  Future<void> _camera() async {
    final photo = await takePhoto(context, CameraGuide.signature);
    await _use(photo?.bytes);
  }

  Future<void> _delete() async {
    final yes = await confirmDialog(
      context,
      title: 'Xóa chữ ký',
      message: 'Tờ trình gửi sau này sẽ không có chữ ký điện tử cho tới khi bạn thêm lại. Những tờ trình đã gửi giữ nguyên.',
      confirmLabel: 'Xóa',
    );
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(context, () => AppScope.read(context).repo.deleteMySignature(), success: 'Đã xóa chữ ký.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _png = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final png = _png;
    return Column(
      key: const ValueKey('signature-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Chữ ký', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 4),
        Text(
          'Ký bằng bút đậm trên giấy trắng rồi chụp hoặc tải ảnh lên: web bỏ nền giấy, chỉ giữ nét mực. Chữ ký chỉ được chèn vào '
          'tờ trình tổ chức thi lên đai khi chính bạn gửi từ tài khoản này và chọn "Chèn chữ ký của tôi"; HLV và trợ giảng '
          'không dùng được. Chỉ bạn xem được ảnh này.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        if (_loading)
          const SizedBox(height: 60, child: Center(child: CircularProgressIndicator()))
        else ...[
          Container(
            key: const ValueKey('signature-box'),
            height: 96,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: UIColor.white,
              border: Border.all(color: UIColor.line),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: png == null
                ? Text('Chưa có chữ ký', style: AppTextStyle.muted)
                : Image.memory(png, key: const ValueKey('signature-image'), fit: BoxFit.contain),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            AppNotice(_error!, error: true, key: const ValueKey('signature-error')),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppOutlineButton(
              key: const ValueKey('signature-upload'),
              label: png == null ? 'Tải ảnh chữ ký' : 'Đổi ảnh chữ ký',
              icon: Icons.upload_file_rounded,
              compact: true,
              loading: _busy,
              onPressed: _busy ? null : _upload,
            ),
            AppOutlineButton(
              key: const ValueKey('signature-camera'),
              label: 'Chụp chữ ký',
              icon: Icons.photo_camera_outlined,
              compact: true,
              onPressed: _busy ? null : _camera,
            ),
            if (png != null)
              AppOutlineButton(
                key: const ValueKey('signature-delete'),
                label: 'Xóa chữ ký',
                icon: Icons.delete_outline_rounded,
                compact: true,
                danger: true,
                onPressed: _busy ? null : _delete,
              ),
          ]),
        ],
      ],
    );
  }
}
