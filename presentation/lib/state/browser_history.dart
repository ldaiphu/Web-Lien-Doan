/// The browser's history for [PageHistory] on the web; null elsewhere, where it keeps a list.
library;

export 'browser_history_stub.dart' if (dart.library.js_interop) 'browser_history_web.dart';
