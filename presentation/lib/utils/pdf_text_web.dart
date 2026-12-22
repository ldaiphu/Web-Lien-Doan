import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// pdf.js, loaded from jsDelivr the first time a PDF is read (pinned version).
const _pdfjs = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.min.mjs';
const _worker = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.worker.min.mjs';

JSObject? _lib;

/// The text of a PDF, one line per printed line; empty for a scan without a text layer. Throws when
/// pdf.js cannot be loaded or the file is not a PDF.
Future<String?> pdfText(Uint8List bytes) async {
  final lib = _lib ??= await importModule(_pdfjs.toJS).toDart;
  (lib['GlobalWorkerOptions'] as JSObject)['workerSrc'] = _worker.toJS;
  final args = JSObject()..['data'] = bytes.toJS;
  final task = lib.callMethod<JSObject>('getDocument'.toJS, args);
  final doc = await (task['promise'] as JSPromise<JSObject>).toDart;
  final pages = (doc['numPages'] as JSNumber).toDartInt;
  final out = StringBuffer();
  for (var i = 1; i <= pages; i++) {
    final page = await doc.callMethod<JSPromise<JSObject>>('getPage'.toJS, i.toJS).toDart;
    final content = await page.callMethod<JSPromise<JSObject>>('getTextContent'.toJS).toDart;
    final items = (content['items'] as JSArray<JSObject>).toDart;
    double? lastY;
    for (final item in items) {
      final str = (item['str'] as JSString?)?.toDart ?? '';
      final transform = item['transform'] as JSArray<JSNumber>?;
      final y = transform == null || transform.length < 6 ? null : transform.toDart[5].toDartDouble;
      // a new printed line when the baseline moves (some PDFs never mark line ends)
      if (lastY != null && y != null && (y - lastY).abs() > 2 && !out.toString().endsWith('\n')) out.writeln();
      out.write(str);
      if ((item['hasEOL'] as JSBoolean?)?.toDart ?? false) out.writeln();
      if (y != null) lastY = y;
    }
    out.writeln();
  }
  return out.toString();
}
