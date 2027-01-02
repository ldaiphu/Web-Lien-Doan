import 'dart:typed_data';

import 'package:data/data.dart';

/// A page to copy into a mat's PDF, with what to print on it: [box] in SET's empty "Tatami" box,
/// [note] next to it (ASCII only).
typedef DrawPagePick = ({int page, String box, String note});

Future<List<DrawPageText>> pdfPageTexts(Uint8List bytes) => throw UnsupportedError('PDF chỉ đọc được trên trình duyệt.');

Future<Uint8List> pdfPickPages(Uint8List bytes, List<DrawPagePick> pages) => throw UnsupportedError('PDF chỉ ghép được trên trình duyệt.');
