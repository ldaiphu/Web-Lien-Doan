import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:data/data.dart';

/// A page to copy into a mat's PDF, with what to print on it: [box] in SET's empty "Tatami" box,
/// [note] next to it (ASCII only: the standard PDF font has no Vietnamese letters).
typedef DrawPagePick = ({int page, String box, String note});

// pinned versions, loaded from jsDelivr the first time
const _pdfjs = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.min.mjs';
const _worker = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.worker.min.mjs';
const _pdfLib = 'https://cdn.jsdelivr.net/npm/pdf-lib@1.17.1/dist/pdf-lib.esm.min.js';

JSObject? _js;
JSObject? _lib;

/// Each page's size and text runs (pdf.js). Throws when pdf.js cannot be loaded or the file is not a PDF.
Future<List<DrawPageText>> pdfPageTexts(Uint8List bytes) async {
  final lib = _js ??= await importModule(_pdfjs.toJS).toDart;
  (lib['GlobalWorkerOptions'] as JSObject)['workerSrc'] = _worker.toJS;
  // pdf.js takes the buffer over: hand it a copy
  final args = JSObject()..['data'] = Uint8List.fromList(bytes).toJS;
  final doc = await (lib.callMethod<JSObject>('getDocument'.toJS, args)['promise'] as JSPromise<JSObject>).toDart;
  final count = (doc['numPages'] as JSNumber).toDartInt;
  final pages = <DrawPageText>[];
  for (var i = 1; i <= count; i++) {
    final page = await doc.callMethod<JSPromise<JSObject>>('getPage'.toJS, i.toJS).toDart;
    final view = (page['view'] as JSArray<JSNumber>).toDart.map((n) => n.toDartDouble).toList();
    final content = await page.callMethod<JSPromise<JSObject>>('getTextContent'.toJS).toDart;
    final items = <DrawTextItem>[];
    for (final item in (content['items'] as JSArray<JSObject>).toDart) {
      final str = (item['str'] as JSString?)?.toDart ?? '';
      final t = (item['transform'] as JSArray<JSNumber>?)?.toDart.map((n) => n.toDartDouble).toList();
      if (t == null || t.length < 6 || str.trim().isEmpty) continue;
      final h = (item['height'] as JSNumber?)?.toDartDouble ?? t[3].abs();
      items.add((text: str, x: t[4] - view[0], y: t[5] - view[1], size: h > 0 ? h : t[3].abs()));
    }
    pages.add(DrawPageText(width: view[2] - view[0], height: view[3] - view[1], items: items));
  }
  return pages;
}

/// A new PDF of [pages] of [bytes], in that order, each stamped (pdf-lib, so the sheets stay as SET
/// drew them).
Future<Uint8List> pdfPickPages(Uint8List bytes, List<DrawPagePick> pages) async {
  final lib = _lib ??= await importModule(_pdfLib.toJS).toDart;
  final docClass = lib['PDFDocument'] as JSObject;
  final src = await docClass.callMethod<JSPromise<JSObject>>('load'.toJS, Uint8List.fromList(bytes).toJS).toDart;
  final out = await docClass.callMethod<JSPromise<JSObject>>('create'.toJS).toDart;
  final fontName = (lib['StandardFonts'] as JSObject)['HelveticaBold'];
  final font = await out.callMethod<JSPromise<JSObject>>('embedFont'.toJS, fontName).toDart;
  final indices = [for (final p in pages) p.page.toJS].toJS;
  final copied = (await out.callMethod<JSPromise<JSArray<JSObject>>>('copyPages'.toJS, src, indices).toDart).toDart;
  final red = lib.callMethod<JSObject>('rgb'.toJS, 0.75.toJS, 0.1.toJS, 0.1.toJS);
  for (final (i, page) in copied.indexed) {
    out.callMethod<JSAny?>('addPage'.toJS, page);
    final size = page.callMethod<JSObject>('getSize'.toJS);
    final w = (size['width'] as JSNumber).toDartDouble, h = (size['height'] as JSNumber).toDartDouble;
    void text(String s, double x, double y, double pt) => page.callMethod<JSAny?>(
        'drawText'.toJS,
        s.toJS,
        JSObject()
          ..['x'] = x.toJS
          ..['y'] = y.toJS
          ..['size'] = pt.toJS
          ..['font'] = font
          ..['color'] = red);
    // SET's header (measured on its draws PDF, 1010 × 710 pt): the "Tatami" box runs from 84.6 % to
    // 90 % of the width, its label at 95.9 % of the height and its bottom at 93.5 %
    final box = pages[i].box;
    final boxWidth = (font.callMethod<JSNumber>('widthOfTextAtSize'.toJS, box.toJS, 12.toJS)).toDartDouble;
    text(box, w * 0.873 - boxWidth / 2, h * 0.941, 12);
    final note = pages[i].note;
    final noteWidth = (font.callMethod<JSNumber>('widthOfTextAtSize'.toJS, note.toJS, 9.toJS)).toDartDouble;
    text(note, w * 0.835 - noteWidth, h * 0.945, 9);
  }
  final saved = await out.callMethod<JSPromise<JSUint8Array>>('save'.toJS).toDart;
  return saved.toDart;
}
