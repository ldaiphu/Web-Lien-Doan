/// Embedded web content for previews: an iframe widget, blob URLs, printing and fetching
/// (web only; other platforms get harmless fallbacks).
library;

export 'web_frame_stub.dart' if (dart.library.js_interop) 'web_frame_web.dart';
