/// The text of a PDF (pdf.js in the browser; nothing elsewhere).
library;

export 'pdf_text_stub.dart' if (dart.library.js_interop) 'pdf_text_web.dart';
