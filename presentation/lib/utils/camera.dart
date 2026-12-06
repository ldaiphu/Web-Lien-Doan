/// Live camera capture (getUserMedia on the web; unsupported elsewhere).
library;

export 'camera_stub.dart' if (dart.library.js_interop) 'camera_web.dart';
