/// Picking local files and opening links (web; no-ops elsewhere).
library;

export 'files_stub.dart' if (dart.library.js_interop) 'files_web.dart';
