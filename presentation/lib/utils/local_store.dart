/// Small settings kept on this computer only (web localStorage; memory elsewhere), such as how
/// far this computer's printer shifts the page.
library;

export 'local_store_stub.dart' if (dart.library.js_interop) 'local_store_web.dart';
