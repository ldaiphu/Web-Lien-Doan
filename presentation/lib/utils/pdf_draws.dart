/// Reading SET's draws PDF page by page and cutting it into one PDF per mat (pdf.js and pdf-lib in the
/// browser; nothing elsewhere).
library;

export 'pdf_draws_stub.dart' if (dart.library.js_interop) 'pdf_draws_web.dart';
