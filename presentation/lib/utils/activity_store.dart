/// When the person last used the site, shared by every open tab (web localStorage; memory
/// elsewhere). The automatic sign-out reads it, so working in one tab keeps the others signed in.
library;

export 'activity_store_stub.dart' if (dart.library.js_interop) 'activity_store_web.dart';
