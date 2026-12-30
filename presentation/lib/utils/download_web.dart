import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'download_hook.dart';

void downloadBytes(Uint8List bytes, String filename, String mimeType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // phones read the file after the click returns: keep the address a while
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  if (phoneBrowser != PhoneBrowser.none) onPhoneDownload?.call(bytes, filename, mimeType);
}

/// Which phone the page runs on, if any.
enum PhoneBrowser { none, iphone, android }

PhoneBrowser get phoneBrowser {
  final ua = web.window.navigator.userAgent;
  if (RegExp('Android', caseSensitive: false).hasMatch(ua)) return PhoneBrowser.android;
  // iPads ask for the desktop site and say "Macintosh", but have a touch screen
  if (RegExp('iPhone|iPad|iPod', caseSensitive: false).hasMatch(ua) || (ua.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1)) {
    return PhoneBrowser.iphone;
  }
  return PhoneBrowser.none;
}

/// The page runs inside an app's own browser (Zalo, Facebook, Messenger, Instagram), which often
/// cannot save files.
bool get inAppBrowser => RegExp(r'Zalo|FBAN|FBAV|FB_IAB|Instagram|Messenger|Line/', caseSensitive: false).hasMatch(web.window.navigator.userAgent);

/// Hands the file to the phone's share sheet (Google Drive, Docs, Sheets, Files, Zalo…). False when
/// the browser cannot share files or the user closed the sheet.
Future<bool> shareFile(Uint8List bytes, String filename, String mimeType) async {
  try {
    final file = web.File([bytes.toJS].toJS, filename, web.FilePropertyBag(type: mimeType));
    final data = web.ShareData(files: [file].toJS, title: filename);
    if (!web.window.navigator.canShare(data)) return false;
    await web.window.navigator.share(data).toDart;
    return true;
  } catch (_) {
    return false;
  }
}
