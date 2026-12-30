/// Triggers a browser download of bytes. No-op outside the web. On a phone the app's
/// [onPhoneDownload] then says where the file went and offers other apps to open it.
library;

export 'download_hook.dart';
export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
