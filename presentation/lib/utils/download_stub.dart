import 'dart:typed_data';

void downloadBytes(Uint8List bytes, String filename, String mimeType) {}

/// Outside the web: not a phone browser.
PhoneBrowser get phoneBrowser => PhoneBrowser.none;

Future<bool> shareFile(Uint8List bytes, String filename, String mimeType) async => false;

/// Which phone the page runs on, if any.
enum PhoneBrowser { none, iphone, android }

/// The page runs inside an app's own browser (Zalo, Facebook, Messenger, Instagram), which often
/// cannot save files.
bool get inAppBrowser => false;
