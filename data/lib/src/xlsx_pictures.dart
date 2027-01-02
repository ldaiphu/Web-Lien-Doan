/// Pictures of an .xlsx workbook's first sheet, each with the row it sits on ("Nhập từ Excel" takes the
/// members' portraits from them). Three ways a picture gets into a sheet are read: placed over the cells
/// (Excel, Google Sheets, WPS), "Place in cell" of newer Excel (rich values), and WPS's `DISPIMG`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

import 'exam_result_import.dart' show xlsxFirstSheetPath;
import 'picture_size.dart';

/// A picture and the row it belongs to.
class SheetPicture {
  /// Row number in the sheet, as Excel shows it.
  final int row;

  /// Columns it lies over (0 = A).
  final int firstColumn;
  final int lastColumn;

  /// Its file in the workbook: two rows showing the same file have the same source.
  final String source;

  /// Less than two thirds of it lies on [row]: it may belong to the row next to it.
  final bool straddles;
  final Uint8List _raw;

  /// Parts cut off in Excel (0–1 of the width or height).
  final double _left, _top, _right, _bottom;

  /// Turned clockwise in Excel, in degrees.
  final int _turn;

  SheetPicture._({
    required this.row,
    required this.firstColumn,
    required this.lastColumn,
    required this.source,
    required Uint8List raw,
    this.straddles = false,
    double left = 0,
    double top = 0,
    double right = 0,
    double bottom = 0,
    int turn = 0,
  })  : _raw = raw,
        _left = left,
        _top = top,
        _right = right,
        _bottom = bottom,
        _turn = turn;

  /// The picture as Excel shows it (cropped, turned); null when it is of a kind that cannot be read
  /// (a Windows metafile, a broken file).
  late final Uint8List? bytes = _shown();

  /// Narrower than a portrait printed on a card needs: Excel shrinks pictures when it saves.
  late final bool small = () {
    final b = bytes;
    if (b == null) return false;
    try {
      // reads the header only
      final info = img.findDecoderForData(b)?.startDecode(b);
      return info != null && (info.width < info.height ? info.width : info.height) < 280;
    } catch (_) {
      return false;
    }
  }();

  /// Fitted to a portrait's size, ready to upload; null when it cannot be read.
  FittedPicture? portrait() {
    final b = bytes;
    if (b == null) return null;
    return fitPicture(b, PictureKind.portrait) ?? (bytes: b, mimeType: _mime(b)!);
  }

  Uint8List? _shown() {
    final cropped = _left > 0 || _top > 0 || _right > 0 || _bottom > 0;
    if (!cropped && _turn == 0 && _mime(_raw) != null) return _raw;
    try {
      var im = img.decodeImage(_raw);
      if (im == null) return null;
      if (_turn != 0) {
        // the decoder already turned a phone photo by its EXIF mark; Excel ignores the mark and keeps
        // its own turn, so undo the first before applying the second
        final mark = _mime(_raw) == 'image/jpeg' ? img.decodeJpgExif(_raw)?.imageIfd.orientation : null;
        final undo = switch (mark) { 3 => 180, 6 => 270, 8 => 90, _ => 0 };
        if (undo != 0) im = img.copyRotate(im, angle: undo);
      }
      if (cropped) {
        final x = (im.width * _left).round(), y = (im.height * _top).round();
        final w = (im.width * (1 - _left - _right)).round(), h = (im.height * (1 - _top - _bottom)).round();
        if (w < 1 || h < 1) return null;
        im = img.copyCrop(im, x: x, y: y, width: w, height: h);
      }
      if (_turn != 0) im = img.copyRotate(im, angle: _turn);
      return im.hasAlpha ? img.encodePng(im) : img.encodeJpg(im, quality: 92);
    } catch (_) {
      return null;
    }
  }
}

/// The kinds the site stores as they are; null for anything else.
String? _mime(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return 'image/webp';
  return null;
}

/// Every picture of the first sheet of [bytes]. Throws when the bytes are not an .xlsx workbook.
List<SheetPicture> xlsxSheetPictures(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  Uint8List? file(String path) {
    final f = zip.findFile(path);
    return f == null ? null : Uint8List.fromList(f.content as List<int>);
  }

  String? read(String path) {
    final f = file(path);
    return f == null ? null : utf8.decode(f, allowMalformed: true);
  }

  // relationship id → path in the zip, for the part at [path]
  Map<String, String> relsOf(String path) {
    final cut = path.lastIndexOf('/');
    final dir = path.substring(0, cut);
    final xml = read('$dir/_rels/${path.substring(cut + 1)}.rels');
    return {
      if (xml != null)
        for (final m in RegExp(r'<(?:\w+:)?Relationship\b[^>]*>').allMatches(xml))
          if ((_attr(m[0]!, 'Id'), _attr(m[0]!, 'Target')) case (final id?, final target?)
              when _attr(m[0]!, 'TargetMode') != 'External')
            id: _resolve(dir, target),
    };
  }

  final sheetPath = xlsxFirstSheetPath(zip);
  final sheet = read(sheetPath);
  if (sheet == null) throw const FormatException('no worksheet');
  final media = <String, Uint8List?>{};
  Uint8List? mediaOf(String? path) => path == null ? null : media.putIfAbsent(path, () => file(path));
  final out = <SheetPicture>[];

  // 1. placed over the cells
  final drawingId = RegExp(r'<(?:\w+:)?drawing\b[^>]*\b\w+:id="([^"]+)"').firstMatch(sheet)?[1];
  final drawingPath = drawingId == null ? null : relsOf(sheetPath)[drawingId];
  final drawing = drawingPath == null ? null : read(drawingPath);
  if (drawing != null) {
    final rels = relsOf(drawingPath!);
    final rows = _RowHeights(sheet);
    for (final a in RegExp(r'<(?:\w+:)?(twoCellAnchor|oneCellAnchor|absoluteAnchor)\b.*?</(?:\w+:)?\1>', dotAll: true).allMatches(drawing)) {
      final anchor = a[0]!;
      final from = _corner(anchor, 'from'), to = _corner(anchor, 'to');
      final int top, bottom;
      if (from != null) {
        top = rows.top(from.row) + from.rowOff.clamp(0, rows.height(from.row));
      } else {
        top = int.tryParse(RegExp(r'<(?:\w+:)?pos\b[^>]*\by="(-?\d+)"').firstMatch(anchor)?[1] ?? '') ?? 0;
      }
      if (to != null) {
        bottom = rows.top(to.row) + to.rowOff.clamp(0, rows.height(to.row));
      } else {
        final cy = RegExp(r'<(?:\w+:)?ext\b[^>]*\bcy="(\d+)"').firstMatch(anchor)?[1];
        bottom = top + (int.tryParse(cy ?? '') ?? 1);
      }
      final (row, share) = rows.mostOf(top, bottom);
      final col = from?.col ?? 0;
      for (final p in RegExp(r'<(?:\w+:)?pic[ >].*?</(?:\w+:)?pic>', dotAll: true).allMatches(anchor)) {
        final pic = p[0]!;
        final path = rels[RegExp(r'<(?:\w+:)?blip\b[^>]*\b\w+:embed="([^"]+)"').firstMatch(pic)?[1]];
        final raw = mediaOf(path);
        if (raw == null) continue;
        final crop = RegExp(r'<(?:\w+:)?srcRect\b[^>]*>').firstMatch(pic)?[0] ?? '';
        double cut(String side) => ((int.tryParse(_attr(crop, side) ?? '') ?? 0) / 100000).clamp(0, 0.99).toDouble();
        final rot = int.tryParse(RegExp(r'<(?:\w+:)?xfrm\b[^>]*\brot="(-?\d+)"').firstMatch(pic)?[1] ?? '') ?? 0;
        out.add(SheetPicture._(
          row: row + 1,
          firstColumn: col,
          lastColumn: to == null || to.col < col ? col : to.col,
          source: path!,
          raw: raw,
          straddles: share < 2 / 3,
          left: cut('l'),
          top: cut('t'),
          right: cut('r'),
          bottom: cut('b'),
          // quarter turns only: a photo tilted by a few degrees stays as it is
          turn: ((rot / 60000 / 90).round() * 90) % 360,
        ));
      }
    }
  }

  // 2. and 3. in the cell itself
  final wps = <String, String>{};
  final wpsXml = read('xl/cellimages.xml');
  if (wpsXml != null) {
    final rels = relsOf('xl/cellimages.xml');
    for (final p in RegExp(r'<(?:\w+:)?pic[ >].*?</(?:\w+:)?pic>', dotAll: true).allMatches(wpsXml)) {
      final id = RegExp(r'<(?:\w+:)?cNvPr\b[^>]*\bname="([^"]+)"').firstMatch(p[0]!)?[1];
      final path = rels[RegExp(r'<(?:\w+:)?blip\b[^>]*\b\w+:embed="([^"]+)"').firstMatch(p[0]!)?[1]];
      if (id != null && path != null) wps[id] = path;
    }
  }
  final rich = _richPictures(read, relsOf);
  if (wps.isNotEmpty || rich.isNotEmpty) {
    for (final m in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(sheet)) {
      final ref = RegExp(r'\br="([A-Z]+)(\d+)"').firstMatch(m[1]!);
      if (ref == null) continue;
      final vm = int.tryParse(_attr(m[1]!, 'vm') ?? '');
      final path = rich[vm] ?? wps[RegExp(r'DISPIMG\((?:&quot;|")([^"&]+)', caseSensitive: false).firstMatch(m[2] ?? '')?[1]];
      final raw = mediaOf(path);
      if (raw == null) continue;
      final col = ref[1]!.codeUnits.fold(0, (n, c) => n * 26 + (c - 64)) - 1;
      out.add(SheetPicture._(row: int.parse(ref[2]!), firstColumn: col, lastColumn: col, source: path!, raw: raw));
    }
  }
  return out;
}

/// "Place in cell" pictures: a cell's `vm` number → the picture's path. The number goes through the
/// workbook's metadata to a rich value, whose local image number names a relationship.
Map<int, String> _richPictures(String? Function(String) read, Map<String, String> Function(String) relsOf) {
  final metadata = read('xl/metadata.xml');
  final values = read('xl/richData/rdrichvalue.xml');
  final structures = read('xl/richData/rdrichvaluestructure.xml');
  final links = read('xl/richData/richValueRel.xml');
  if (metadata == null || values == null || links == null) return const {};
  final rels = relsOf('xl/richData/richValueRel.xml');
  final ids = [for (final m in RegExp(r'<(?:\w+:)?rel\b[^>]*\b\w+:id="([^"]+)"').allMatches(links)) m[1]!];
  // where each structure keeps the image number
  final keyAt = [
    for (final s in RegExp(r'<s\b[^>]*>(.*?)</s>', dotAll: true).allMatches(structures ?? ''))
      [for (final k in RegExp(r'<k\b[^>]*\bn="([^"]+)"').allMatches(s[1]!)) k[1]!].indexWhere((n) => n.contains('LocalImageIdentifier')),
  ];
  final pictures = <String?>[
    for (final rv in RegExp(r'<rv\b([^>]*)>(.*?)</rv>', dotAll: true).allMatches(values))
      () {
        final s = int.tryParse(_attr(rv[1]!, 's') ?? '') ?? 0;
        final at = s < keyAt.length ? keyAt[s] : 0;
        final v = [for (final m in RegExp(r'<v>(.*?)</v>', dotAll: true).allMatches(rv[2]!)) m[1]!];
        final i = at < 0 || at >= v.length ? null : int.tryParse(v[at]);
        return i == null || i < 0 || i >= ids.length ? null : rels[ids[i]];
      }(),
  ];
  final future = RegExp(r'<futureMetadata\b[^>]*name="XLRICHVALUE"[^>]*>(.*?)</futureMetadata>', dotAll: true).firstMatch(metadata)?[1] ?? '';
  final rvb = [for (final m in RegExp(r'<\w+:rvb\b[^>]*\bi="(\d+)"').allMatches(future)) int.parse(m[1]!)];
  final cells = RegExp(r'<valueMetadata\b[^>]*>(.*?)</valueMetadata>', dotAll: true).firstMatch(metadata)?[1] ?? '';
  final out = <int, String>{};
  for (final (i, bk) in RegExp(r'<bk>(.*?)</bk>', dotAll: true).allMatches(cells).indexed) {
    final v = int.tryParse(RegExp(r'<rc\b[^>]*\bv="(\d+)"').firstMatch(bk[1]!)?[1] ?? '');
    if (v == null || v >= rvb.length || rvb[v] >= pictures.length) continue;
    final path = pictures[rvb[v]];
    if (path != null) out[i + 1] = path;
  }
  return out;
}

String? _attr(String tag, String name) => RegExp('(?:^|\\s)$name="([^"]*)"').firstMatch(tag)?[1];

/// [target] of a relationship as a path in the zip, seen from the folder [dir].
String _resolve(String dir, String target) {
  if (target.startsWith('/')) return target.substring(1);
  final parts = dir.split('/');
  for (final p in target.split('/')) {
    if (p == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (p != '.') {
      parts.add(p);
    }
  }
  return parts.join('/');
}

({int col, int row, int rowOff})? _corner(String anchor, String name) {
  final xml = RegExp('<(?:\\w+:)?$name>(.*?)</(?:\\w+:)?$name>', dotAll: true).firstMatch(anchor)?[1];
  if (xml == null) return null;
  int n(String tag) => int.tryParse(RegExp('<(?:\\w+:)?$tag>\\s*(-?\\d+)').firstMatch(xml)?[1] ?? '') ?? 0;
  return (col: n('col'), row: n('row'), rowOff: n('rowOff'));
}

/// Heights of the sheet's rows (0-based) in EMU, the unit pictures are placed with (12,700 a point).
class _RowHeights {
  final _own = <int, int>{};
  late final int _default;
  final _tops = <int>[0];

  _RowHeights(String sheet) {
    final format = RegExp(r'<sheetFormatPr\b[^>]*>').firstMatch(sheet)?[0] ?? '';
    _default = ((double.tryParse(_attr(format, 'defaultRowHeight') ?? '') ?? 15) * 12700).round();
    for (final m in RegExp(r'<row\b[^>]*>').allMatches(sheet)) {
      final r = int.tryParse(_attr(m[0]!, 'r') ?? '');
      final ht = double.tryParse(_attr(m[0]!, 'ht') ?? '');
      if (r == null) continue;
      if (_attr(m[0]!, 'hidden') == '1') {
        _own[r - 1] = 0;
      } else if (ht != null) {
        _own[r - 1] = (ht * 12700).round();
      }
    }
  }

  int height(int row) => _own[row] ?? _default;

  int top(int row) {
    while (_tops.length <= row) {
      _tops.add(_tops.last + height(_tops.length - 1));
    }
    return _tops[row];
  }

  /// The row holding most of the span from [from] to [to], and how much of the span it holds.
  (int, double) mostOf(int from, int to) {
    var row = 0;
    // Excel has 1,048,576 rows
    while (row < 1048575 && top(row + 1) <= from) {
      row++;
    }
    var best = row, most = -1;
    for (var r = row; r < 1048576 && (r == row || top(r) < to); r++) {
      final end = top(r + 1), start = top(r);
      final part = (end < to ? end : to) - (start > from ? start : from);
      if (part > most) (best, most) = (r, part);
    }
    return (best, to <= from ? 1 : most / (to - from));
  }
}
