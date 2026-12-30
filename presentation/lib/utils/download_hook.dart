import 'dart:typed_data';

/// Set by the app: what to show after a file was downloaded on a phone (where it went, and a way
/// to open it in another app such as Google Drive, Docs or Sheets).
void Function(Uint8List bytes, String filename, String mimeType)? onPhoneDownload;
