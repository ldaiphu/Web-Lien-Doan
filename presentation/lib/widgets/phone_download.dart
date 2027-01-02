import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../utils/download.dart';
import '../utils/files.dart';
import '../utils/web_frame.dart';

/// A stored file (a document, a tournament's regulation): opened in a new tab on a computer; on a
/// phone downloaded, so it lands in the phone's "Tải về" and can be opened in another app.
Future<void> openOrDownload(String url, String fileName) async {
  if (phoneBrowser == PhoneBrowser.none) return openUrl(url);
  final bytes = await fetchBytes(url);
  bytes == null ? openUrl(url) : downloadBytes(bytes, fileName, mimeOfFile(fileName));
}

/// The type of a file from its extension, for the phone to offer apps that open it.
String mimeOfFile(String fileName) => switch (fileName.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'csv' => 'text/csv',
      'txt' => 'text/plain',
      _ => 'application/octet-stream',
    };

/// After a download on a phone: where the file went (the phone's "Tải về" / "Downloads"), and a
/// button that hands it to another app (Google Drive, Docs, Sheets, Files…) to open or keep it.
Future<void> showPhoneDownloadDialog(BuildContext context, Uint8List bytes, String filename, String mimeType) => showDialog<void>(
      context: context,
      builder: (_) => PhoneDownloadDialog(bytes: bytes, filename: filename, mimeType: mimeType, phone: phoneBrowser, inApp: inAppBrowser),
    );

class PhoneDownloadDialog extends StatefulWidget {
  final Uint8List bytes;
  final String filename;
  final String mimeType;
  final PhoneBrowser phone;
  final bool inApp;

  const PhoneDownloadDialog({
    super.key,
    required this.bytes,
    required this.filename,
    required this.mimeType,
    required this.phone,
    required this.inApp,
  });

  @override
  State<PhoneDownloadDialog> createState() => _PhoneDownloadDialogState();
}

class _PhoneDownloadDialogState extends State<PhoneDownloadDialog> {
  String? _note;

  Future<void> _share() async {
    final ok = await shareFile(widget.bytes, widget.filename, widget.mimeType);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _note = 'Trình duyệt này không mở được bằng ứng dụng khác. Mở file trong mục Tải về của điện thoại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final where = widget.phone == PhoneBrowser.iphone
        ? 'Trên iPhone: nếu Safari hỏi thì bấm "Tải về", rồi mở ứng dụng Tệp › Tải về (hoặc biểu tượng ⬇ trên thanh địa chỉ).'
        : 'Trên Android: kéo thanh thông báo xuống, hoặc mở ứng dụng Files (Tệp) › Tải xuống (Downloads).';
    return AppDialog(
      key: const ValueKey('phone-download'),
      title: 'Đã tải file về điện thoại',
      subtitle: widget.filename,
      maxWidth: 460,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.inApp) ...[
          const AppNotice(
            'Bạn đang mở web trong Zalo / Facebook: trình duyệt của ứng dụng này thường không lưu được file. '
            'Bấm ⋯ ở góc trên, chọn "Mở bằng trình duyệt" (Chrome, Safari) rồi tải lại; hoặc bấm nút bên dưới.',
            error: true,
          ),
          const SizedBox(height: 10),
        ],
        Text(where, style: AppTextStyle.body),
        const SizedBox(height: 8),
        Text(
          'Muốn xem hoặc lưu bằng Google Drive, Google Tài liệu, Trang tính hay ứng dụng xem PDF: bấm "Mở bằng ứng dụng khác" rồi chọn ứng dụng.',
          style: AppTextStyle.small,
        ),
        if (_note != null) ...[
          const SizedBox(height: 10),
          AppNotice(_note!, error: true),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('phone-download-share'),
          label: 'Mở bằng ứng dụng khác',
          icon: Icons.ios_share_rounded,
          onPressed: _share,
        ),
      ],
    );
  }
}
