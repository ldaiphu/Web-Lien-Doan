/// Triggers a browser download of bytes. No-op outside the web.
library;

export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
