import 'dart:async';
import 'dart:js_interop';

import 'package:data/data.dart';
import 'package:web/web.dart' as web;

const _mimeByExt = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'mp4': 'video/mp4',
  'm4v': 'video/mp4',
  'webm': 'video/webm',
  'mov': 'video/quicktime',
};

/// Opens the browser's file chooser. Null when cancelled. A file over [maxBytes] is refused with an
/// [AppException] before it is read, so a large video never fills the memory.
Future<PickedFile?> pickFile({String accept = '', int? maxBytes}) {
  final done = Completer<PickedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept
    ..style.display = 'none';
  web.document.body?.append(input);

  Future<void> read() async {
    try {
      final file = input.files?.item(0);
      if (file == null) {
        done.complete(null);
        return;
      }
      if (maxBytes != null && file.size > maxBytes) {
        done.completeError(AppException('Tệp quá lớn (tối đa ${maxBytes ~/ (1024 * 1024)} MB).'));
        return;
      }
      final buffer = await file.arrayBuffer().toDart;
      final dot = file.name.lastIndexOf('.');
      final ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : '';
      final type = _mimeByExt[ext] ?? (file.type.isEmpty ? 'application/octet-stream' : file.type);
      done.complete(PickedFile(buffer.toDart.asUint8List(), file.name, type));
    } catch (e) {
      if (!done.isCompleted) done.completeError(e);
    } finally {
      input.remove();
    }
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      read();
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      input.remove();
      if (!done.isCompleted) done.complete(null);
    }).toJS,
  );
  input.click();
  return done.future;
}

/// Opens [url] in a new tab (download links, maps, Facebook). `tel:` and `mailto:`
/// links are handed to the phone / mail app without leaving an empty tab behind.
void openUrl(String url) {
  if (url.startsWith('tel:') || url.startsWith('mailto:')) {
    web.window.location.href = url;
  } else {
    web.window.open(url, '_blank');
  }
}
